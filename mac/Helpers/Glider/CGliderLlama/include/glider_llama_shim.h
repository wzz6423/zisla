#ifndef GLIDER_LLAMA_SHIM_H
#define GLIDER_LLAMA_SHIM_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct glider_llama_engine glider_llama_engine;

// Loads ggml backends from frameworks_dir (if non-NULL), initializes the text model,
// context, and multimodal projector (if mmproj_path is non-NULL).
// Returns NULL on failure.
glider_llama_engine * glider_llama_create(
    const char * model_path,
    const char * mmproj_path,
    const char * frameworks_dir,
    int32_t n_ctx
);

void glider_llama_free(glider_llama_engine * engine);

// Evaluates prompt (reusing the longest matching KV prefix) and writes the raw logit
// for each single-token candidate into out_scores.
// Returns 0 on success, -2 if any candidate spans more than one token, -1 on error.
int32_t glider_llama_score(
    glider_llama_engine * engine,
    const char * prompt,
    const char * const * candidates,
    int32_t n_candidates,
    float * out_scores
);

// Runs greedy text generation for prompt, writing UTF-8 output into out_buf.
// Returns 0 on success, -1 on error.
int32_t glider_llama_generate(
    glider_llama_engine * engine,
    const char * prompt,
    int32_t max_tokens,
    char * out_buf,
    int32_t out_cap
);

// Runs greedy multimodal generation on image_path with prompt containing "<__media__>".
// Returns 0 on success, -1 on error.
int32_t glider_llama_vision_generate(
    glider_llama_engine * engine,
    const char * image_path,
    const char * prompt,
    int32_t max_tokens,
    char * out_buf,
    int32_t out_cap
);

#ifdef __cplusplus
}
#endif

#endif
