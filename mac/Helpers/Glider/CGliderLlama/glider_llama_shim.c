#include "glider_llama_shim.h"

#include "ggml-backend.h"
#include "llama.h"
#include "mtmd-helper.h"
#include "mtmd.h"

#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

struct glider_llama_engine {
    struct llama_model * model;
    struct llama_context * ctx;
    const struct llama_vocab * vocab;
    mtmd_context * mtmd;
    int32_t n_batch;
    int32_t n_vocab;
    llama_token * cached_tokens;
    int32_t cached_len;
    int32_t cached_cap;
    bool kv_is_vision;
};

static pthread_mutex_t g_init_lock = PTHREAD_MUTEX_INITIALIZER;
static bool g_backend_initialized = false;

static void silent_log_callback(enum ggml_log_level level, const char * text, void * user_data) {
    (void)level;
    (void)text;
    (void)user_data;
}

static void ensure_backend_initialized(const char * frameworks_dir) {
    pthread_mutex_lock(&g_init_lock);
    if (!g_backend_initialized) {
        llama_log_set(silent_log_callback, NULL);
        mtmd_helper_log_set(silent_log_callback, NULL);
        if (frameworks_dir != NULL && frameworks_dir[0] != '\0') {
            ggml_backend_load_all_from_path(frameworks_dir);
        } else {
            ggml_backend_load_all();
        }
        llama_backend_init();
        g_backend_initialized = true;
    }
    pthread_mutex_unlock(&g_init_lock);
}

static int32_t tokenize_utf8(
    const struct llama_vocab * vocab,
    const char * text,
    bool parse_special,
    llama_token ** out_tokens
) {
    size_t len = strlen(text);
    if (len > (size_t)INT32_MAX) {
        return -1;
    }
    int32_t needed = llama_tokenize(vocab, text, (int32_t)len, NULL, 0, false, parse_special);
    int32_t cap = needed < 0 ? -needed : needed;
    if (cap <= 0) {
        return 0;
    }
    llama_token * buf = (llama_token *)malloc((size_t)cap * sizeof(llama_token));
    if (buf == NULL) {
        return -1;
    }
    int32_t count = llama_tokenize(vocab, text, (int32_t)len, buf, cap, false, parse_special);
    if (count < 0) {
        free(buf);
        return -1;
    }
    *out_tokens = buf;
    return count;
}

static void reset_kv_cache(glider_llama_engine * engine) {
    llama_memory_t mem = llama_get_memory(engine->ctx);
    if (mem != NULL) {
        llama_memory_clear(mem, true);
    }
    engine->cached_len = 0;
    engine->kv_is_vision = false;
}

static int32_t eval_tokens_for_logits(
    glider_llama_engine * engine,
    const llama_token * tokens,
    int32_t count,
    int32_t * out_last_idx
) {
    if (count <= 0) {
        return -1;
    }
    if (engine->kv_is_vision) {
        reset_kv_cache(engine);
    }
    int32_t common = 0;
    int32_t max_common = count < engine->cached_len ? count : engine->cached_len;
    while (common < max_common && engine->cached_tokens[common] == tokens[common]) {
        common++;
    }
    // Always re-evaluate at least the final token so fresh logits are available.
    if (common == count) {
        common = count - 1;
    }
    llama_memory_t mem = llama_get_memory(engine->ctx);
    if (common == 0) {
        if (mem != NULL) {
            llama_memory_clear(mem, true);
        }
        engine->cached_len = 0;
    } else if (mem == NULL || !llama_memory_seq_rm(mem, 0, (llama_pos)common, -1)) {
        if (mem != NULL) {
            llama_memory_clear(mem, true);
        }
        common = 0;
    }

    struct llama_batch_ext * batch = llama_batch_ext_init(engine->ctx);
    if (batch == NULL) {
        return -1;
    }
    int32_t last_idx = -1;
    for (int32_t offset = common; offset < count; offset += engine->n_batch) {
        llama_batch_ext_clear(batch);
        int32_t chunk = count - offset;
        if (chunk > engine->n_batch) {
            chunk = engine->n_batch;
        }
        for (int32_t i = 0; i < chunk; i++) {
            int32_t idx = llama_batch_ext_add_token(batch, 0, tokens[offset + i]);
            if (idx < 0) {
                llama_batch_ext_free(batch);
                reset_kv_cache(engine);
                return -1;
            }
            llama_pos pos = (llama_pos)(offset + i);
            if (!llama_batch_ext_set_pos(batch, idx, &pos)) {
                llama_batch_ext_free(batch);
                reset_kv_cache(engine);
                return -1;
            }
            bool want_logits = (offset + i == count - 1);
            if (want_logits) {
                llama_batch_ext_set_output_logits(batch, idx, true);
                last_idx = idx;
            }
        }
        if (llama_process(engine->ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) {
            llama_batch_ext_free(batch);
            reset_kv_cache(engine);
            return -1;
        }
    }
    llama_batch_ext_free(batch);

    if (count > engine->cached_cap) {
        llama_token * resized = (llama_token *)realloc(engine->cached_tokens, (size_t)count * sizeof(llama_token));
        if (resized != NULL) {
            engine->cached_tokens = resized;
            engine->cached_cap = count;
        }
    }
    if (count <= engine->cached_cap) {
        memcpy(engine->cached_tokens, tokens, (size_t)count * sizeof(llama_token));
        engine->cached_len = count;
    } else {
        engine->cached_len = 0;
    }
    engine->kv_is_vision = false;
    *out_last_idx = last_idx;
    return 0;
}

static int32_t greedy_decode_loop(
    glider_llama_engine * engine,
    llama_pos start_pos,
    int32_t first_logit_idx,
    int32_t max_tokens,
    char * out_buf,
    int32_t out_cap
) {
    if (out_buf == NULL || out_cap <= 1) {
        return -1;
    }
    out_buf[0] = '\0';
    int32_t out_len = 0;
    llama_pos n_past = start_pos;
    int32_t logit_idx = first_logit_idx;
    int32_t n_ctx = (int32_t)llama_n_ctx(engine->ctx);
    struct llama_batch_ext * batch = llama_batch_ext_init(engine->ctx);
    if (batch == NULL) {
        return -1;
    }

    for (int32_t step = 0; step < max_tokens && n_past < n_ctx; step++) {
        float * logits = llama_get_logits_ith(engine->ctx, logit_idx);
        if (logits == NULL) {
            llama_batch_ext_free(batch);
            return -1;
        }
        llama_token best = 0;
        float best_val = logits[0];
        for (int32_t v = 1; v < engine->n_vocab; v++) {
            if (logits[v] > best_val) {
                best_val = logits[v];
                best = v;
            }
        }
        if (llama_vocab_is_eog(engine->vocab, best)) {
            break;
        }
        char piece[256];
        int32_t piece_len = llama_token_to_piece(engine->vocab, best, piece, (int32_t)sizeof(piece), 0, false);
        if (piece_len > 0) {
            int32_t remain = out_cap - 1 - out_len;
            if (piece_len > remain) {
                piece_len = remain;
            }
            if (piece_len > 0) {
                memcpy(out_buf + out_len, piece, (size_t)piece_len);
                out_len += piece_len;
                out_buf[out_len] = '\0';
            }
            if (out_len >= out_cap - 1) {
                break;
            }
        }
        if (step + 1 >= max_tokens || n_past + 1 >= n_ctx) {
            break;
        }
        llama_batch_ext_clear(batch);
        int32_t idx = llama_batch_ext_add_token(batch, 0, best);
        if (idx < 0) {
            llama_batch_ext_free(batch);
            return -1;
        }
        llama_pos pos = n_past;
        if (!llama_batch_ext_set_pos(batch, idx, &pos)) {
            llama_batch_ext_free(batch);
            return -1;
        }
        llama_batch_ext_set_output_logits(batch, idx, true);
        if (llama_process(engine->ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) {
            llama_batch_ext_free(batch);
            reset_kv_cache(engine);
            return -1;
        }
        n_past++;
        logit_idx = idx;
    }

    llama_batch_ext_free(batch);
    return 0;
}

glider_llama_engine * glider_llama_create(
    const char * model_path,
    const char * mmproj_path,
    const char * frameworks_dir,
    int32_t n_ctx
) {
    if (model_path == NULL || model_path[0] == '\0') {
        return NULL;
    }
    ensure_backend_initialized(frameworks_dir);

    glider_llama_engine * engine = (glider_llama_engine *)calloc(1, sizeof(glider_llama_engine));
    if (engine == NULL) {
        return NULL;
    }

    struct llama_model_params mparams = llama_model_default_params();
    mparams.n_gpu_layers = 99;
    engine->model = llama_model_load_from_file(model_path, mparams);
    if (engine->model == NULL) {
        free(engine);
        return NULL;
    }

    engine->vocab = llama_model_get_vocab(engine->model);
    engine->n_vocab = llama_vocab_n_tokens(engine->vocab);
    engine->n_batch = 1024;

    struct llama_context_params cparams = llama_context_default_params();
    cparams.n_ctx = (uint32_t)(n_ctx > 0 ? n_ctx : 4096);
    cparams.n_batch = (uint32_t)engine->n_batch;
    cparams.n_ubatch = 512;
    cparams.n_threads = 4;
    cparams.n_threads_batch = 4;
    cparams.no_perf = true;
    engine->ctx = llama_init_from_model(engine->model, cparams);
    if (engine->ctx == NULL) {
        llama_model_free(engine->model);
        free(engine);
        return NULL;
    }

    if (mmproj_path != NULL && mmproj_path[0] != '\0') {
        struct mtmd_context_params vparams = mtmd_context_params_default();
        vparams.use_gpu = true;
        vparams.print_timings = false;
        vparams.n_threads = 4;
        vparams.warmup = false;
        vparams.media_marker = mtmd_default_marker();
        // Match the V3.5 training resolution budget (655,360 px ~ 640-960 image tokens).
        vparams.image_max_tokens = 1024;
        engine->mtmd = mtmd_init_from_file(mmproj_path, engine->model, vparams);
        if (engine->mtmd == NULL) {
            llama_free(engine->ctx);
            llama_model_free(engine->model);
            free(engine);
            return NULL;
        }
    }

    return engine;
}

void glider_llama_free(glider_llama_engine * engine) {
    if (engine == NULL) {
        return;
    }
    if (engine->mtmd != NULL) {
        mtmd_free(engine->mtmd);
    }
    if (engine->ctx != NULL) {
        llama_free(engine->ctx);
    }
    if (engine->model != NULL) {
        llama_model_free(engine->model);
    }
    free(engine->cached_tokens);
    free(engine);
}

static double log_sum_exp(const float * logits, int32_t n_vocab) {
    if (logits == NULL || n_vocab <= 0) {
        return -INFINITY;
    }
    float peak = logits[0];
    for (int32_t v = 1; v < n_vocab; v++) {
        if (logits[v] > peak) {
            peak = logits[v];
        }
    }
    double sum = 0.0;
    for (int32_t v = 0; v < n_vocab; v++) {
        sum += exp((double)(logits[v] - peak));
    }
    return (double)peak + log(sum);
}

static double log_softmax_at(const float * logits, int32_t n_vocab, llama_token id, double lse) {
    if (logits == NULL || id < 0 || id >= n_vocab || !isfinite(lse)) {
        return -INFINITY;
    }
    return (double)logits[id] - lse;
}

int32_t glider_llama_score(
    glider_llama_engine * engine,
    const char * prompt,
    const char * const * candidates,
    int32_t n_candidates,
    float * out_scores
) {
    if (engine == NULL || prompt == NULL || candidates == NULL || out_scores == NULL || n_candidates <= 0) {
        return -1;
    }
    int32_t result = -1;
    llama_token ** cand_toks = (llama_token **)calloc((size_t)n_candidates, sizeof(llama_token *));
    int32_t * cand_lens = (int32_t *)calloc((size_t)n_candidates, sizeof(int32_t));
    double * first_logp = (double *)malloc((size_t)n_candidates * sizeof(double));
    llama_token * prompt_tokens = NULL;
    struct llama_batch_ext * batch = NULL;
    if (cand_toks == NULL || cand_lens == NULL || first_logp == NULL) {
        goto cleanup;
    }

    int32_t max_cand_len = 0;
    bool has_multi_token = false;
    for (int32_t i = 0; i < n_candidates; i++) {
        if (candidates[i] == NULL) {
            goto cleanup;
        }
        int32_t n_tok = tokenize_utf8(engine->vocab, candidates[i], false, &cand_toks[i]);
        if (n_tok <= 0 || n_tok > 16 || cand_toks[i] == NULL) {
            goto cleanup;
        }
        cand_lens[i] = n_tok;
        if (n_tok > max_cand_len) {
            max_cand_len = n_tok;
        }
        if (n_tok > 1) {
            has_multi_token = true;
        }
    }

    int32_t n_prompt = tokenize_utf8(engine->vocab, prompt, true, &prompt_tokens);
    if (n_prompt <= 0 || prompt_tokens == NULL
        || (int64_t)n_prompt + (int64_t)max_cand_len >= (int64_t)llama_n_ctx(engine->ctx)) {
        goto cleanup;
    }

    int32_t last_idx = -1;
    if (eval_tokens_for_logits(engine, prompt_tokens, n_prompt, &last_idx) != 0) {
        goto cleanup;
    }
    const float * logits0 = llama_get_logits_ith(engine->ctx, last_idx);
    if (logits0 == NULL) {
        goto cleanup;
    }
    const double lse0 = log_sum_exp(logits0, engine->n_vocab);
    for (int32_t i = 0; i < n_candidates; i++) {
        first_logp[i] = log_softmax_at(logits0, engine->n_vocab, cand_toks[i][0], lse0);
        if (cand_lens[i] == 1) {
            out_scores[i] = (float)first_logp[i];
        }
    }

    if (has_multi_token) {
        batch = llama_batch_ext_init(engine->ctx);
        if (batch == NULL) {
            goto cleanup;
        }
        llama_memory_t mem = llama_get_memory(engine->ctx);
        for (int32_t i = 0; i < n_candidates; i++) {
            if (cand_lens[i] <= 1) {
                continue;
            }
            double total_logp = first_logp[i];
            for (int32_t k = 1; k < cand_lens[i]; k++) {
                llama_batch_ext_clear(batch);
                int32_t idx = llama_batch_ext_add_token(batch, 0, cand_toks[i][k - 1]);
                if (idx < 0) {
                    reset_kv_cache(engine);
                    goto cleanup;
                }
                llama_pos pos = (llama_pos)(n_prompt + k - 1);
                if (!llama_batch_ext_set_pos(batch, idx, &pos)) {
                    reset_kv_cache(engine);
                    goto cleanup;
                }
                llama_batch_ext_set_output_logits(batch, idx, true);
                if (llama_process(engine->ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) {
                    reset_kv_cache(engine);
                    goto cleanup;
                }
                const float * lk = llama_get_logits_ith(engine->ctx, idx);
                if (lk == NULL) {
                    reset_kv_cache(engine);
                    goto cleanup;
                }
                const double lk_lse = log_sum_exp(lk, engine->n_vocab);
                total_logp += log_softmax_at(lk, engine->n_vocab, cand_toks[i][k], lk_lse);
            }
            if (mem == NULL || !llama_memory_seq_rm(mem, 0, (llama_pos)n_prompt, -1)) {
                reset_kv_cache(engine);
                if (i + 1 < n_candidates) {
                    int32_t retry_idx = -1;
                    if (eval_tokens_for_logits(engine, prompt_tokens, n_prompt, &retry_idx) != 0) {
                        goto cleanup;
                    }
                    mem = llama_get_memory(engine->ctx);
                }
            }
            out_scores[i] = (float)total_logp;
        }
    }

    result = 0;

cleanup:
    if (batch != NULL) {
        llama_batch_ext_free(batch);
    }
    free(prompt_tokens);
    free(first_logp);
    if (cand_toks != NULL) {
        for (int32_t i = 0; i < n_candidates; i++) {
            free(cand_toks[i]);
        }
        free(cand_toks);
    }
    free(cand_lens);
    return result;
}

int32_t glider_llama_generate(
    glider_llama_engine * engine,
    const char * prompt,
    int32_t max_tokens,
    char * out_buf,
    int32_t out_cap
) {
    if (engine == NULL || prompt == NULL || max_tokens <= 0) {
        return -1;
    }
    llama_token * prompt_tokens = NULL;
    int32_t n_prompt = tokenize_utf8(engine->vocab, prompt, true, &prompt_tokens);
    if (n_prompt <= 0 || prompt_tokens == NULL || n_prompt >= (int32_t)llama_n_ctx(engine->ctx)) {
        free(prompt_tokens);
        return -1;
    }
    int32_t last_idx = -1;
    int32_t rc = eval_tokens_for_logits(engine, prompt_tokens, n_prompt, &last_idx);
    free(prompt_tokens);
    if (rc != 0) {
        return -1;
    }
    rc = greedy_decode_loop(engine, (llama_pos)n_prompt, last_idx, max_tokens, out_buf, out_cap);
    llama_memory_t mem = llama_get_memory(engine->ctx);
    if (mem != NULL) {
        if (!llama_memory_seq_rm(mem, 0, (llama_pos)n_prompt, -1)) {
            reset_kv_cache(engine);
        }
    }
    return rc;
}

int32_t glider_llama_vision_generate(
    glider_llama_engine * engine,
    const char * image_path,
    const char * prompt,
    int32_t max_tokens,
    char * out_buf,
    int32_t out_cap
) {
    if (engine == NULL || engine->mtmd == NULL || image_path == NULL || prompt == NULL || max_tokens <= 0) {
        return -1;
    }
    reset_kv_cache(engine);

    struct mtmd_helper_init_opt opt = mtmd_helper_init_opt_default();
    struct mtmd_helper_bitmap_wrapper bmp = mtmd_helper_bitmap_init_from_file(engine->mtmd, image_path, false, opt);
    if (bmp.bitmap == NULL) {
        if (bmp.video_ctx != NULL) {
            mtmd_helper_video_free(bmp.video_ctx);
        }
        return -1;
    }

    mtmd_input_chunks * chunks = mtmd_input_chunks_init();
    if (chunks == NULL) {
        mtmd_bitmap_free(bmp.bitmap);
        if (bmp.video_ctx != NULL) {
            mtmd_helper_video_free(bmp.video_ctx);
        }
        return -1;
    }

    struct mtmd_input_text input_text;
    input_text.text = prompt;
    input_text.text_len = strlen(prompt);
    input_text.add_special = false;
    input_text.parse_special = true;

    const mtmd_bitmap * bitmaps[1] = { bmp.bitmap };
    int32_t tok_rc = mtmd_tokenize(engine->mtmd, chunks, &input_text, bitmaps, 1);
    mtmd_bitmap_free(bmp.bitmap);
    if (bmp.video_ctx != NULL) {
        mtmd_helper_video_free(bmp.video_ctx);
    }
    if (tok_rc != 0) {
        mtmd_input_chunks_free(chunks);
        return -1;
    }

    llama_pos new_n_past = 0;
    int32_t eval_rc = mtmd_helper_eval_chunks(
        engine->mtmd, engine->ctx, chunks, 0, 0, engine->n_batch, true, &new_n_past
    );
    mtmd_input_chunks_free(chunks);
    engine->kv_is_vision = true;
    engine->cached_len = 0;
    if (eval_rc != 0) {
        reset_kv_cache(engine);
        return -1;
    }

    int32_t rc = greedy_decode_loop(engine, new_n_past, -1, max_tokens, out_buf, out_cap);
    reset_kv_cache(engine);
    return rc;
}
