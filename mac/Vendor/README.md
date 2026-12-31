# Vendored dependencies

**English** | [简体中文](README.zh-CN.md)

`Sparkle.xcframework` is extracted without modification from the official Sparkle 2.11.1 binary artifact:

- Source: `https://github.com/sparkle-project/Sparkle/releases/tag/2.11.1`
- Asset: `Sparkle-for-Swift-Package-Manager.zip`
- SHA-256: `a2117a9371eae8058cee212525e16c0613b553ab068e66e70642e3b0a3ef9628`
- License: MIT

The XCFramework is vendored because SwiftPM Git and artifact downloads are not reliable behind every macOS proxy configuration. Update it only after verifying the source archive checksum published in Sparkle's tagged `Package.swift`.

`MediaRemoteAdapter.framework` is built without modification from MediaRemote Adapter 0.9.1 (universal `x86_64`/`arm64`, deployment target macOS 14.0):

- Source: `https://github.com/ungive/mediaremote-adapter/releases/tag/v0.9.1`
- Commit: `ca788dc4375c50433e64c7891a8002eda2018a3d`
- License: BSD-3-Clause, copied to `Resources/MediaRemoteAdapter/LICENSE`

The helper is vendored so packaged builds can read the system Now Playing session on macOS 15.4 and newer without a network-time dependency.

`SkyLightWindow` is vendored from its upstream 1.0.0 source snapshot with unmodified source code:

- Source: `https://github.com/Lakr233/SkyLightWindow`
- Version: `1.0.0`
- Commit: `b7bd99f62a0673a99bed4bfd31098ca1dcdd10eb`
- License: MIT, copied to `SkyLightWindow/LICENSE`
- Local documentation: English/Chinese README navigation and a preview image link to the pinned upstream snapshot.

The package is local so SwiftPM does not fetch it during normal builds. To update it, manually replace `SkyLightWindow` with a verified upstream snapshot, retain its license, and update the version and commit recorded above.

`zstd.swift` is vendored from its fixed upstream 1.0.2 source snapshot:

- Source: `https://github.com/awxkee/zstd.swift`
- Version: `1.0.2`
- Commit: `475fe3175c1aacccf9f420add35bf55e69936936`
- License: CC0, copied to `zstd.swift/LICENSE.md`
- Bundled binary: upstream `libzstd.xcframework`, including its iOS, Mac Catalyst, simulator, and macOS universal slices
- Local patch: `ZStd.decompress(src:dst:)` throws when the input ends inside a frame instead of returning the partial output, following the end-of-stream check in Zstandard's streaming decompression example. Reapply it after updating the snapshot.
- Local documentation: English/Chinese README navigation and usage examples matching the bundled API.

The package is local so SwiftPM does not fetch it during normal builds. To update it, replace `zstd.swift` with a verified upstream snapshot, retain its license and binary slices, and update the version and commit recorded above. The bundled Zstandard library remains covered by `Resources/ThirdPartyLicenses/Zstandard-LICENSE.txt`.

The DDC/CI wire format and macOS transport in `Sources/ZislaKit/ExternalDisplayDDC.swift` adapt the MIT-licensed Apple silicon and Intel implementations from [MonitorControl](https://github.com/MonitorControl/MonitorControl/tree/7cfe64500d19cbbcbf82121a91c826f658a403bd) at revision `7cfe64500d19cbbcbf82121a91c826f658a403bd`. Zisla retains only capability discovery, monitor identity matching, and VCP reads and writes for brightness and speaker volume. The [license](../Resources/ThirdPartyLicenses/MonitorControl-LICENSE.txt) ships with the app. No package or executable is downloaded for DDC/CI.

`LipflowKit` is vendored as a trimmed source snapshot from [Lipflow](https://github.com/amywork777/lipflow) at commit `748ff059067b7f9c4bc3d851d09f4aabaa49d11b`:

- Source: `https://github.com/amywork777/lipflow`
- Commit: `748ff059067b7f9c4bc3d851d09f4aabaa49d11b`
- License: MIT, copied to `Resources/ThirdPartyLicenses/LipflowKit-LICENSE.txt`
- Retained scope: `Apple/FaceTracker.swift` and `Core/{Types,Alignment,Warp,Resample,MouthCrops,Normalize,CTCGreedy,Tokens,WordErrorRate}.swift` for Vision face/mouth tracking, affine mouth alignment, tensor normalization, CTC greedy decoding, and word-error matching. Upstream Core ML models, beam search, and Python app code are omitted.

The C API headers `onnxruntime_c_api.h` and `onnxruntime_ep_c_api.h` under `Sources/CLipReadingORT` are vendored unmodified from ONNX Runtime 1.23.2 (`ORT_API_VERSION` 23):

- Source: `https://github.com/microsoft/onnxruntime/releases/tag/v1.23.2`
- Version: `1.23.2`
- License: MIT, copied to `Resources/ThirdPartyLicenses/ONNXRuntime-LICENSE.txt`
- Runtime library: downloaded on demand with SHA-256 verification when the user installs the optional Lip Reading Enhancement model — `libonnxruntime.1.32.0.dylib` (ONNX Runtime `1.32.0`, ABI-compatible with `ORT_API_VERSION` 23) on Apple silicon, and `libonnxruntime.1.23.2.dylib` on Intel (upstream dropped macOS `x86_64` prebuilts after `1.23.2`).

`llama.cpp` runtime libraries and C headers used by `GliderInference` for the optional Qwen3-VL 2B Metal model:

- Source: `https://github.com/ggml-org/llama.cpp/releases/tag/b13801`
- Version: `b13801`
- Asset: `llama-b13801-bin-macos-arm64.tar.gz`
- SHA-256: `b528a0c51f007101cc419bc9141da0a6e1149ad2e063e29138359c977c344183`
- License: MIT, copied to `Resources/ThirdPartyLicenses/LlamaCpp-LICENSE.txt`
- Vendored headers: `ggml.h`, `ggml-alloc.h`, `ggml-backend.h`, `ggml-cpu.h`, `ggml-opt.h`, `gguf.h`, `llama.h`, `mtmd.h`, and `mtmd-helper.h` under `Helpers/Glider/CGliderLlama/include/`
