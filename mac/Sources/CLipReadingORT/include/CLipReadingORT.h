#ifndef ZISLA_CLIP_READING_ORT_H
#define ZISLA_CLIP_READING_ORT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

void *zisla_lip_ort_load(
    const char *dylib_path,
    const char *model_path,
    int32_t intra_threads,
    char *error_buffer,
    size_t error_capacity
);

int32_t zisla_lip_ort_run(
    void *handle,
    uint64_t run_id,
    const float *video,
    int64_t frames,
    int32_t *out_token_ids,
    int64_t vocab_size,
    char *error_buffer,
    size_t error_capacity
);

void zisla_lip_ort_cancel(void *handle, uint64_t run_id);

void zisla_lip_ort_unload(void *handle);

#ifdef __cplusplus
}
#endif

#endif
