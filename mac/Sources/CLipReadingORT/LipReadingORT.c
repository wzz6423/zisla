#include "include/CLipReadingORT.h"
#include "onnxruntime_c_api.h"

#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

typedef const OrtApiBase *(*ZislaOrtGetApiBaseFn)(void);

typedef struct {
    void *dl;
    const OrtApi *api;
    OrtEnv *env;
    OrtSessionOptions *opts;
    OrtSession *session;
    OrtMemoryInfo *mem;
} ZislaLipOrt;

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

void zisla_lip_ort_unload(void *raw_handle) {
    ZislaLipOrt *handle = (ZislaLipOrt *)raw_handle;
    if (!handle) {
        return;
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
        if (handle->env) {
            handle->api->ReleaseEnv(handle->env);
        }
    }
    if (handle->dl) {
        dlclose(handle->dl);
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
    ZislaLipOrt *handle = (ZislaLipOrt *)calloc(1, sizeof(ZislaLipOrt));
    if (!handle) {
        write_error(error_buffer, error_capacity, "out of memory");
        return NULL;
    }
    handle->dl = dlopen(dylib_path, RTLD_NOW | RTLD_LOCAL);
    if (!handle->dl) {
        write_error(error_buffer, error_capacity, dlerror());
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    ZislaOrtGetApiBaseFn get_base = (ZislaOrtGetApiBaseFn)dlsym(handle->dl, "OrtGetApiBase");
    if (!get_base) {
        write_error(error_buffer, error_capacity, "missing OrtGetApiBase symbol");
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    const OrtApiBase *base = get_base();
    if (!base || !base->GetApi) {
        write_error(error_buffer, error_capacity, "invalid OrtApiBase");
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    handle->api = base->GetApi(ORT_API_VERSION);
    if (!handle->api) {
        if (error_buffer && error_capacity > 0) {
            snprintf(error_buffer, error_capacity, "unsupported ORT API version %d", ORT_API_VERSION);
        }
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    OrtStatus *status = handle->api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "zisla-lip-reading", &handle->env);
    if (status) {
        release_status(handle->api, status, error_buffer, error_capacity);
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    status = handle->api->CreateSessionOptions(&handle->opts);
    if (status) {
        release_status(handle->api, status, error_buffer, error_capacity);
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    int threads = intra_threads > 0 ? intra_threads : 4;
    status = handle->api->SetIntraOpNumThreads(handle->opts, threads);
    if (status) {
        release_status(handle->api, status, error_buffer, error_capacity);
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    status = handle->api->CreateSession(handle->env, model_path, handle->opts, &handle->session);
    if (status) {
        release_status(handle->api, status, error_buffer, error_capacity);
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    status = handle->api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &handle->mem);
    if (status) {
        release_status(handle->api, status, error_buffer, error_capacity);
        zisla_lip_ort_unload(handle);
        return NULL;
    }
    return handle;
}

int32_t zisla_lip_ort_run(
    void *raw_handle,
    const float *video,
    int64_t frames,
    int32_t *out_token_ids,
    int64_t vocab_size,
    char *error_buffer,
    size_t error_capacity
) {
    ZislaLipOrt *handle = (ZislaLipOrt *)raw_handle;
    if (!handle || !handle->api || !handle->session || !video || !out_token_ids ||
        frames <= 0 || frames > (int64_t)(SIZE_MAX / (88 * 88 * sizeof(float))) ||
        vocab_size <= 0 || vocab_size > INT32_MAX) {
        write_error(error_buffer, error_capacity, "invalid inference arguments");
        return -1;
    }

    int64_t input_shape[5] = {1, 1, frames, 88, 88};
    size_t input_bytes = (size_t)frames * 88 * 88 * sizeof(float);
    OrtValue *input_tensor = NULL;
    OrtValue *output_tensor = NULL;
    OrtStatus *status = handle->api->CreateTensorWithDataAsOrtValue(
        handle->mem,
        (void *)video,
        input_bytes,
        input_shape,
        5,
        ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT,
        &input_tensor
    );
    if (status) {
        release_status(handle->api, status, error_buffer, error_capacity);
        return -2;
    }

    const char *input_names[] = {"video"};
    const char *output_names[] = {"log_probs"};
    status = handle->api->Run(
        handle->session,
        NULL,
        input_names,
        (const OrtValue *const *)&input_tensor,
        1,
        output_names,
        1,
        &output_tensor
    );
    handle->api->ReleaseValue(input_tensor);
    if (status) {
        release_status(handle->api, status, error_buffer, error_capacity);
        return -3;
    }

    int is_tensor = 0;
    status = handle->api->IsTensor(output_tensor, &is_tensor);
    if (status || !is_tensor) {
        if (status) {
            release_status(handle->api, status, error_buffer, error_capacity);
        } else {
            write_error(error_buffer, error_capacity, "output value is not a tensor");
        }
        handle->api->ReleaseValue(output_tensor);
        return -4;
    }

    OrtTensorTypeAndShapeInfo *shape_info = NULL;
    status = handle->api->GetTensorTypeAndShape(output_tensor, &shape_info);
    if (status) {
        release_status(handle->api, status, error_buffer, error_capacity);
        handle->api->ReleaseValue(output_tensor);
        return -4;
    }
    ONNXTensorElementDataType elem_type = ONNX_TENSOR_ELEMENT_DATA_TYPE_UNDEFINED;
    status = handle->api->GetTensorElementType(shape_info, &elem_type);
    if (status || elem_type != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT) {
        if (status) {
            release_status(handle->api, status, error_buffer, error_capacity);
        } else {
            write_error(error_buffer, error_capacity, "unexpected log_probs element type");
        }
        handle->api->ReleaseTensorTypeAndShapeInfo(shape_info);
        handle->api->ReleaseValue(output_tensor);
        return -5;
    }
    size_t dim_count = 0;
    status = handle->api->GetDimensionsCount(shape_info, &dim_count);
    if (status || dim_count != 2) {
        if (status) {
            release_status(handle->api, status, error_buffer, error_capacity);
        } else {
            write_error(error_buffer, error_capacity, "unexpected log_probs rank");
        }
        handle->api->ReleaseTensorTypeAndShapeInfo(shape_info);
        handle->api->ReleaseValue(output_tensor);
        return -5;
    }
    int64_t dims[2] = {0, 0};
    status = handle->api->GetDimensions(shape_info, dims, 2);
    handle->api->ReleaseTensorTypeAndShapeInfo(shape_info);
    if (status || dims[0] != frames || dims[1] != vocab_size) {
        if (status) {
            release_status(handle->api, status, error_buffer, error_capacity);
        } else {
            write_error(error_buffer, error_capacity, "unexpected log_probs shape");
        }
        handle->api->ReleaseValue(output_tensor);
        return -6;
    }

    float *logits = NULL;
    status = handle->api->GetTensorMutableData(output_tensor, (void **)&logits);
    if (status || !logits) {
        if (status) {
            release_status(handle->api, status, error_buffer, error_capacity);
        } else {
            write_error(error_buffer, error_capacity, "missing output tensor data");
        }
        handle->api->ReleaseValue(output_tensor);
        return -7;
    }

    for (int64_t frame_index = 0; frame_index < frames; frame_index++) {
        const float *row = logits + frame_index * vocab_size;
        int32_t best_id = 0;
        float best_score = row[0];
        for (int64_t token_index = 1; token_index < vocab_size; token_index++) {
            if (row[token_index] > best_score) {
                best_score = row[token_index];
                best_id = (int32_t)token_index;
            }
        }
        out_token_ids[frame_index] = best_id;
    }

    handle->api->ReleaseValue(output_tensor);
    return 0;
}
