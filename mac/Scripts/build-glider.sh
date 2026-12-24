#!/bin/zsh
set -euo pipefail

root="${0:A:h:h}"
revision=0a81ba1096de849c6325734f5a9dd451b71a54a7
cache="$1/$revision"
contents="$2"
package="$cache/Glider"
mkdir -p "$cache" "$package/Sources/GliderInference" "$package/Sources/SkyfallOnboarding"
temp="$(mktemp -d "$cache/fetch.XXXXXX")"
trap 'find "$temp" -depth -delete' EXIT

function verified() {
  [[ -f "$1" && "$(shasum -a 256 "$1" | cut -d' ' -f1)" == "$2" ]]
}

function fetch() {
  curl --proto '=https' --proto-redir '=https' -fsSL --connect-timeout 20 --retry 3 "$@"
}

source_hash=2f3086768e98868c7668e6ceebc034af9330a606c652ab1b479bfcac0dd8a6b9
if ! verified "$cache/skyfall.tar.gz" "$source_hash"; then
  fetch "https://codeload.github.com/PycKamil/skyfall/tar.gz/$revision" -o "$temp/source.tar.gz"
  verified "$temp/source.tar.gz" "$source_hash" || { print -u2 "Skyfall source checksum mismatch"; exit 1; }
  mv "$temp/source.tar.gz" "$cache/skyfall.tar.gz"
fi
tar -xzf "$cache/skyfall.tar.gz" -C "$temp" --strip-components 1 \
  "skyfall-$revision/config/runtime.lock" "skyfall-$revision/keymap.json" "skyfall-$revision/swift/Sources"
source "$temp/config/runtime.lock"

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

sources="$temp/swift/Sources"
sed -i '' 's/CustomWords.apply(args.task)/CustomWords.apply(args.task, user: [:])/g' "$sources/SkyfallCore/Cascade.swift"
touch -r "$sources/SkyfallCore/Model.swift" "$sources/SkyfallCore/Cascade.swift"
rsync -a --delete "$sources/SkyfallLiteRT" "$sources/SkyfallCore" "$sources/SkyfallL10n" "$package/Sources/"
rsync -a "$sources/SkyfallOnboarding/"{DownloadManager,DownloadFooter,ModelsLock}.swift "$package/Sources/SkyfallOnboarding/"
rsync -a "$root/Helpers/Glider/Package.swift" "$package/"
rsync -a "$root/Helpers/Glider/GliderInference.swift" "$root/Sources/Zisla/Plugins/Glide/GlideInferenceProtocol.swift" "$package/Sources/GliderInference/"
build=(swift build --package-path "$package" --triple arm64-apple-macosx27.0 -c release)
"${build[@]}" --product GliderInference
bin="$("${build[@]}" --show-bin-path)"
install -m 0755 "$bin/GliderInference" "$contents/MacOS/GliderInference"
install -m 0755 "$cache/$lm" "$cache/$dispatch" "$contents/Frameworks/"
ln -sf liblitert-lm.dylib "$contents/Frameworks/liblitert-lm.so"
install -m 0644 "$temp/keymap.json" "$contents/Resources/keymap.json"
ditto "$bin/Glider_SkyfallL10n.bundle" "$contents/Resources/Glider_SkyfallL10n.bundle"
