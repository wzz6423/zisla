//! Raw C ABI bindings for the LiteRT-LM C library (`liblitert-lm.dylib`).
//!
//! Every symbol mirrors the ctypes signatures declared in the `litert_lm`
//! Python package's `_ffi.py` (the Rust reference in `src/llm/ffi.rs` is the
//! authoritative port). All handles are opaque `void *` pointers; every
//! function returns a status code (0 = OK).
//!
//! The library is loaded once with `dlopen`; the symbol table is resolved
//! eagerly in `LitertLib.open`. Safe wrappers live in `Engine.swift`.

import Foundation

/// `KLiteRtLmStatus` code returned by every C function.
public typealias LitertStatus = Int32

public let STATUS_OK: LitertStatus = 0

/// `InputDataType`: plain text (UTF-8 bytes).
public let INPUT_DATA_TYPE_TEXT: Int32 = 0
/// `SamplerType::UNSPECIFIED` — the sampler values are set field by field.
public let SAMPLER_TYPE_UNSPECIFIED: Int32 = 0

/// A Glider error carrying a human-readable message (the `anyhow::Error`
/// stand-in across the port).
public struct GliderError: Error, CustomStringConvertible {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// Callback handed to `litert_lm_conversation_send_message_stream`; invoked on
/// a C++ thread once per streamed chunk while the send call blocks.
public typealias StreamCallback =
    @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void

/// Compose the library's thread-local last error into a status message.
/// Call on the same thread that made the C call, right after it — the
/// contract of `litert_lm_get_last_error_message`.
public func litertStatusMessage(_ lib: LitertLib, funcName: String, status: LitertStatus) -> String {
    var message = "\(funcName) returned status \(status)"
    let pointer = lib.getLastErrorMessage()
    if let pointer {
        let text = String(cString: pointer)
        if !text.isEmpty {
            message += ": \(text)"
        }
    }
    return message
}

/// The resolved symbol table of one loaded `liblitert-lm.dylib`.
public final class LitertLib: @unchecked Sendable {
    private let handle: UnsafeMutableRawPointer

    // -- input data --
    public let getLastErrorMessage: @convention(c) () -> UnsafePointer<CChar>?
    public let inputDataCreate: @convention(c) (Int32, UnsafeMutableRawPointer?, Int, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let inputDataDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus

    // -- engine settings --
    public let engineSettingsCreate: @convention(c) (UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let engineSettingsDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let engineSettingsSetMaxNumTokens: @convention(c) (UnsafeMutableRawPointer?, Int32) -> LitertStatus
    public let engineSettingsSetLitertDispatchLibDir: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?) -> LitertStatus
    public let engineSettingsSetCacheDir: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?) -> LitertStatus

    public let engineSettingsSetSpeculativeDecodingConfig: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> LitertStatus
    public let speculativeDecodingConfigCreate: @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let speculativeDecodingConfigDelete: @convention(c) (UnsafeMutableRawPointer?) -> Void
    public let speculativeDecodingConfigSetMode: @convention(c) (UnsafeMutableRawPointer?, Int32) -> LitertStatus

    // -- engine --
    public let engineCreate: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let engineDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let engineCreateSession: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus

    // -- sampler --
    public let samplerParamsCreate: @convention(c) (Int32, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let samplerParamsDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let samplerParamsSetTopK: @convention(c) (UnsafeMutableRawPointer?, Int32) -> LitertStatus
    public let samplerParamsSetTemperature: @convention(c) (UnsafeMutableRawPointer?, Float) -> LitertStatus

    // -- session config --
    public let sessionConfigCreate: @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let sessionConfigDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let sessionConfigSetApplyPromptTemplate: @convention(c) (UnsafeMutableRawPointer?, Bool) -> LitertStatus
    public let sessionConfigSetSamplerParams: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> LitertStatus
    public let sessionConfigSetMaxOutputTokens: @convention(c) (UnsafeMutableRawPointer?, Int32) -> LitertStatus

    // -- session --
    public let sessionDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let sessionClone: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let sessionRunPrefill: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>?, Int) -> LitertStatus
    public let sessionRunTextScoring: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<UnsafePointer<CChar>?>?, Int, Bool, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus

    // -- responses --
    public let responsesDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let responsesGetNumCandidates: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<UInt>?) -> LitertStatus
    public let responsesHasScoreAt: @convention(c) (UnsafeMutableRawPointer?, UInt, UnsafeMutablePointer<Bool>?) -> LitertStatus
    public let responsesGetScoreAt: @convention(c) (UnsafeMutableRawPointer?, UInt, UnsafeMutablePointer<Float>?) -> LitertStatus

    // -- thinking config --
    public let thinkingConfigCreate: @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let thinkingConfigDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let thinkingConfigSetEnableThinking: @convention(c) (UnsafeMutableRawPointer?, Bool) -> LitertStatus
    public let thinkingConfigSetThinkingTokenBudget: @convention(c) (UnsafeMutableRawPointer?, Int32) -> LitertStatus

    // -- conversation config --
    public let conversationConfigCreate: @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let conversationConfigDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let conversationConfigSetSessionConfig: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> LitertStatus
    public let conversationConfigSetThinkingConfig: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> LitertStatus

    // -- conversation --
    public let conversationCreate: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let conversationDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let conversationSendMessageStream: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafeMutableRawPointer?, StreamCallback, UnsafeMutableRawPointer?) -> LitertStatus
    public let conversationOptionalArgsCreate: @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>?) -> LitertStatus
    public let conversationOptionalArgsDelete: @convention(c) (UnsafeMutableRawPointer?) -> LitertStatus
    public let conversationOptionalArgsSetMaxOutputTokens: @convention(c) (UnsafeMutableRawPointer?, Int32) -> LitertStatus

    // -- stream chunks --
    public let streamChunkGetText: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafePointer<CChar>?>?) -> LitertStatus
    public let streamChunkIsFinal: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<Bool>?) -> LitertStatus
    public let streamChunkGetError: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<UnsafePointer<CChar>?>?) -> LitertStatus
    public let streamChunkGetStatusCode: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutablePointer<Int32>?) -> LitertStatus

    private init(handle: UnsafeMutableRawPointer, path: String) throws {
        self.handle = handle
        self.getLastErrorMessage = try Self.symbol(handle, "litert_lm_get_last_error_message", path: path)
        self.inputDataCreate = try Self.symbol(handle, "litert_lm_input_data_create", path: path)
        self.inputDataDelete = try Self.symbol(handle, "litert_lm_input_data_delete", path: path)
        self.engineSettingsCreate = try Self.symbol(handle, "litert_lm_engine_settings_create", path: path)
        self.engineSettingsDelete = try Self.symbol(handle, "litert_lm_engine_settings_delete", path: path)
        self.engineSettingsSetMaxNumTokens = try Self.symbol(handle, "litert_lm_engine_settings_set_max_num_tokens", path: path)
        self.engineSettingsSetLitertDispatchLibDir = try Self.symbol(handle, "litert_lm_engine_settings_set_litert_dispatch_lib_dir", path: path)
        self.engineSettingsSetCacheDir = try Self.symbol(handle, "litert_lm_engine_settings_set_cache_dir", path: path)
        self.engineSettingsSetSpeculativeDecodingConfig = try Self.symbol(handle, "litert_lm_engine_settings_set_speculative_decoding_config", path: path)
        self.speculativeDecodingConfigCreate = try Self.symbol(handle, "litert_lm_speculative_decoding_config_create", path: path)
        self.speculativeDecodingConfigDelete = try Self.symbol(handle, "litert_lm_speculative_decoding_config_delete", path: path)
        self.speculativeDecodingConfigSetMode = try Self.symbol(handle, "litert_lm_speculative_decoding_config_set_mode", path: path)
        self.engineCreate = try Self.symbol(handle, "litert_lm_engine_create", path: path)
        self.engineDelete = try Self.symbol(handle, "litert_lm_engine_delete", path: path)
        self.engineCreateSession = try Self.symbol(handle, "litert_lm_engine_create_session", path: path)
        self.samplerParamsCreate = try Self.symbol(handle, "litert_lm_sampler_params_create", path: path)
        self.samplerParamsDelete = try Self.symbol(handle, "litert_lm_sampler_params_delete", path: path)
        self.samplerParamsSetTopK = try Self.symbol(handle, "litert_lm_sampler_params_set_top_k", path: path)
        self.samplerParamsSetTemperature = try Self.symbol(handle, "litert_lm_sampler_params_set_temperature", path: path)
        self.sessionConfigCreate = try Self.symbol(handle, "litert_lm_session_config_create", path: path)
        self.sessionConfigDelete = try Self.symbol(handle, "litert_lm_session_config_delete", path: path)
        self.sessionConfigSetApplyPromptTemplate = try Self.symbol(handle, "litert_lm_session_config_set_apply_prompt_template", path: path)
        self.sessionConfigSetSamplerParams = try Self.symbol(handle, "litert_lm_session_config_set_sampler_params", path: path)
        self.sessionConfigSetMaxOutputTokens = try Self.symbol(handle, "litert_lm_session_config_set_max_output_tokens", path: path)
        self.sessionDelete = try Self.symbol(handle, "litert_lm_session_delete", path: path)
        self.sessionClone = try Self.symbol(handle, "litert_lm_session_clone", path: path)
        self.sessionRunPrefill = try Self.symbol(handle, "litert_lm_session_run_prefill", path: path)
        self.sessionRunTextScoring = try Self.symbol(handle, "litert_lm_session_run_text_scoring", path: path)
        self.responsesDelete = try Self.symbol(handle, "litert_lm_responses_delete", path: path)
        self.responsesGetNumCandidates = try Self.symbol(handle, "litert_lm_responses_get_num_candidates", path: path)
        self.responsesHasScoreAt = try Self.symbol(handle, "litert_lm_responses_has_score_at", path: path)
        self.responsesGetScoreAt = try Self.symbol(handle, "litert_lm_responses_get_score_at", path: path)
        self.thinkingConfigCreate = try Self.symbol(handle, "litert_lm_thinking_config_create", path: path)
        self.thinkingConfigDelete = try Self.symbol(handle, "litert_lm_thinking_config_delete", path: path)
        self.thinkingConfigSetEnableThinking = try Self.symbol(handle, "litert_lm_thinking_config_set_enable_thinking", path: path)
        self.thinkingConfigSetThinkingTokenBudget = try Self.symbol(handle, "litert_lm_thinking_config_set_thinking_token_budget", path: path)
        self.conversationConfigCreate = try Self.symbol(handle, "litert_lm_conversation_config_create", path: path)
        self.conversationConfigDelete = try Self.symbol(handle, "litert_lm_conversation_config_delete", path: path)
        self.conversationConfigSetSessionConfig = try Self.symbol(handle, "litert_lm_conversation_config_set_session_config", path: path)
        self.conversationConfigSetThinkingConfig = try Self.symbol(handle, "litert_lm_conversation_config_set_thinking_config", path: path)
        self.conversationCreate = try Self.symbol(handle, "litert_lm_conversation_create", path: path)
        self.conversationDelete = try Self.symbol(handle, "litert_lm_conversation_delete", path: path)
        self.conversationSendMessageStream = try Self.symbol(handle, "litert_lm_conversation_send_message_stream", path: path)
        self.conversationOptionalArgsCreate = try Self.symbol(handle, "litert_lm_conversation_optional_args_create", path: path)
        self.conversationOptionalArgsDelete = try Self.symbol(handle, "litert_lm_conversation_optional_args_delete", path: path)
        self.conversationOptionalArgsSetMaxOutputTokens = try Self.symbol(handle, "litert_lm_conversation_optional_args_set_max_output_tokens", path: path)
        self.streamChunkGetText = try Self.symbol(handle, "litert_lm_stream_chunk_get_text", path: path)
        self.streamChunkIsFinal = try Self.symbol(handle, "litert_lm_stream_chunk_is_final", path: path)
        self.streamChunkGetError = try Self.symbol(handle, "litert_lm_stream_chunk_get_error", path: path)
        self.streamChunkGetStatusCode = try Self.symbol(handle, "litert_lm_stream_chunk_get_status_code", path: path)
    }

    /// Load `path` and resolve every symbol up front.
    public static func open(path: String) throws -> LitertLib {
        guard let handle = dlopen(path, RTLD_NOW) else {
            throw GliderError(
                "could not load the LiteRT-LM library \(path) (pass --litert-lib or set GLIDER_LITERT_LIB)"
            )
        }
        return try LitertLib(handle: handle, path: path)
    }

    private static func symbol<T>(
        _ handle: UnsafeMutableRawPointer, _ name: String, path: String
    ) throws -> T {
        guard let address = dlsym(handle, name) else {
            throw GliderError("\(path) does not export \(name) (a LiteRT-LM C library)")
        }
        return unsafeBitCast(address, to: T.self)
    }

    deinit {
        dlclose(handle)
    }
}