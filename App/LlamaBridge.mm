#import "LlamaBridge.h"

#import <llama/llama.h>
#import <llama/mtmd.h>
#import <llama/mtmd-helper.h>

#include <string>
#include <vector>

static void sd_log_quiet(enum ggml_log_level, const char *, void *) {}

@implementation SDLlamaDescriber {
    llama_model *_model;
    llama_context *_ctx;
    mtmd_context *_mtmd;
    NSString *_errorMessage;
}

+ (NSString *)bundledRuntimeInfo {
    const char *info = llama_print_system_info();
    return info ? [NSString stringWithUTF8String:info] : @"llama.cpp (no system info)";
}

- (NSString *)errorMessage { return _errorMessage; }
- (BOOL)isLoaded { return _model != nullptr && _ctx != nullptr && _mtmd != nullptr; }

- (BOOL)fail:(NSString *)message {
    _errorMessage = message;
    [self unload];
    return NO;
}

- (BOOL)loadModelAtPath:(NSString *)modelPath mmprojPath:(NSString *)mmprojPath {
    [self unload];
    _errorMessage = nil;
    llama_log_set(sd_log_quiet, nullptr);
    mtmd_log_set(sd_log_quiet, nullptr);
    llama_backend_init();

    llama_model_params mparams = llama_model_default_params();
    mparams.n_gpu_layers = -1; // all layers on Metal where available
    _model = llama_model_load_from_file(modelPath.UTF8String, mparams);
    if (!_model) {
        return [self fail:[NSString stringWithFormat:
            @"llama.cpp could not load the model file %@. It may be incomplete or not a supported GGUF.",
            modelPath.lastPathComponent]];
    }

    llama_context_params cparams = llama_context_default_params();
    cparams.n_ctx = 4096;
    cparams.n_batch = 1024;
    cparams.n_ubatch = 512;
    cparams.flash_attn_type = LLAMA_FLASH_ATTN_TYPE_AUTO;
    _ctx = llama_init_from_model(_model, cparams);
    if (!_ctx) {
        return [self fail:@"llama.cpp could not create an inference context (out of memory?)."];
    }

    mtmd_context_params vparams = mtmd_context_params_default();
    vparams.use_gpu = true;
    vparams.print_timings = false;
    vparams.warmup = false;
    _mtmd = mtmd_init_from_file(mmprojPath.UTF8String, _model, vparams);
    if (!_mtmd) {
        return [self fail:[NSString stringWithFormat:
            @"llama.cpp could not load the vision projector %@. It must match the model.",
            mmprojPath.lastPathComponent]];
    }
    if (!mtmd_support_vision(_mtmd)) {
        return [self fail:@"The downloaded projector does not support vision input."];
    }
    return YES;
}

- (nullable NSString *)describeRGB:(NSData *)rgbData
                             width:(NSInteger)width
                            height:(NSInteger)height
                            prompt:(NSString *)prompt
                         maxTokens:(NSInteger)maxTokens {
    _errorMessage = nil;
    if (![self isLoaded]) {
        _errorMessage = @"llama.cpp model is not loaded.";
        return nil;
    }
    if (width <= 0 || height <= 0 ||
        rgbData.length < (NSUInteger)(width * height * 3)) {
        _errorMessage = @"Frame pixels were missing or the wrong size.";
        return nil;
    }

    // Fresh sequence per frame.
    llama_memory_clear(llama_get_memory(_ctx), true);

    const char *marker = mtmd_default_marker();
    std::string userContent = std::string(marker) + "\n" + prompt.UTF8String;

    // Apply the model's own chat template when the GGUF carries one.
    std::string formatted;
    const char *tmpl = llama_model_chat_template(_model, nullptr);
    if (tmpl) {
        llama_chat_message msg{"user", userContent.c_str()};
        int32_t need = llama_chat_apply_template(tmpl, &msg, 1, true, nullptr, 0);
        if (need > 0) {
            std::vector<char> buf((size_t)need + 1);
            int32_t wrote = llama_chat_apply_template(tmpl, &msg, 1, true, buf.data(), (int32_t)buf.size());
            if (wrote > 0) formatted.assign(buf.data(), (size_t)wrote);
        }
    }
    if (formatted.empty()) {
        // SmolVLM-style fallback.
        formatted = "<|im_start|>User:" + userContent + "<end_of_utterance>\nAssistant:";
    }

    mtmd_bitmap *bitmap = mtmd_bitmap_init((uint32_t)width, (uint32_t)height,
                                           (const unsigned char *)rgbData.bytes);
    if (!bitmap) {
        _errorMessage = @"Could not prepare the frame for the vision model.";
        return nil;
    }
    mtmd_input_text text{formatted.c_str(), formatted.size(), true, true};
    const mtmd_bitmap *bitmaps[1] = {bitmap};
    mtmd_input_chunks *chunks = mtmd_input_chunks_init();
    int32_t tokRc = mtmd_tokenize(_mtmd, chunks, &text, bitmaps, 1);
    mtmd_bitmap_free(bitmap);
    if (tokRc != 0) {
        mtmd_input_chunks_free(chunks);
        _errorMessage = [NSString stringWithFormat:
            @"Vision tokenisation failed (code %d). The model and projector may not match.", tokRc];
        return nil;
    }

    llama_pos nPast = 0;
    int32_t evalRc = mtmd_helper_eval_chunks(_mtmd, _ctx, chunks, 0, 0,
                                             (int32_t)llama_n_batch(_ctx), true, &nPast);
    mtmd_input_chunks_free(chunks);
    if (evalRc != 0) {
        _errorMessage = [NSString stringWithFormat:
            @"Vision evaluation failed (code %d). Apple Vision fallback will be used.", evalRc];
        return nil;
    }

    const llama_vocab *vocab = llama_model_get_vocab(_model);
    llama_sampler *sampler = llama_sampler_chain_init(llama_sampler_chain_default_params());
    llama_sampler_chain_add(sampler, llama_sampler_init_top_k(40));
    llama_sampler_chain_add(sampler, llama_sampler_init_top_p(0.9f, 1));
    llama_sampler_chain_add(sampler, llama_sampler_init_temp(0.2f));
    llama_sampler_chain_add(sampler, llama_sampler_init_dist(42));

    std::string output;
    llama_batch_ext *batch = llama_batch_ext_init(_ctx);
    for (NSInteger i = 0; i < maxTokens; i++) {
        llama_token token = llama_sampler_sample(sampler, _ctx, -1);
        if (llama_vocab_is_eog(vocab, token)) break;
        char piece[256];
        int32_t n = llama_token_to_piece(vocab, token, piece, sizeof(piece), 0, false);
        if (n > 0) output.append(piece, (size_t)n);

        llama_batch_ext_clear(batch);
        int32_t idx = llama_batch_ext_add_token(batch, 0, token);
        if (idx < 0) break;
        llama_pos pos = nPast;
        llama_batch_ext_set_pos(batch, idx, &pos);
        llama_batch_ext_set_output_logits(batch, idx, true);
        if (llama_process(_ctx, LLAMA_PROCESS_TYPE_DECODE, batch) != 0) break;
        nPast++;
        if (nPast >= (llama_pos)llama_n_ctx(_ctx) - 1) break;
    }
    llama_batch_ext_free(batch);
    llama_sampler_free(sampler);

    NSString *result = [[NSString stringWithUTF8String:output.c_str()]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (result.length == 0) {
        _errorMessage = @"The vision model produced no description for this frame.";
        return nil;
    }
    return result;
}

- (void)unload {
    if (_mtmd) { mtmd_free(_mtmd); _mtmd = nullptr; }
    if (_ctx) { llama_free(_ctx); _ctx = nullptr; }
    if (_model) { llama_model_free(_model); _model = nullptr; }
}

- (void)dealloc { [self unload]; }

@end
