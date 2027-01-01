import CLipReadingORT
import Darwin
import Foundation
import LipflowKit
import Testing
@testable import ZislaLipReading

struct LipReadingConcurrencyAndORTTests {
    private static let emptyFrameCrops = [UInt8](repeating: 0, count: MouthCrops.crop * MouthCrops.crop * 10)

    @Test(.timeLimit(.minutes(1)))
    func lifecycleDoesNotResurrectModelWhenUnloadedDuringLoad() async throws {
        let counter = LifecycleSessionCounter()
        let factoryEntered = AsyncGate()
        let factoryRelease = AsyncGate()
        let unloadFinished = AsyncGate()
        defer { factoryRelease.signal() }

        let lifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                counter.recordLoad()
                factoryEntered.signal()
                factoryRelease.waitBlocking()
                return TrackedSession(counter: counter, response: "STALE") {
                    unloadFinished.signal()
                }
            }
        )

        let warmUpTask = Task {
            try await lifecycle.warmUp()
        }
        await factoryEntered.wait()

        await lifecycle.unloadNow()
        factoryRelease.signal()

        await #expect(throws: CancellationError.self) {
            try await warmUpTask.value
        }
        await unloadFinished.wait()

        #expect(!(await lifecycle.isLoaded))
        #expect(counter.loads == 1)
        #expect(counter.unloads == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func lifecycleStaleLoadDoesNotClobberNewerInFlightLoad() async throws {
        let counter = LifecycleSessionCounter()
        let entered1 = AsyncGate()
        let release1 = AsyncGate()
        let unloaded1 = AsyncGate()
        let entered2 = AsyncGate()
        let release2 = AsyncGate()
        let unloaded2 = AsyncGate()
        defer {
            release1.signal()
            release2.signal()
        }

        let lifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                let index = counter.recordLoad()
                if index == 1 {
                    entered1.signal()
                    release1.waitBlocking()
                    return TrackedSession(counter: counter, response: "FIRST") {
                        unloaded1.signal()
                    }
                }
                if index == 2 {
                    entered2.signal()
                    release2.waitBlocking()
                    return TrackedSession(counter: counter, response: "SECOND") {
                        unloaded2.signal()
                    }
                }
                return TrackedSession(counter: counter, response: "UNEXPECTED") {}
            }
        )

        let warmUp1 = Task { try await lifecycle.warmUp() }
        await entered1.wait()

        await lifecycle.unloadNow()

        let warmUp2 = Task { try await lifecycle.warmUp() }
        await entered2.wait()

        release1.signal()
        await #expect(throws: CancellationError.self) {
            try await warmUp1.value
        }
        await unloaded1.wait()
        #expect(!(await lifecycle.isLoaded))

        // Joining while load 2 is still in flight must reuse load 2 rather than spawning load 3.
        let warmUp3 = Task { try await lifecycle.warmUp() }
        for _ in 0..<50 {
            await Task.yield()
        }
        release2.signal()
        try await warmUp2.value
        try await warmUp3.value

        #expect(counter.loads == 2)
        #expect(counter.unloads == 1)
        #expect(await lifecycle.isLoaded)

        await lifecycle.unloadNow()
        await unloaded2.wait()
        #expect(counter.unloads == 2)
    }

    @Test(.timeLimit(.minutes(1)))
    func lifecycleCancellingOneWaiterDoesNotUnloadSharedSession() async throws {
        let counter = LifecycleSessionCounter()
        let factoryEntered = AsyncGate()
        let factoryRelease = AsyncGate()
        let unloadFinished = AsyncGate()
        let secondCallEntered = AsyncGate()
        let nowCalls = AtomicCounter()
        defer { factoryRelease.signal() }

        let lifecycle = LipReadingModelLifecycle(
            now: {
                if nowCalls.increment() == 2 {
                    secondCallEntered.signal()
                }
                return Date(timeIntervalSince1970: 1_000)
            },
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                counter.recordLoad()
                factoryEntered.signal()
                factoryRelease.waitBlocking()
                return TrackedSession(counter: counter, response: "SHARED") {
                    unloadFinished.signal()
                }
            }
        )

        let taskA = Task {
            try await lifecycle.recognize(crops: Self.emptyFrameCrops)
        }
        await factoryEntered.wait()

        let taskB = Task {
            try await lifecycle.recognize(crops: Self.emptyFrameCrops)
        }
        await secondCallEntered.wait()
        // Wait for an actor turn so taskB is suspended on the shared loading task before taskA cancels.
        _ = await lifecycle.isLoaded

        taskA.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await taskA.value
        }

        factoryRelease.signal()
        let resultB = try await taskB.value
        #expect(resultB == "SHARED")
        #expect(await lifecycle.isLoaded)
        #expect(counter.loads == 1)
        #expect(counter.unloads == 0)

        await lifecycle.unloadNow()
        await unloadFinished.wait()
        #expect(counter.unloads == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func lifecycleUnloadNowDoesNotBlockOnRecognizeLock() async throws {
        let counter = LifecycleSessionCounter()
        let recognizeEntered = AsyncGate()
        let recognizeRelease = AsyncGate()
        let unloadEntered = AsyncGate()
        defer { recognizeRelease.signal() }

        let lifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                counter.recordLoad()
                return LockingSession(
                    counter: counter,
                    response: "LOCKED",
                    onRecognizeEntered: { recognizeEntered.signal() },
                    waitForRelease: { recognizeRelease.waitBlocking() },
                    onUnloadEntered: { unloadEntered.signal() }
                )
            }
        )

        try await lifecycle.warmUp()
        let recognizeTask = Task {
            try await lifecycle.recognize(crops: Self.emptyFrameCrops)
        }
        await recognizeEntered.wait()

        let unloadTask = Task {
            await lifecycle.unloadNow()
        }
        await unloadEntered.wait()
        // Actor state queries must remain responsive while unload waits for the session lock off-executor.
        #expect(!(await lifecycle.isLoaded))
        #expect(counter.unloads == 0)

        recognizeRelease.signal()
        #expect(try await recognizeTask.value == "LOCKED")
        await unloadTask.value
        #expect(counter.unloads == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func preCancelledDownloadFileThrowsCancelledImmediately() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-lip-precancel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let destinationURL = root.appendingPathComponent("model.onnx")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NeverRespondURLProtocol.self]
        let request = URLRequest(url: URL(string: "https://example.invalid/model.onnx")!)

        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await LipReadingModelStore.downloadFile(
                from: request,
                to: destinationURL,
                sessionConfiguration: configuration,
                onProgress: { _ in }
            )
        }

        await #expect(throws: LipReadingDownloadError.cancelled) {
            try await task.value
        }
        #expect(!FileManager.default.fileExists(atPath: destinationURL.path))
    }

    @Test(.timeLimit(.minutes(1)))
    func ortLoadReturnsNullWhenOrtGetApiBaseIsNullOrMissingGetApi() throws {
        let dir = try MockORTCompiler.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        for mode in [MockORTCompiler.BaseMode.returnsNull, .nullGetApi] {
            let dylibURL = try MockORTCompiler.compileNullBaseDylib(mode: mode, in: dir)
            var errorBuffer = [CChar](repeating: 0, count: 512)
            let handle = dylibURL.path.withCString { dylibPath in
                "unused".withCString { modelPath in
                    zisla_lip_ort_load(dylibPath, modelPath, 1, &errorBuffer, errorBuffer.count)
                }
            }
            #expect(handle == nil)
            let message = String(decoding: errorBuffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
            #expect(!message.isEmpty)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func ortRunRejectsFrameOverflowAndOversizedVocab() throws {
        let dir = try MockORTCompiler.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dylibURL = try MockORTCompiler.compileMockAPIDylib(in: dir)
        let handle = try #require(Self.loadORT(dylibURL: dylibURL, mode: "valid_float"))
        defer { zisla_lip_ort_unload(handle) }

        let video = [Float](repeating: 0, count: 88 * 88)
        var tokenIDs = [Int32](repeating: -1, count: 2)
        var errorBuffer = [CChar](repeating: 0, count: 512)

        let overflowStatus = video.withUnsafeBufferPointer { videoPtr in
            tokenIDs.withUnsafeMutableBufferPointer { idsPtr in
                zisla_lip_ort_run(
                    handle,
                    videoPtr.baseAddress,
                    Int64.max,
                    idsPtr.baseAddress,
                    3,
                    &errorBuffer,
                    errorBuffer.count
                )
            }
        }
        #expect(overflowStatus == -1)

        errorBuffer = [CChar](repeating: 0, count: 512)
        let vocabStatus = video.withUnsafeBufferPointer { videoPtr in
            tokenIDs.withUnsafeMutableBufferPointer { idsPtr in
                zisla_lip_ort_run(
                    handle,
                    videoPtr.baseAddress,
                    1,
                    idsPtr.baseAddress,
                    Int64(Int32.max) + 1,
                    &errorBuffer,
                    errorBuffer.count
                )
            }
        }
        #expect(vocabStatus == -1)
    }

    @Test(.timeLimit(.minutes(1)))
    func ortRunRejectsNonTensorAndFloat16OutputsAndAcceptsValidFloat() throws {
        let dir = try MockORTCompiler.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dylibURL = try MockORTCompiler.compileMockAPIDylib(in: dir)
        let video = [Float](repeating: 0, count: 2 * 88 * 88)

        for mode in ["not_tensor", "float16"] {
            let handle = try #require(Self.loadORT(dylibURL: dylibURL, mode: mode))
            var tokenIDs = [Int32](repeating: -1, count: 2)
            var errorBuffer = [CChar](repeating: 0, count: 512)
            let status = video.withUnsafeBufferPointer { videoPtr in
                tokenIDs.withUnsafeMutableBufferPointer { idsPtr in
                    zisla_lip_ort_run(
                        handle,
                        videoPtr.baseAddress,
                        2,
                        idsPtr.baseAddress,
                        3,
                        &errorBuffer,
                        errorBuffer.count
                    )
                }
            }
            let message = String(decoding: errorBuffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
            #expect(status != 0, "Expected mode \(mode) to fail")
            #expect(!message.isEmpty, "Expected error message for mode \(mode)")
            zisla_lip_ort_unload(handle)
        }

        let validHandle = try #require(Self.loadORT(dylibURL: dylibURL, mode: "valid_float"))
        var tokenIDs = [Int32](repeating: -1, count: 2)
        var errorBuffer = [CChar](repeating: 0, count: 512)
        let status = video.withUnsafeBufferPointer { videoPtr in
            tokenIDs.withUnsafeMutableBufferPointer { idsPtr in
                zisla_lip_ort_run(
                    validHandle,
                    videoPtr.baseAddress,
                    2,
                    idsPtr.baseAddress,
                    3,
                    &errorBuffer,
                    errorBuffer.count
                )
            }
        }
        #expect(status == 0)
        #expect(tokenIDs == [1, 0])
        zisla_lip_ort_unload(validHandle)

        // Confirm every mock OrtValue and OrtTensorTypeAndShapeInfo was released across error and success paths.
        #expect(Self.outstandingMockObjects(at: dylibURL) == 0)
    }

    private static func loadORT(dylibURL: URL, mode: String) -> UnsafeMutableRawPointer? {
        var errorBuffer = [CChar](repeating: 0, count: 512)
        return dylibURL.path.withCString { dylibPath in
            mode.withCString { modePtr in
                zisla_lip_ort_load(dylibPath, modePtr, 1, &errorBuffer, errorBuffer.count)
            }
        }
    }

    private static func outstandingMockObjects(at dylibURL: URL) -> Int32 {
        guard let dl = dlopen(dylibURL.path, RTLD_NOW | RTLD_LOCAL) else { return -1 }
        defer { dlclose(dl) }
        guard let sym = dlsym(dl, "zisla_mock_outstanding_objects") else { return -2 }
        typealias Fn = @convention(c) () -> Int32
        let fn = unsafeBitCast(sym, to: Fn.self)
        return fn()
    }
}

private final class NeverRespondURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {}
    override func stopLoading() {}
}

private final class AtomicCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    func increment() -> Int {
        lock.withLock {
            value += 1
            return value
        }
    }
}

private final class LifecycleSessionCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var loadCount = 0
    private var unloadCount = 0

    var loads: Int { lock.withLock { loadCount } }
    var unloads: Int { lock.withLock { unloadCount } }

    @discardableResult
    func recordLoad() -> Int {
        lock.withLock {
            loadCount += 1
            return loadCount
        }
    }

    func recordUnload() {
        lock.withLock {
            unloadCount += 1
        }
    }
}

private final class AsyncGate: @unchecked Sendable {
    private let condition = NSCondition()
    private var opened = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func signal() {
        let pending: [CheckedContinuation<Void, Never>]
        condition.lock()
        guard !opened else {
            condition.unlock()
            return
        }
        opened = true
        pending = waiters
        waiters.removeAll()
        condition.broadcast()
        condition.unlock()
        for waiter in pending {
            waiter.resume()
        }
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            condition.lock()
            if opened {
                condition.unlock()
                continuation.resume()
            } else {
                waiters.append(continuation)
                condition.unlock()
            }
        }
    }

    func waitBlocking() {
        condition.lock()
        while !opened {
            condition.wait()
        }
        condition.unlock()
    }
}

private final class TrackedSession: LipReadingInferenceSession, @unchecked Sendable {
    private let counter: LifecycleSessionCounter
    private let response: String
    private let onUnload: @Sendable () -> Void

    init(counter: LifecycleSessionCounter, response: String, onUnload: @escaping @Sendable () -> Void) {
        self.counter = counter
        self.response = response
        self.onUnload = onUnload
    }

    func recognize(crops _: [UInt8]) throws -> String {
        response
    }

    func unload() {
        counter.recordUnload()
        onUnload()
    }
}

private final class LockingSession: LipReadingInferenceSession, @unchecked Sendable {
    private let lock = NSLock()
    private let counter: LifecycleSessionCounter
    private let response: String
    private let onRecognizeEntered: @Sendable () -> Void
    private let waitForRelease: @Sendable () -> Void
    private let onUnloadEntered: @Sendable () -> Void

    init(
        counter: LifecycleSessionCounter,
        response: String,
        onRecognizeEntered: @escaping @Sendable () -> Void,
        waitForRelease: @escaping @Sendable () -> Void,
        onUnloadEntered: @escaping @Sendable () -> Void
    ) {
        self.counter = counter
        self.response = response
        self.onRecognizeEntered = onRecognizeEntered
        self.waitForRelease = waitForRelease
        self.onUnloadEntered = onUnloadEntered
    }

    func recognize(crops _: [UInt8]) throws -> String {
        lock.withLock {
            onRecognizeEntered()
            waitForRelease()
            return response
        }
    }

    func unload() {
        onUnloadEntered()
        lock.withLock {
            counter.recordUnload()
        }
    }
}

private enum MockORTCompiler {
    enum BaseMode {
        case returnsNull
        case nullGetApi
    }

    static func makeTempDirectory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-mock-ort-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var ortHeaderDirectory: String {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/CLipReadingORT", isDirectory: true)
            .path
    }

    private static func compile(source: String, name: String, in directory: URL) throws -> URL {
        let sourceURL = directory.appendingPathComponent("\(name).c")
        let dylibURL = directory.appendingPathComponent("lib\(name).dylib")
        try Data(source.utf8).write(to: sourceURL)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/clang")
        process.arguments = ["-shared", "-fPIC", "-I", ortHeaderDirectory, sourceURL.path, "-o", dylibURL.path]
        let stderr = Pipe()
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let output = String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            Issue.record("clang failed: \(output)")
            throw NSError(domain: "MockORTCompiler", code: Int(process.terminationStatus))
        }
        return dylibURL
    }

    static func compileNullBaseDylib(mode: BaseMode, in directory: URL) throws -> URL {
        switch mode {
        case .returnsNull:
            let source = """
            #include "onnxruntime_c_api.h"
            const OrtApiBase *OrtGetApiBase(void) {
                return NULL;
            }
            """
            return try compile(source: source, name: "mock_ort_null_base", in: directory)
        case .nullGetApi:
            let source = """
            #include "onnxruntime_c_api.h"
            static OrtApiBase g_base = {0};
            const OrtApiBase *OrtGetApiBase(void) {
                return &g_base;
            }
            """
            return try compile(source: source, name: "mock_ort_null_get_api", in: directory)
        }
    }

    static func compileMockAPIDylib(in directory: URL) throws -> URL {
        let source = #"""
        #include "onnxruntime_c_api.h"
        #include <stdint.h>
        #include <stdlib.h>
        #include <string.h>

        typedef enum {
            MODE_VALID_FLOAT = 0,
            MODE_FLOAT16 = 1,
            MODE_NOT_TENSOR = 2,
        } MockMode;

        static int32_t g_outstanding_objects = 0;
        static int g_dummy_env = 1;
        static int g_dummy_opts = 2;
        static int g_dummy_mem = 3;
        static int g_dummy_input = 4;
        static int g_dummy_output = 5;
        static int g_dummy_shape = 6;
        static float g_float_logits[6] = {-1.0f, 2.5f, 0.2f, 4.0f, -3.0f, 1.0f};
        // Sized to match 6 floats so Red/Ablation failures report assertion errors instead of OOB reads.
        static uint16_t g_float16_logits[12] = {0};

        static const char *mock_get_error_message(const OrtStatus *status) {
            return (const char *)status;
        }
        static void mock_release_status(OrtStatus *status) { (void)status; }
        static OrtStatus *mock_create_env(OrtLoggingLevel level, const char *logid, OrtEnv **out) {
            (void)level; (void)logid;
            *out = (OrtEnv *)&g_dummy_env;
            return NULL;
        }
        static void mock_release_env(OrtEnv *env) { (void)env; }
        static OrtStatus *mock_create_opts(OrtSessionOptions **out) {
            *out = (OrtSessionOptions *)&g_dummy_opts;
            return NULL;
        }
        static void mock_release_opts(OrtSessionOptions *opts) { (void)opts; }
        static OrtStatus *mock_set_threads(OrtSessionOptions *opts, int threads) {
            (void)opts; (void)threads;
            return NULL;
        }
        static OrtStatus *mock_create_session(const OrtEnv *env, const char *model_path, const OrtSessionOptions *opts, OrtSession **out) {
            (void)env; (void)opts;
            MockMode *mode = (MockMode *)malloc(sizeof(MockMode));
            if (strcmp(model_path, "float16") == 0) {
                *mode = MODE_FLOAT16;
            } else if (strcmp(model_path, "not_tensor") == 0) {
                *mode = MODE_NOT_TENSOR;
            } else {
                *mode = MODE_VALID_FLOAT;
            }
            *out = (OrtSession *)mode;
            return NULL;
        }
        static void mock_release_session(OrtSession *session) { free(session); }
        static OrtStatus *mock_create_mem(enum OrtAllocatorType type, enum OrtMemType mem_type, OrtMemoryInfo **out) {
            (void)type; (void)mem_type;
            *out = (OrtMemoryInfo *)&g_dummy_mem;
            return NULL;
        }
        static void mock_release_mem(OrtMemoryInfo *mem) { (void)mem; }
        static OrtStatus *mock_create_tensor(
            const OrtMemoryInfo *info, void *data, size_t data_len,
            const int64_t *shape, size_t shape_len, ONNXTensorElementDataType type, OrtValue **out
        ) {
            (void)info; (void)data; (void)data_len; (void)shape; (void)shape_len; (void)type;
            g_outstanding_objects += 1;
            *out = (OrtValue *)&g_dummy_input;
            return NULL;
        }
        static OrtStatus *mock_run(
            OrtSession *session, const OrtRunOptions *run_options,
            const char *const *input_names, const OrtValue *const *inputs, size_t input_len,
            const char *const *output_names, size_t output_len, OrtValue **outputs
        ) {
            (void)run_options; (void)input_names; (void)inputs; (void)input_len; (void)output_names; (void)output_len;
            MockMode mode = *(MockMode *)session;
            g_outstanding_objects += 1;
            outputs[0] = (OrtValue *)(uintptr_t)((mode == MODE_FLOAT16) ? 102 : (mode == MODE_NOT_TENSOR ? 103 : 101));
            (void)g_dummy_output;
            return NULL;
        }
        static void mock_release_value(OrtValue *value) {
            (void)value;
            g_outstanding_objects -= 1;
        }
        static OrtStatus *mock_is_tensor(const OrtValue *value, int *out) {
            uintptr_t tag = (uintptr_t)value;
            *out = (tag == 103) ? 0 : 1;
            return NULL;
        }
        static OrtStatus *mock_get_type_and_shape(const OrtValue *value, OrtTensorTypeAndShapeInfo **out) {
            uintptr_t tag = (uintptr_t)value;
            g_outstanding_objects += 1;
            *out = (OrtTensorTypeAndShapeInfo *)tag;
            (void)g_dummy_shape;
            return NULL;
        }
        static OrtStatus *mock_get_elem_type(const OrtTensorTypeAndShapeInfo *info, enum ONNXTensorElementDataType *out) {
            uintptr_t tag = (uintptr_t)info;
            *out = (tag == 102) ? ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT16 : ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT;
            return NULL;
        }
        static OrtStatus *mock_get_dim_count(const OrtTensorTypeAndShapeInfo *info, size_t *out) {
            (void)info;
            *out = 2;
            return NULL;
        }
        static OrtStatus *mock_get_dims(const OrtTensorTypeAndShapeInfo *info, int64_t *dims, size_t dim_len) {
            (void)info;
            if (dim_len >= 2) {
                dims[0] = 2;
                dims[1] = 3;
            }
            return NULL;
        }
        static void mock_release_shape_info(OrtTensorTypeAndShapeInfo *info) {
            (void)info;
            g_outstanding_objects -= 1;
        }
        static OrtStatus *mock_get_mutable_data(OrtValue *value, void **out) {
            uintptr_t tag = (uintptr_t)value;
            *out = (tag == 102) ? (void *)g_float16_logits : (void *)g_float_logits;
            return NULL;
        }

        static OrtApi g_api;
        static const OrtApi *mock_get_api(uint32_t version) {
            if (version != ORT_API_VERSION) {
                return NULL;
            }
            memset(&g_api, 0, sizeof(g_api));
            g_api.GetErrorMessage = mock_get_error_message;
            g_api.ReleaseStatus = mock_release_status;
            g_api.CreateEnv = mock_create_env;
            g_api.ReleaseEnv = mock_release_env;
            g_api.CreateSessionOptions = mock_create_opts;
            g_api.ReleaseSessionOptions = mock_release_opts;
            g_api.SetIntraOpNumThreads = mock_set_threads;
            g_api.CreateSession = mock_create_session;
            g_api.ReleaseSession = mock_release_session;
            g_api.CreateCpuMemoryInfo = mock_create_mem;
            g_api.ReleaseMemoryInfo = mock_release_mem;
            g_api.CreateTensorWithDataAsOrtValue = mock_create_tensor;
            g_api.Run = mock_run;
            g_api.ReleaseValue = mock_release_value;
            g_api.IsTensor = mock_is_tensor;
            g_api.GetTensorTypeAndShape = mock_get_type_and_shape;
            g_api.GetTensorElementType = mock_get_elem_type;
            g_api.GetDimensionsCount = mock_get_dim_count;
            g_api.GetDimensions = mock_get_dims;
            g_api.ReleaseTensorTypeAndShapeInfo = mock_release_shape_info;
            g_api.GetTensorMutableData = mock_get_mutable_data;
            return &g_api;
        }
        static const char *mock_get_version_string(void) { return "mock-ort"; }
        static OrtApiBase g_base = {mock_get_api, mock_get_version_string};

        const OrtApiBase *OrtGetApiBase(void) {
            return &g_base;
        }

        int32_t zisla_mock_outstanding_objects(void) {
            return g_outstanding_objects;
        }
        """#
        return try compile(source: source, name: "mock_ort_api", in: directory)
    }
}
