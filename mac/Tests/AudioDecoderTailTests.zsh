#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-audio-decoder-tail.XXXXXX")"
trap 'find "$TEST_ROOT" -depth -delete' EXIT

python3 - "$ROOT" "$TEST_ROOT" "$@" <<'PYTHON'
from pathlib import Path
import os
import signal
import subprocess
import sys

root, temporary = map(Path, sys.argv[1:3])
swift = Path(subprocess.check_output(["xcrun", "--find", "swift"], text=True).strip())
platform = Path(subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-platform-path"], text=True).strip())
sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
binary_directory = Path(subprocess.check_output([
    "swift", "build", *sys.argv[3:], "--show-bin-path"], text=True).strip())
host = temporary / "swift-testing-host"
subprocess.run([str(swift.parent / "swiftc"), "-swift-version", "6", "-parse-as-library",
    str(root / "Scripts/SwiftTestingHost.swift"), "-F", str(platform / "Developer/Library/Frameworks"),
    "-sdk", sdk, "-o", str(host)], check=True)

# Injected callbacks and EOF stalls affect only this host.
source = temporary / "DecoderTail.m"
source.write_text(r'''#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#include <math.h>

static const void *readerKey = &readerKey;
static const void *positionKey = &positionKey;
static BOOL (*originalStart)(id, SEL);
static CMSampleBufferRef (*originalRead)(id, SEL);
static CMSampleBufferRef (*originalTrackRead)(id, SEL);

static double lastAudibleFrame(AVAssetReader *reader) {
    double end = 0;
    for (AVAssetReaderOutput *output in reader.outputs) {
        if (![output isKindOfClass:[AVAssetReaderAudioMixOutput class]]) continue;
        for (AVAssetTrack *track in [(AVAssetReaderAudioMixOutput *)output audioTracks]) {
            for (AVAssetTrackSegment *segment in track.segments) {
                if (!segment.isEmpty) {
                    end = MAX(end, CMTimeGetSeconds(CMTimeRangeGetEnd(segment.timeMapping.target)) * 48000);
                }
            }
        }
    }
    return end;
}

static BOOL startReading(id reader, SEL command) {
    for (AVAssetReaderOutput *output in [reader outputs]) {
        if ([output isKindOfClass:[AVAssetReaderAudioMixOutput class]] ||
            ([output isKindOfClass:[AVAssetReaderTrackOutput class]] &&
             [[(AVAssetReaderTrackOutput *)output track].mediaType isEqualToString:AVMediaTypeAudio])) {
            objc_setAssociatedObject(output, readerKey, reader, OBJC_ASSOCIATION_ASSIGN);
            objc_setAssociatedObject(output, positionKey, @0, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    return originalStart(reader, command);
}

static CMSampleBufferRef nextSample(id output, SEL command, CMSampleBufferRef (*read)(id, SEL)) {
    AVAssetReader *reader = objc_getAssociatedObject(output, readerKey);
    NSNumber *position = objc_getAssociatedObject(output, positionKey);
    // Keep the main run loop responsive while a synchronous audio read waits for a callback.
    if (reader && [position longLongValue] == 0) {
        dispatch_semaphore_t callback = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_main_queue(), ^{ dispatch_semaphore_signal(callback); });
        fputs("Zisla regression: main run loop callback armed\n", stderr);
        fflush(stderr);
        dispatch_semaphore_wait(callback, DISPATCH_TIME_FOREVER);
    }
    // An unbounded reader can stall before returning its final PCM packet.
    BOOL mixed = [output isKindOfClass:[AVAssetReaderAudioMixOutput class]];
    if (mixed && reader && ([position longLongValue] >= llround(lastAudibleFrame(reader)) ||
        (!CMTIME_IS_NUMERIC(reader.timeRange.duration) && [position longLongValue] > 0 &&
         [position longLongValue] + 2048 >= llround(lastAudibleFrame(reader))))) {
        fputs("Zisla regression: stalled decoder EOF\n", stderr);
        fflush(stderr);
        dispatch_semaphore_wait(dispatch_semaphore_create(0), DISPATCH_TIME_FOREVER);
    }
    CMSampleBufferRef sample = read(output, command);
    if (reader && sample) {
        int64_t end = llround(CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample)) * 48000)
            + CMSampleBufferGetNumSamples(sample);
        objc_setAssociatedObject(output, positionKey, @(end), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (mixed && end >= llround(lastAudibleFrame(reader))) {
            fputs("Zisla regression: decoder EOF stall armed\n", stderr);
        }
    }
    return sample;
}

static CMSampleBufferRef nextMixedSample(id output, SEL command) {
    return nextSample(output, command, originalRead);
}

static CMSampleBufferRef nextTrackSample(id output, SEL command) {
    return nextSample(output, command, originalTrackRead);
}

__attribute__((constructor)) static void installTailDelay(void) {
    @autoreleasepool {
        Method start = class_getInstanceMethod([AVAssetReader class], @selector(startReading));
        originalStart = (void *)method_setImplementation(start, (IMP)startReading);
        Method read = class_getInstanceMethod([AVAssetReaderAudioMixOutput class], @selector(copyNextSampleBuffer));
        originalRead = (void *)method_getImplementation(read);
        if (!class_addMethod([AVAssetReaderAudioMixOutput class], @selector(copyNextSampleBuffer),
                            (IMP)nextMixedSample, method_getTypeEncoding(read))) {
            method_setImplementation(read, (IMP)nextMixedSample);
        }
        Method trackRead = class_getInstanceMethod([AVAssetReaderTrackOutput class], @selector(copyNextSampleBuffer));
        originalTrackRead = (void *)method_getImplementation(trackRead);
        if (!class_addMethod([AVAssetReaderTrackOutput class], @selector(copyNextSampleBuffer),
                            (IMP)nextTrackSample, method_getTypeEncoding(trackRead))) {
            method_setImplementation(trackRead, (IMP)nextTrackSample);
        }
    }
}
''')
library = temporary / "DecoderTail.dylib"
subprocess.run([str(swift.parent / "clang"), "-dynamiclib", "-fobjc-arc", "-fblocks", "-isysroot", sdk,
    "-framework", "Foundation", "-framework", "AVFoundation", "-framework", "CoreMedia",
    str(source), "-o", str(library)], check=True)
environment = dict(os.environ,
    DYLD_FRAMEWORK_PATH=os.pathsep.join(str(platform / "Developer/Library" / directory)
        for directory in ("Frameworks", "PrivateFrameworks")),
    DYLD_LIBRARY_PATH=str(platform / "Developer/usr/lib"),
    HOME=str(temporary), CFFIXED_USER_HOME=str(temporary), TMPDIR=str(temporary) + "/")
for candidate in sorted(binary_directory.glob("*.xctest")):
    bundle = candidate / "Contents/MacOS" / candidate.stem
    tests = subprocess.check_output([str(host), "--test-bundle-path", str(bundle), "--list-tests"],
        env=environment, text=True)
    if any(test.startswith("ZislaTests.ScreenRecordingAudioOnlyExportTests/") for test in tests.splitlines()):
        break
else:
    sys.exit("No audio-only export test bundle found")
environment["DYLD_INSERT_LIBRARIES"] = str(library)
log = temporary / "output.log"
with log.open("w") as output:
    process = subprocess.Popen(["zsh", str(root / "Scripts/swift-test.sh"), "--runner", "/usr/bin/env",
        *(f"{key}={value}" for key, value in environment.items() if key.startswith("DYLD_")),
        str(host), "--test-bundle-path", str(bundle), "--filter",
        r"^ZislaTests\.(?:ScreenRecordingAudioOnlyExportTests/(?:nativeAudioFormatsPreserveTheEditedMixedTimelineWithoutVideo|resamplingKeepsFractionalCutsAndTimelineDuration)"
        r"|ScreenRecordingAudioDetachmentTests/(?:audioSampleProbeStopsAfterAudibleContentAndPreservesTrailingSilence|realPreviewAndMP4PreserveBothGainsWithoutDoublePlayingDetachedSources|realPreviewAndMP4UseTheMovedTrimmedAudioClipAndItsOwnGain|realPreviewAndMP4KeepAdjacentAudioGainsConstantAndLeaveGapsSilent)"
        r"|ScreenRecordingExportTests/(?:realMP4PreservesReorderedCutsSpeedCropAndAudioMix|playbackItemPreservesTheCutSequenceSpeedAndMixedAudio))"],
        env={key: value for key, value in environment.items() if not key.startswith("DYLD_")},
        stdout=output, stderr=subprocess.STDOUT, start_new_session=True)
    try:
        result = process.wait(timeout=60)
    except subprocess.TimeoutExpired:
        result = 124
    finally:
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
text = log.read_text()
print(text, end="", flush=True)
if result:
    sys.exit(f"Audio decoder-tail regression failed ({result})")
if "Zisla regression: decoder EOF stall armed" not in text:
    sys.exit("The decoder EOF stall was not armed")
if "Zisla regression: main run loop callback armed" not in text:
    sys.exit("The main run loop callback was not armed")
print("PASS: native audio formats, resampling, MP4 exports, and sample probes preserve main run loop callbacks without waiting for decoder EOF")
PYTHON
