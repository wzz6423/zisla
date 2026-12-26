#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static inline float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static inline float2 hash22(float2 p) {
    float3 p3 = fract(float3(p.xyx) * float3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

static inline float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static inline float2 rot2(float2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Fine circular pinpoint stipple for authentic chalk-on-tooth paper grain (zero square artifacts).
static inline float organicStipple(float2 p, float densityThreshold) {
    float2 cell = floor(p);
    float2 local = fract(p);
    float2 rnd = hash22(cell);
    float active = step(densityThreshold, hash21(cell + float2(19.3, 7.1)));
    float2 center = 0.20 + rnd * 0.60;
    float d = length(local - center);
    float radius = 0.16 + hash21(cell + float2(3.7, 29.4)) * 0.16;
    return active * smoothstep(radius, radius * 0.16, d);
}

// Diagonal elongated chalk-bristle dust fleck for airy cursor dispersion (no circular bubbles).
static inline float chalkFleck(float2 p, float angle, float densityThreshold) {
    float2 rp = rot2(p, angle) * float2(0.58, 1.05);
    float2 cell = floor(rp);
    float2 local = fract(rp);
    float2 rnd = hash22(cell);
    float active = step(densityThreshold, hash21(cell + float2(13.7, 29.1)));
    float2 center = 0.22 + rnd * 0.56;
    float d = length(local - center);
    float radius = 0.18 + hash21(cell + float2(5.1, 17.9)) * 0.16;
    return active * smoothstep(radius, radius * 0.15, d);
}

// Fixed-angle anisotropic dry-pastel hatching fBm (no spatially curved angle distortion or rings).
static inline float pastelHatch(float2 p, float fixedAngle, float stretch, float time, float flowSpeed) {
    float2 r = rot2(p, fixedAngle);
    float2 q = float2(r.x / stretch, r.y);
    float flow = time * flowSpeed;
    float n = 0.0;
    float amp = 0.54;
    float2 shift = float2(23.1, 41.7);
    for (int i = 0; i < 4; ++i) {
        float sway = sin(q.x * 0.65 - flow * 0.90 + float(i) * 1.7) * 0.18;
        n += amp * valueNoise(q + float2(-flow * (0.38 + 0.16 * float(i)), sway));
        q = q * float2(1.88, 2.08) + shift;
        amp *= 0.50;
    }
    return n;
}

// Fine oil-pastel bristle ridge along a fixed diagonal direction.
static inline float bristleStrands(float2 p, float fixedAngle, float stretch, float time, float flowSpeed) {
    float2 r = rot2(p, fixedAngle);
    float2 q = float2(r.x / stretch, r.y);
    float sway = sin(q.x * 0.75 - time * 1.45) * 0.22;
    float n1 = valueNoise(q + float2(-time * flowSpeed, sway));
    float n2 = valueNoise(q * float2(1.95, 2.25) + float2(13.1 - time * flowSpeed * 1.35, 7.7 - sway * 0.5));
    float r1 = 1.0 - abs(n1 * 2.0 - 1.0);
    float r2 = 1.0 - abs(n2 * 2.0 - 1.0);
    return r1 * 0.58 + r2 * 0.42;
}

// Lush horizontal meadow lower contour with the signature central diagonal grass tuft.
static inline float lowerContour(float u, float2 pt, float h, float time, float variant) {
    float centerTuft = exp(-pow((u - 0.47) / 0.072, 2.0)) * 0.115;
    float tuftShoulder = exp(-pow((u - 0.54) / 0.13, 2.0)) * 0.025;
    float leftFullness = exp(-pow((u - 0.16) / 0.20, 2.0)) * 0.028;
    float rightFullness = exp(-pow((u - 0.84) / 0.18, 2.0)) * 0.026;
    float edgeTaper = pow(abs(u - 0.50) * 2.0, 3.2) * 0.030;
    float macroWave = sin(u * 15.0 + variant * 1.9) * 0.012 + cos(u * 27.0 - variant) * 0.008;

    float2 tipCoord = rot2(pt / max(h, 1.0) * 22.0, 0.78);
    float wind = sin(u * 8.0 - time * 2.25) * 0.35;
    float mediumBlades = valueNoise(float2(tipCoord.x * 0.24 - time * 0.45, tipCoord.y * 1.55 + wind));
    float fineTips = valueNoise(float2(tipCoord.x * 0.48 - time * 0.70, tipCoord.y * 3.40 + wind * 1.25));
    float jagged = (mediumBlades - 0.5) * 0.066 + (fineTips - 0.5) * 0.040;

    return clamp(0.790 + centerTuft + tuftShoulder + leftFullness + rightFullness - edgeTaper + macroWave + jagged, 0.60, 0.955);
}

static inline float sampleGlyph(SwiftUI::Layer layer, float2 pos) {
    return float(layer.sample(pos).r);
}

[[ stitchable ]] half4 fullBleedBrushstroke(
    float2 position,
    SwiftUI::Layer layer,
    float2 size,
    float time,
    float reveal,
    float darkMode,
    float variant,
    float highContrast,
    device const float *wakeData,
    int wakeFloatCount
) {
    float w = max(size.x, 1.0);
    float h = max(size.y, 1.0);
    float2 uv = position / float2(w, h);
    float safeReveal = clamp(reveal, 0.0, 1.0);
    float yReveal = mix(0.22, 1.0, safeReveal);

    // 1. Accumulate localized interactive cursor brush wake (up to 16 impulses: x, y, vx, vy, energy).
    float2 grassDisp = float2(0.0);
    float2 wakeVel = float2(0.0);
    float wakeEnergy = 0.0;
    float brushRadius = clamp(h * 0.28, 24.0, 38.0);
    int impulseCount = min(wakeFloatCount / 5, 16);
    for (int i = 0; i < impulseCount; ++i) {
        int base = i * 5;
        float energy = wakeData[base + 4];
        if (energy <= 0.002) continue;
        float2 center = float2(wakeData[base], wakeData[base + 1]);
        float2 vel = float2(wakeData[base + 2], wakeData[base + 3]);
        float2 d = position - center;
        float dist = length(d);
        if (dist < brushRadius) {
            float t = 1.0 - dist / brushRadius;
            float falloff = t * t * energy;
            float2 outDir = dist > 0.5 ? (d / dist) : float2(0.70, -0.71);
            grassDisp += (vel * 9.5 + outDir * 4.2) * falloff;
            wakeVel += vel * falloff;
            wakeEnergy = max(wakeEnergy, falloff);
        }
    }
    float dispLen = length(grassDisp);
    if (dispLen > 16.0) {
        grassDisp = grassDisp * (16.0 / dispLen);
    }

    // 2. Isotropic point-space coordinates + continuous rolling Monet breeze.
    float scale = 152.0 / h;
    float windPhase = uv.x * 6.5 - uv.y * 2.2 - time * 2.30;
    float windGust = sin(windPhase) * 0.65 + cos(uv.x * 3.4 - time * 1.20) * 0.35;
    float2 windOffset = float2(0.74, -0.67) * (windGust * 2.4 * (0.30 + 0.70 * uv.y));
    float2 warpedPos = position - grassDisp * 0.85 + windOffset;
    float2 wp = warpedPos * scale;

    // 3. Organic feathery lower grass silhouette (full-bleed top and sides).
    float contour = lowerContour(uv.x, warpedPos, h, time, variant) * yReveal;
    float fringeEdge = contour - uv.y;
    float tipStrands = bristleStrands(wp * 0.32, 0.78, 5.2, time, 0.48);
    float tipCross = bristleStrands(wp * 0.44 + float2(7.1, -4.3), 0.64, 4.6, time, 0.56);
    float feather = (tipStrands * 0.65 + tipCross * 0.35 - 0.50) * 0.085;
    float meadowAlpha = smoothstep(-0.008, 0.058, fringeEdge + feather);
    meadowAlpha = mix(meadowAlpha, 1.0, smoothstep(0.14, 0.0, uv.y));

    if (meadowAlpha <= 0.004) {
        return half4(0.0h);
    }

    // 4. Multi-angle fixed-direction oil-pastel dry-brush hatching (bottom-left -> top-right '/').
    float hatchA = pastelHatch(wp * 0.095, 0.68, 4.8, time, 0.32);
    float hatchB = pastelHatch(wp * 0.185 + float2(5.7, -3.9), 0.80, 5.6, time, 0.48);
    float hatchC = pastelHatch(wp * 0.310 + float2(-8.2, 6.1), 0.90, 4.4, time, 0.62);
    float strandsA = bristleStrands(wp * 0.36, 0.76, 5.8, time, 0.62);
    float strandsB = bristleStrands(wp * 0.56 + float2(11.4, -7.2), 0.66, 4.8, time, 0.78);
    float pastelStroke = hatchA * 0.34 + hatchB * 0.36 + hatchC * 0.30;
    float bristleDetail = strandsA * 0.58 + strandsB * 0.42;

    // 5. Oil-pastel pigment palette tuned for both vivid new releases and calm installed releases.
    float3 deepForest;
    float3 richEmerald;
    float3 meadowGreen;
    float3 sunlitLime;
    float3 pastelYellow;
    float3 creamWhite;
    float3 creamEdge;

    if (variant < 0.5) {
        if (darkMode > 0.5) {
            deepForest   = float3(0.050, 0.295, 0.148);
            richEmerald  = float3(0.125, 0.470, 0.215);
            meadowGreen  = float3(0.275, 0.615, 0.212);
            sunlitLime   = float3(0.575, 0.790, 0.262);
            pastelYellow = float3(0.938, 0.908, 0.468);
            creamWhite   = float3(0.964, 0.986, 0.924);
            creamEdge    = float3(0.842, 0.930, 0.772);
        } else {
            deepForest   = float3(0.068, 0.372, 0.184);
            richEmerald  = float3(0.162, 0.532, 0.246);
            meadowGreen  = float3(0.335, 0.672, 0.232);
            sunlitLime   = float3(0.648, 0.842, 0.285);
            pastelYellow = float3(0.995, 0.946, 0.558);
            creamWhite   = float3(0.974, 0.992, 0.938);
            creamEdge    = float3(0.865, 0.946, 0.798);
        }
    } else {
        if (darkMode > 0.5) {
            deepForest   = float3(0.058, 0.265, 0.185);
            richEmerald  = float3(0.138, 0.420, 0.272);
            meadowGreen  = float3(0.270, 0.555, 0.322);
            sunlitLime   = float3(0.510, 0.720, 0.388);
            pastelYellow = float3(0.840, 0.888, 0.532);
            creamWhite   = float3(0.956, 0.980, 0.936);
            creamEdge    = float3(0.826, 0.916, 0.832);
        } else {
            deepForest   = float3(0.096, 0.358, 0.248);
            richEmerald  = float3(0.196, 0.518, 0.330);
            meadowGreen  = float3(0.345, 0.645, 0.352);
            sunlitLime   = float3(0.600, 0.792, 0.412);
            pastelYellow = float3(0.928, 0.936, 0.578);
            creamWhite   = float3(0.972, 0.990, 0.948);
            creamEdge    = float3(0.865, 0.945, 0.848);
        }
    }

    // Lush deep emerald valley across top-center behind the centered version lettering.
    float coreDark = exp(-pow((uv.x - 0.50) / 0.32, 2.0)) * smoothstep(0.70, 0.04, uv.y);

    // Organic sunlit yellow blooms on lower-left and lower-right, interleaved with vibrant lime/emerald grass strokes.
    float yellowCloud = pastelHatch(wp * 0.055 + float2(9.3, -4.1), 0.74, 3.6, time, 0.18);
    float leftDist = length(float2((uv.x - 0.05) * 1.05, (uv.y - 0.74) * 1.15));
    float leftYellowField = exp(-pow(leftDist / 0.26, 2.0)) * (0.65 + 0.70 * yellowCloud);
    float rightDist = length(float2((uv.x - 0.96) * 1.10, (uv.y - 0.74) * 1.25));
    float rightYellowField = exp(-pow(rightDist / 0.21, 2.0)) * (0.65 + 0.70 * yellowCloud);

    // Warm sunlit upper-left touch + bright right-flank sunlit lime sweep.
    float topLeftSun = exp(-pow(length(float2(uv.x * 1.5, uv.y * 1.6)) / 0.30, 2.0)) * 0.52;
    float rightFlankSun = smoothstep(0.64, 0.98, uv.x) * (0.45 + 0.55 * smoothstep(0.05, 0.85, uv.y)) * 0.46;
    float flankSun = smoothstep(0.16, 0.50, abs(uv.x - 0.49)) * (0.45 + 0.55 * uv.y);
    float lowerSun = smoothstep(0.42, 0.86, uv.y) * (0.44 + 0.56 * abs(uv.x - 0.50));

    float warmth = clamp(
        flankSun * 0.44
        + lowerSun * 0.48
        + topLeftSun
        + rightFlankSun
        + (pastelStroke - 0.46) * 0.86
        + (bristleDetail - 0.50) * 0.34
        - coreDark * 0.54,
        0.0,
        1.0
    );

    float3 meadowColor;
    if (warmth < 0.33) {
        meadowColor = mix(deepForest, richEmerald, smoothstep(0.0, 0.33, warmth));
    } else if (warmth < 0.66) {
        meadowColor = mix(richEmerald, meadowGreen, smoothstep(0.33, 0.66, warmth));
    } else {
        meadowColor = mix(meadowGreen, sunlitLime, smoothstep(0.66, 1.0, warmth));
    }

    // Interleave yellow oil-pastel strokes with vibrant lime-green grass fibers so corners feel hand-brushed.
    float yellowStroke = clamp(
        (leftYellowField * 1.25 + rightYellowField * 1.02) * (0.48 + 0.88 * hatchB)
        + (leftYellowField + rightYellowField) * (bristleDetail - 0.48) * 0.52,
        0.0,
        1.0
    );
    float greenWeave = smoothstep(0.62, 0.88, strandsA) * 0.32;
    meadowColor = mix(meadowColor, pastelYellow, smoothstep(0.20, 0.78, yellowStroke * (1.0 - greenWeave)));

    // Impasto pastel depth — keep lower fringe tips bright & luminous in both Light and Dark modes.
    float nearBottom = smoothstep(0.15, 0.0, fringeEdge);
    float darkGroove = smoothstep(0.58, 0.16, bristleDetail) * (0.18 + 0.14 * coreDark) * (1.0 - nearBottom * 0.86);
    meadowColor = mix(meadowColor, deepForest * 0.84, darkGroove);
    float brightBristle = smoothstep(0.62, 0.94, bristleDetail * 0.64 + hatchC * 0.36) * (0.20 + 0.28 * (1.0 - coreDark));
    meadowColor = mix(meadowColor, mix(sunlitLime, pastelYellow, yellowStroke), brightBristle);

    if (wakeEnergy > 0.01) {
        float wakeStreak = smoothstep(0.42, 0.88, bristleDetail);
        meadowColor = mix(meadowColor, mix(meadowGreen, sunlitLime, 0.60), wakeEnergy * wakeStreak * 0.24);
    }

    // Crisp chalky oil-pastel paper-tooth dust across the dark emerald upper-middle canopy.
    float speckA = organicStipple(wp * 0.88 + float2(windGust * 0.14, 0.0), 0.835);
    float speckB = organicStipple(wp * 1.50 + float2(11.3, 4.7), 0.875);
    float speckC = organicStipple(wp * 2.28 + float2(29.1, 13.7), 0.905);
    float toothGrain = (valueNoise(wp * 1.45) - 0.5) * 0.055;
    float speckMask = clamp(speckA * 0.58 + speckB * 0.46 + speckC * 0.34, 0.0, 1.0);
    float speckStrength = (0.40 + 0.58 * coreDark) * (darkMode > 0.5 ? 0.68 : 1.0) * (1.0 - nearBottom * 0.62);
    meadowColor += toothGrain;
    meadowColor = mix(meadowColor, float3(0.95, 0.99, 0.93), clamp(speckMask * speckStrength, 0.0, 0.86));

    if (highContrast > 0.5) {
        float scrim = exp(-pow((uv.y - 0.41) / 0.28, 2.0)) * 0.30;
        meadowColor *= (1.0 - scrim);
    }

    // 6. Centered chunky chalk-white oil-pastel version lettering (100% solid & readable, fluffy painted edges).
    float2 smoothFuzz = float2(
        valueNoise(wp * 0.68 + float2(3.1, 1.7)) - 0.5,
        valueNoise(wp * 0.68 + float2(19.4, 8.2)) - 0.5
    ) * 2.2;
    float2 bristleJitter = rot2(float2((strandsA - 0.5) * 2.9, (hatchC - 0.5) * 1.7), -0.76);
    float2 idleTextBreeze = float2(sin(time * 2.1 + uv.x * 5.0), cos(time * 1.8 + uv.y * 4.0)) * 0.40;

    // Interactive painterly chalk-dust scatter under cursor (soft diagonal wispy strokes & fine diagonal chalk flecks).
    float2 scatterOffset = float2(0.0);
    float chalkBreakup = 0.0;
    float fleckAlpha = 0.0;
    if (wakeEnergy > 0.005) {
        float2 grainJitter = float2(
            valueNoise(wp * 0.95 + float2(4.3, 11.7)) - 0.5,
            valueNoise(wp * 0.95 + float2(17.9, 2.3)) - 0.5
        ) * (wakeEnergy * 6.5);
        scatterOffset = -wakeVel * (wakeEnergy * 5.5) + grainJitter;

        float diagCut = bristleStrands(wp * 0.42 - wakeVel * 1.6, 0.76, 4.6, time, 0.55);
        float dustBreak = valueNoise(wp * 1.25 - wakeVel * 2.2);
        float breakupField = diagCut * 0.55 + dustBreak * 0.45;
        chalkBreakup = smoothstep(0.12, 0.84, wakeEnergy) * smoothstep(0.30, 0.70, breakupField) * 0.84;

        float2 pullA = position - wakeVel * 6.0 - float2(2.6, -2.4) * wakeEnergy + grainJitter * 0.55;
        float2 pullB = position + float2(2.8, -2.6) * wakeEnergy - grainJitter * 0.45;
        float pulled = max(sampleGlyph(layer, pullA), sampleGlyph(layer, pullB) * 0.75);
        float fineChalkDust = max(
            chalkFleck(wp * 1.05 - wakeVel * 1.4, 0.76, 0.54),
            chalkFleck(wp * 1.75 - wakeVel * 2.0 + float2(9.1, 17.3), 0.68, 0.58) * 0.90
        );
        fleckAlpha = pulled * fineChalkDust * smoothstep(0.06, 0.50, wakeEnergy) * 0.86;
    }

    float2 textSamplePos = position + (bristleJitter * 0.60 + smoothFuzz * 0.50 + idleTextBreeze) / scale + scatterOffset;

    float2 diagStep = float2(0.75, -0.66) * (1.15 / scale);
    float aCenter = sampleGlyph(layer, textSamplePos);
    float aPlus   = sampleGlyph(layer, textSamplePos + diagStep);
    float aMinus  = sampleGlyph(layer, textSamplePos - diagStep);
    float aPerp   = sampleGlyph(layer, textSamplePos + float2(0.66, 0.75) * (0.88 / scale));
    float rawTextAlpha = aCenter * 0.48 + (aPlus + aMinus) * 0.19 + aPerp * 0.14;

    // Soft dark emerald contact shadow under the white oil-pastel paint for effortless contrast.
    float shadowAlpha = sampleGlyph(layer, textSamplePos - float2(0.9, 1.3)) * (1.0 - chalkBreakup * 0.75);
    meadowColor *= (1.0 - shadowAlpha * 0.16);

    float chalkTexture = valueNoise(wp * 0.64) * 0.54 + bristleDetail * 0.46;
    float painterlyMask = smoothstep(0.18, 0.60, rawTextAlpha + (chalkTexture - 0.48) * 0.28);
    float coreSolid = smoothstep(0.66, 0.88, aCenter);
    float textMask = max(painterlyMask, coreSolid) * (1.0 - chalkBreakup);
    textMask = clamp(max(textMask, fleckAlpha), 0.0, 1.0);

    float edgeBand = clamp(textMask * (1.0 - coreSolid * 0.82), 0.0, 1.0);
    float3 letterPigment = mix(creamWhite, creamEdge, edgeBand * 0.70 + (1.0 - chalkTexture) * 0.20);
    float letterTooth = organicStipple(wp * 1.15 + float2(41.2, 17.8), 0.935) * (1.0 - coreSolid * 0.50);
    letterPigment = mix(letterPigment, deepForest, letterTooth * 0.34);

    float3 finalRGB = mix(meadowColor, letterPigment, textMask);
    return half4(half3(finalRGB * meadowAlpha), half(meadowAlpha));
}
