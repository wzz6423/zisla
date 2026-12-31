#!/bin/zsh
set -euo pipefail

root="${0:A:h:h}"
revision=6b0f18736158554b985393be26b8305365fb3d2c
cache="$1/$revision"
contents="$2"
package="$cache/Glider"
vendor="$root/Vendor/GliderCore"
[[ -d "$vendor/swift/Sources" && -f "$vendor/config/runtime.lock" && -f "$vendor/keymap.json" ]] || {
  print -u2 "vendored Glider sources are missing"
  exit 1
}
source "$vendor/config/runtime.lock"
llama_dir="$cache/llama-lib-${LLAMA_CPP_VERSION}"
mkdir -p "$cache" "$llama_dir" "$package/Sources/GliderInference" "$package/Sources/GliderOnboarding" "$package/Sources/CGliderLlama"
mkdir -p "$contents/MacOS" "$contents/Frameworks" "$contents/Resources"
temp="$(mktemp -d "$cache/fetch.XXXXXX")"
trap 'find "$temp" -depth -delete' EXIT

function verified() {
  [[ -f "$1" && "$(shasum -a 256 "$1" | cut -d' ' -f1)" == "$2" ]]
}

function fetch() {
  curl --proto '=https' --proto-redir '=https' -fsSL --connect-timeout 20 --retry 3 "$@"
}

lm=liblitert-lm.dylib
dispatch=libLiteRtDispatch_AppleCoreAI.dylib
if ! verified "$cache/$lm" "$LIBLITERT_LM_SHA256"; then
  fetch "https://files.pythonhosted.org/packages/52/6d/2341e0fb16e79f9e7cd694ed283cd36585b295746e27b3a6275e50ee41cd/litert_lm_api_nightly-$LITERT_LM_NIGHTLY_VERSION-py3-none-macosx_12_0_arm64.whl" -o "$temp/lm.whl"
  verified "$temp/lm.whl" 7f857609007c86bdaa64dbf00c51f046297a26746ef905ed0e8e3cde076ac575 || { print -u2 "LiteRT wheel checksum mismatch"; exit 1; }
  unzip -p "$temp/lm.whl" "litert_lm/$lm" > "$temp/$lm"
  verified "$temp/$lm" "$LIBLITERT_LM_SHA256" || { print -u2 "LiteRT-LM checksum mismatch"; exit 1; }
  mv "$temp/$lm" "$cache/$lm"
fi
if ! verified "$cache/$dispatch" "$DISPATCH_LIB_SHA256"; then
  # The pinned macos_arm64 entry is a 351 KB deflate stream in Google's 597 MB multi-platform ZIP.
  fetch --range 317728810-318080258 --max-filesize 351449 \
    "https://storage.googleapis.com/litert/binaries/nightly/archive/litert_prebuilts_${APPLE_COREAI_NIGHTLY_VERSION##*dev}.zip" \
    -o "$temp/dispatch.deflate"
  python3 -c 'import sys,zlib; sys.stdout.buffer.write(zlib.decompressobj(-15).decompress(sys.stdin.buffer.read(), 1000000))' \
    < "$temp/dispatch.deflate" > "$temp/$dispatch"
  verified "$temp/$dispatch" "$DISPATCH_LIB_SHA256" || { print -u2 "Apple Core AI checksum mismatch"; exit 1; }
  mv "$temp/$dispatch" "$cache/$dispatch"
fi

llama_dylibs=(
  libllama.1.2.0.dylib
  libmtmd.1.2.0.dylib
  libggml.1.3.0.dylib
  libggml-base.1.3.0.dylib
  libggml-cpu.1.3.0.dylib
  libggml-metal.1.3.0.dylib
  libggml-blas.1.3.0.dylib
  libggml-rpc.1.3.0.dylib
)
llama_ready=1
for dylib in "${llama_dylibs[@]}"; do
  [[ -f "$llama_dir/$dylib" ]] || { llama_ready=0; break; }
done
if (( llama_ready == 0 )); then
  fetch "https://github.com/ggml-org/llama.cpp/releases/download/${LLAMA_CPP_VERSION}/llama-${LLAMA_CPP_VERSION}-bin-macos-arm64.tar.gz" \
    -o "$temp/llama-bin.tar.gz"
  verified "$temp/llama-bin.tar.gz" "$LLAMA_CPP_TARBALL_SHA256" || { print -u2 "llama.cpp tarball checksum mismatch"; exit 1; }
  mkdir -p "$temp/llama-extract"
  tar -xzf "$temp/llama-bin.tar.gz" -C "$temp/llama-extract" --strip-components=1
  for dylib in "${llama_dylibs[@]}"; do
    cp -P "$temp/llama-extract/$dylib" "$llama_dir/$dylib"
    major="${dylib%%.*}"
    rest="${dylib#*.}"
    minor_major="${rest%%.*}"
    ln -sf "$dylib" "$llama_dir/${major}.${minor_major}.dylib"
    ln -sf "${major}.${minor_major}.dylib" "$llama_dir/${major}.dylib"
  done
fi

sources="$vendor/swift/Sources"
rsync -a "$sources/" "$temp/sources/"
sed -i '' 's/CustomWords.apply(args.task)/CustomWords.apply(args.task, user: [:])/g' "$temp/sources/GliderCore/Cascade.swift"
touch -r "$temp/sources/GliderCore/Model.swift" "$temp/sources/GliderCore/Cascade.swift"
sources="$temp/sources"
rsync -a --delete "$sources/GliderLiteRT" "$sources/GliderCore" "$sources/GliderL10n" "$package/Sources/"
rsync -a "$sources/GliderOnboarding/"{DownloadManager,DownloadFooter,ModelsLock}.swift "$package/Sources/GliderOnboarding/"
rsync -a --delete "$root/Helpers/Glider/CGliderLlama/" "$package/Sources/CGliderLlama/"
rsync -a "$root/Helpers/Glider/Package.swift" "$package/"
rsync -a "$root/Helpers/Glider/GliderInference.swift" "$root/Helpers/Glider/LlamaModel.swift" "$root/Sources/Zisla/Plugins/Glide/GlideInferenceProtocol.swift" "$package/Sources/GliderInference/"
build=(swift build --package-path "$package" --triple arm64-apple-macosx27.0 -c release -Xlinker "-L$llama_dir")
"${build[@]}" --product GliderInference
bin="$("${build[@]}" --show-bin-path)"
install -m 0755 "$bin/GliderInference" "$contents/MacOS/GliderInference"
install -m 0755 "$cache/$lm" "$cache/$dispatch" "$contents/Frameworks/"
ln -sf liblitert-lm.dylib "$contents/Frameworks/liblitert-lm.so"
for dylib in "${llama_dylibs[@]}"; do
  install -m 0755 "$llama_dir/$dylib" "$contents/Frameworks/$dylib"
  major="${dylib%%.*}"
  rest="${dylib#*.}"
  minor_major="${rest%%.*}"
  ln -sf "$dylib" "$contents/Frameworks/${major}.${minor_major}.dylib"
  ln -sf "${major}.${minor_major}.dylib" "$contents/Frameworks/${major}.dylib"
done
if otool -L "$contents/MacOS/GliderInference" "$contents/Frameworks"/libllama*.dylib "$contents/Frameworks"/libmtmd*.dylib "$contents/Frameworks"/libggml*.dylib | grep -q '/opt/homebrew'; then
  print -u2 "unexpected /opt/homebrew linkage in GliderInference artifacts"
  exit 1
fi
install -m 0644 "$vendor/keymap.json" "$contents/Resources/keymap.json"
ditto "$bin/Glider_GliderL10n.bundle" "$contents/Resources/Glider_GliderL10n.bundle"
