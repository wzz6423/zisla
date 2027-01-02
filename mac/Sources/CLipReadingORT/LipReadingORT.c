#include "include/CLipReadingORT.h"
#include "onnxruntime_c_api.h"

#include <dlfcn.h>
#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define ZISLA_LIP_MAX_FRAMES 500

typedef const OrtApiBase *(*ZislaOrtGetApiBaseFn)(void);

typedef struct ZislaSharedOrt {
    char *dylib_path;
    void *dl;
    const OrtApi *api;
    OrtEnv *env;
    struct ZislaSharedOrt *next;
} ZislaSharedOrt;

typedef struct {
    const OrtApi *api;
    OrtSessionOptions *opts;
    OrtSession *session;
    OrtMemoryInfo *mem;
    pthread_mutex_t run_mutex;
    pthread_mutex_t cancel_mutex;
    OrtRunOptions *active_run_options;
    uint64_t active_run_id;
    int mutexes_initialized;
} ZislaLipOrt;

// Cache one mapped library and OrtEnv per runtime path to avoid duplicate 35 MB
// mappings across sessions while isolating distinct test dylibs.
static pthread_mutex_t g_ort_mutex = PTHREAD_MUTEX_INITIALIZER;
static ZislaSharedOrt *g_shared_orts = NULL;

static void write_error(char *buffer, size_t capacity, const char *message) {
    if (buffer && capacity > 0) {
        snprintf(buffer, capacity, "%s", message ? message : "unknown error");
    }
}

static void release_status(const OrtApi *api, OrtStatus *status, char *buffer, size_t capacity) {
    if (!status) {
        return;
    }
    write_error(buffer, capacity, api->GetErrorMessage(status));
    api->ReleaseStatus(status);
}

static int ensure_shared_ort(
    const char *dylib_path,
    const OrtApi **out_api,
    OrtEnv **out_env,
    char *error_buffer,
    size_t error_capacity
) {
    pthread_mutex_lock(&g_ort_mutex);
    for (ZislaSharedOrt *node = g_shared_orts; node != NULL; node = node->next) {
        if (strcmp(node->dylib_path, dylib_path) == 0) {
            *out_api = node->api;
            *out_env = node->env;
            pthread_mutex_unlock(&g_ort_mutex);
            return 0;
        }
    }

    void *dl = dlopen(dylib_path, RTLD_NOW | RTLD_LOCAL);
    if (!dl) {
        write_error(error_buffer, error_capacity, dlerror());
        pthread_mutex_unlock(&g_ort_mutex);
        return -1;
    }
    ZislaOrtGetApiBaseFn get_base = (ZislaOrtGetApiBaseFn)dlsym(dl, "OrtGetApiBase");
    if (!get_base) {
        write_error(error_buffer, error_capacity, "missing OrtGetApiBase symbol");
        dlclose(dl);
        pthread_mutex_unlock(&g_ort_mutex);
        return -1;
    }
    const OrtApiBase *base = get_base();
    if (!base || !base->GetApi) {
        write_error(error_buffer, error_capacity, "invalid OrtApiBase");
        dlclose(dl);
        pthread_mutex_unlock(&g_ort_mutex);
        return -1;
    }
    const OrtApi *api = base->GetApi(ORT_API_VERSION);
    if (!api) {
        if (error_buffer && error_capacity > 0) {
            snprintf(error_buffer, error_capacity, "unsupported ORT API version %d", ORT_API_VERSION);
        }
        dlclose(dl);
        pthread_mutex_unlock(&g_ort_mutex);
        return -1;
    }
    OrtEnv *env = NULL;
    OrtStatus *status = api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "zisla-lip-reading", &env);
    if (status) {
        release_status(api, status, error_buffer, error_capacity);
        dlclose(dl);
        pthread_mutex_unlock(&g_ort_mutex);
        return -1;
    }

    ZislaSharedOrt *node = (ZislaSharedOrt *)calloc(1, sizeof(ZislaSharedOrt));
    char *path_copy = strdup(dylib_path);
    if (!node || !path_copy) {
        free(path_copy);
        free(node);
        api->ReleaseEnv(env);
        dlclose(dl);
        write_error(error_buffer, error_capacity, "out of memory");
        pthread_mutex_unlock(&g_ort_mutex);
        return -1;
    }
    node->dylib_path = path_copy;
    node->dl = dl;
    node->api = api;
    node->env = env;
    node->next = g_shared_orts;
    g_shared_orts = node;

    *out_api = api;
    *out_env = env;
    pthread_mutex_unlock(&g_ort_mutex);
    return 0;
}

static void terminate_active_run_locked(ZislaLipOrt *handle) {
    if (handle->active_run_options && handle->api && handle->api->RunOptionsSetTerminate) {
        OrtStatus *status = handle->api->RunOptionsSetTerminate(handle->active_run_options);
        if (status) {
            handle->api->ReleaseStatus(status);
        }
    }
}

void zisla_lip_ort_cancel(void *raw_handle, uint64_t run_id) {
    ZislaLipOrt *handle = (ZislaLipOrt *)raw_handle;
    if (!handle || !handle->api || !handle->mutexes_initialized) {
        return;
    }
    pthread_mutex_lock(&handle->cancel_mutex);
    // Scope cancellation strictly to the active non-zero run token so stale or
    // between-run requests never poison future inference calls.
    if (run_id != 0 && handle->active_run_id == run_id) {
        terminate_active_run_locked(handle);
    }
    pthread_mutex_unlock(&handle->cancel_mutex);
}

void zisla_lip_ort_unload(void *raw_handle) {
    ZislaLipOrt *handle = (ZislaLipOrt *)raw_handle;
    if (!handle) {
        return;
    }
    if (handle->mutexes_initialized) {
        pthread_mutex_lock(&handle->cancel_mutex);
        if (handle->active_run_id != 0) {
            terminate_active_run_locked(handle);
        }
        pthread_mutex_unlock(&handle->cancel_mutex);
        pthread_mutex_lock(&handle->run_mutex);
    }
    if (handle->api) {
        if (handle->mem) {
            handle->api->ReleaseMemoryInfo(handle->mem);
        }
        if (handle->session) {
            handle->api->ReleaseSession(handle->session);
        }
        if (handle->opts) {
            handle->api->ReleaseSessionOptions(handle->opts);
        }
    }
    if (handle->mutexes_initialized) {
        pthread_mutex_unlock(&handle->run_mutex);
        pthread_mutex_destroy(&handle->cancel_mutex);
        pthread_mutex_destroy(&handle->run_mutex);
    }
    free(handle);
}

void *zisla_lip_ort_load(
    const char *dylib_path,
    const char *model_path,
    int32_t intra_threads,
    char *error_buffer,
    size_t error_capacity
) {
    if (!dylib_path || !model_path) {
        write_error(error_buffer, error_capacity, "missing runtime or model path");
        return NULL;
    }
    if (access(dylib_path, R_OK) != 0) {
        write_error(error_buffer, error_capacity, "runtime library is not readable");
        return NULL;
    }
    const OrtApi *api = NULL;
    OrtEnv *env = NULL;
    if (ensure_shared_ort(dylib_path, &api, &env, error_buffer, error_capacity) != 0) {
        return NULL;
    }
    ZislaLipOrt *handle = (ZislaLipOrt *)calloc(1, sizeof(ZislaLipOrt));
    if (!handle) {
        write_error(error_buffer, error_capacity, "out of memory");
        return NULL;
    }
    if (pthread_mutex_init(&handle->run_mutex, NULL) != 0) {
        write_error(error_buffer, error_capacity, "failed to initialize run mutex");
        free(handle);
        return NULL;
    }
    if (pthread_mutex_init(&handle->cancel_mutex, NULL) != 0) {
        pthread_mutex_destroy(&handle->run_mutex);
        write_error(error_buffer, error_capacity, "failed to initialize cancel mutex");
        free(handle);
        return NULL;
    }
    handle->mutexes_initialized = 1;
    handle->api = api;

    OrtStatus *status = api->CreateSessionOptions(&handle->opts);
    if (status) {
        release_status(api, status, error_buffer, error_capacity);
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    int threads = intra_threads > 0 ? intra_threads : 4;
    status = api->SetIntraOpNumThreads(handle->opts, threads);
    if (status) {
        release_status(api, status, error_buffer, error_capacity);
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    if (api->SetInterOpNumThreads) {
        status = api->SetInterOpNumThreads(handle->opts, 1);
        if (status) {
            release_status(api, status, error_buffer, error_capacity);
            zisla_lip_ort_unload(handle);
            return NULL;
        }
    }
    if (api->SetSessionGraphOptimizationLevel) {
        status = api->SetSessionGraphOptimizationLevel(handle->opts, ORT_ENABLE_EXTENDED);
        if (status) {
            release_status(api, status, error_buffer, error_capacity);
            zisla_lip_ort_unload(handle);
            return NULL;
        }
    }
    if (api->AddSessionConfigEntry) {
        status = api->AddSessionConfigEntry(handle->opts, "session.intra_op.allow_spinning", "0");
        if (status) {
            release_status(api, status, error_buffer, error_capacity);
            zisla_lip_ort_unload(handle);
            return NULL;
        }
    }
    status = api->CreateSession(env, model_path, handle->opts, &handle->session);
    if (status) {
        release_status(api, status, error_buffer, error_capacity);
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    status = api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &handle->mem);
    if (status) {
        release_status(api, status, error_buffer, error_capacity);
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    return handle;
}

int32_t zisla_lip_ort_run(
    void *raw_handle,
    uint64_t run_id,
    const float *video,
    int64_t frames,
    int32_t *out_token_ids,
    int64_t vocab_size,
    char *error_buffer,
    size_t error_capacity
) {
    ZislaLipOrt *handle = (ZislaLipOrt *)raw_handle;
    if (!handle || !handle->api || !handle->session || !handle->mutexes_initialized
        || run_id == 0
        || !video || !out_token_ids
        || frames <= 0 || frames > ZISLA_LIP_MAX_FRAMES
        || frames > (int64_t)(SIZE_MAX / (88 * 88 * sizeof(float)))
        || vocab_size <= 0 || vocab_size > INT32_MAX) {
        write_error(error_buffer, error_capacity, "invalid inference arguments");
        return -1;
    }

    int32_t result = 0;
    OrtRunOptions *run_opts = NULL;
    OrtValue *input_tensor = NULL;
    OrtValue *output_tensor = NULL;
    OrtTensorTypeAndShapeInfo *shape_info = NULL;
    const OrtApi *api = handle->api;

    pthread_mutex_lock(&handle->run_mutex);

    OrtStatus *status = NULL;
    if (api->CreateRunOptions && api->ReleaseRunOptions) {
        status = api->CreateRunOptions(&run_opts);
        if (status) {
            release_status(api, status, error_buffer, error_capacity);
            result = -2;
            goto cleanup;
        }
    }

    pthread_mutex_lock(&handle->cancel_mutex);
    handle->active_run_id = run_id;
    handle->active_run_options = run_opts;
    pthread_mutex_unlock(&handle->cancel_mutex);

    int64_t input_shape[5] = {1, 1, frames, 88, 88};
    size_t input_bytes = (size_t)frames * 88 * 88 * sizeof(float);
    status = api->CreateTensorWithDataAsOrtValue(
        handle->mem,
        (void *)video,
        input_bytes,
        input_shape,
        5,
        ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT,
        &input_tensor
    );
    if (status) {
        release_status(api, status, error_buffer, error_capacity);
        result = -2;
        goto cleanup;
    }

    const char *input_names[] = {"video"};
    const char *output_names[] = {"log_probs"};
    status = api->Run(
        handle->session,
        run_opts,
        input_names,
        (const OrtValue *const *)&input_tensor,
        1,
        output_names,
        1,
        &output_tensor
    );
    api->ReleaseValue(input_tensor);
    input_tensor = NULL;
    if (status) {
        release_status(api, status, error_buffer, error_capacity);
        result = -3;
        goto cleanup;
    }

    if (api->IsTensor) {
        int is_tensor = 0;
        status = api->IsTensor(output_tensor, &is_tensor);
        if (status || !is_tensor) {
            if (status) {
                release_status(api, status, error_buffer, error_capacity);
            } else {
                write_error(error_buffer, error_capacity, "output value is not a tensor");
            }
            result = -4;
            goto cleanup;
        }
    }

    status = api->GetTensorTypeAndShape(output_tensor, &shape_info);
    if (status) {
        release_status(api, status, error_buffer, error_capacity);
        result = -4;
        goto cleanup;
    }
    if (api->GetTensorElementType) {
        ONNXTensorElementDataType elem_type = ONNX_TENSOR_ELEMENT_DATA_TYPE_UNDEFINED;
        status = api->GetTensorElementType(shape_info, &elem_type);
        if (status || elem_type != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT) {
            if (status) {
                release_status(api, status, error_buffer, error_capacity);
            } else {
                write_error(error_buffer, error_capacity, "unexpected log_probs element type");
            }
            result = -5;
            goto cleanup;
        }
    }
    size_t dim_count = 0;
    status = api->GetDimensionsCount(shape_info, &dim_count);
    if (status || dim_count != 2) {
        if (status) {
            release_status(api, status, error_buffer, error_capacity);
        } else {
            write_error(error_buffer, error_capacity, "unexpected log_probs rank");
        }
        result = -5;
        goto cleanup;
    }
    int64_t dims[2] = {0, 0};
    status = api->GetDimensions(shape_info, dims, 2);
    api->ReleaseTensorTypeAndShapeInfo(shape_info);
    shape_info = NULL;
    if (status || dims[0] != frames || dims[1] != vocab_size) {
        if (status) {
            release_status(api, status, error_buffer, error_capacity);
        } else {
            write_error(error_buffer, error_capacity, "unexpected log_probs shape");
        }
        result = -6;
        goto cleanup;
    }

    float *logits = NULL;
    status = api->GetTensorMutableData(output_tensor, (void **)&logits);
    if (status || !logits) {
        if (status) {
            release_status(api, status, error_buffer, error_capacity);
        } else {
            write_error(error_buffer, error_capacity, "missing output tensor data");
        }
        result = -7;
        goto cleanup;
    }

    for (int64_t frame_index = 0; frame_index < frames; frame_index++) {
        const float *row = logits + frame_index * vocab_size;
        int32_t best_id = 0;
        float best_score = row[0];
        for (int64_t token_index = 1; token_index < vocab_size; token_index++) {
            float candidate = row[token_index];
            if (candidate > best_score || (isnan(best_score) && !isnan(candidate))) {
                best_score = candidate;
                best_id = (int32_t)token_index;
            }
        }
        out_token_ids[frame_index] = best_id;
    }

cleanup:
    pthread_mutex_lock(&handle->cancel_mutex);
    handle->active_run_options = NULL;
    handle->active_run_id = 0;
    pthread_mutex_unlock(&handle->cancel_mutex);

    if (shape_info) {
        api->ReleaseTensorTypeAndShapeInfo(shape_info);
    }
    if (output_tensor) {
        api->ReleaseValue(output_tensor);
    }
    if (input_tensor) {
        api->ReleaseValue(input_tensor);
    }
    if (run_opts && api->ReleaseRunOptions) {
        api->ReleaseRunOptions(run_opts);
    }
    pthread_mutex_unlock(&handle->run_mutex);
    return result;
}
