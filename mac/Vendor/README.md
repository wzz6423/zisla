# Vendored dependencies

**English** | [简体中文](README.zh-CN.md)

`Sparkle.xcframework` is extracted without modification from the official Sparkle 2.10.0 binary artifact:

- Source: `https://github.com/sparkle-project/Sparkle/releases/tag/2.10.0`
- Asset: `Sparkle-for-Swift-Package-Manager.zip`
- SHA-256: `17e28312b8e18ab7cdbbe09a6fb28cc55a5479ec6c371dbc07cdecd2a14fd959`
- License: MIT

The XCFramework is vendored because SwiftPM Git and artifact downloads are not reliable behind every macOS proxy configuration. Update it only after verifying the source archive checksum published in Sparkle's tagged `Package.swift`.

`MediaRemoteAdapter.framework` is built without modification from MediaRemote Adapter 0.7.6:

- Source: `https://github.com/ungive/mediaremote-adapter/releases/tag/v0.7.6`
- Commit: `3ac3d4bdf862c7b5399b4fba4df5689f5c38609a`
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

The C API headers `onnxruntime_c_api.h` and `onnxruntime_ep_c_api.h` under `Sources/CLipReadingORT` are vendored unmodified from ONNX Runtime 1.23.2:

- Source: `https://github.com/microsoft/onnxruntime/releases/tag/v1.23.2`
- Version: `1.23.2`
- License: MIT, copied to `Resources/ThirdPartyLicenses/ONNXRuntime-LICENSE.txt`
- Runtime library: `libonnxruntime.1.23.2.dylib` is downloaded on demand with SHA-256 verification when the user installs the optional Lip Reading Enhancement model.

`llama.cpp` runtime libraries and C headers used by `GliderInference` for the optional Qwen3-VL 2B Metal model:

- Source: `https://github.com/ggml-org/llama.cpp/releases/tag/b13743`
- Version: `b13743`
- Asset: `llama-b13743-bin-macos-arm64.tar.gz`
- SHA-256: `fb427cec41ab9f33b0be11c321cf532b4e469b486a2db37fcaff3ae5c09f313d`
- License: MIT, copied to `Resources/ThirdPartyLicenses/LlamaCpp-LICENSE.txt`
- Vendored headers: `ggml.h`, `ggml-alloc.h`, `ggml-backend.h`, `ggml-cpu.h`, `ggml-opt.h`, `gguf.h`, `llama.h`, `mtmd.h`, and `mtmd-helper.h` under `Helpers/Glider/CGliderLlama/include/`
