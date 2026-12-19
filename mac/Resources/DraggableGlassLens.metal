#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Real optical Liquid Glass lens with 7-tap continuous RGB chromatic dispersion and Fresnel rim
/// lighting (modeled after Glisse's optical dispersion lens). Pure neutral regions stay clear
/// white without painted color borders; text strokes and track borders passing through the curved
/// bevel split naturally into cyan/yellow/magenta prismatic refraction fringes.
[[ stitchable ]] half4 draggableGlassLens(
    float2 position,
    SwiftUI::Layer layer,
    float4 lensRect,
    float radius,
    float depth,
    float bend,
    float split,
    float zoom,
    float darkMode,
    float preservesTransparency
) {
    float2 center = lensRect.xy;
    float2 size = max(lensRect.zw, float2(1.0));
    float2 halfSize = size * 0.5;
    float r = clamp(radius, 0.0, min(halfSize.x, halfSize.y));

    float2 from = position - center;
    float2 q = abs(from) - halfSize + r;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;

    half4 outside = layer.sample(position);

    if (preservesTransparency > 0.5 && edge >= 0.5) {
        return outside;
    }

    // Soft floating drop shadow around the lifted capsule.
    float2 shadowFrom = position - (center + float2(0.0, 3.0));
    float2 sq = abs(shadowFrom) - halfSize + r;
    float shadowEdge = length(max(sq, 0.0)) + min(max(sq.x, sq.y), 0.0) - r;
    float shadowAlpha = shadowEdge > 0.0
        ? exp(-shadowEdge * 0.28) * (darkMode > 0.5 ? 0.26 : 0.10)
        : 0.0;
    half4 outsideWithShadow = outside + half4(0.0h, 0.0h, 0.0h, half(shadowAlpha)) * (1.0h - outside.a);

    if (edge >= 1.0) {
        return outsideWithShadow;
    }

    // Smooth outward bevel direction turned around each corner.
    float turn = clamp(max(r, depth), 0.0, min(halfSize.x, halfSize.y));
    float2 roundVec = abs(from) - halfSize + turn;
    float2 signs = float2(from.x >= 0.0 ? 1.0 : -1.0, from.y >= 0.0 ? 1.0 : -1.0);
    float2 outDir;
    if (roundVec.x > 0.0 && roundVec.y > 0.0) {
        outDir = signs * normalize(roundVec);
    } else if (roundVec.x > roundVec.y) {
        outDir = float2(signs.x, 0.0);
    } else {
        outDir = float2(0.0, signs.y);
    }

    // Convex bevel displacement profile: zero in the optical center, steep right at the rim.
    float x = clamp(-edge / max(depth, 0.001), 0.0, 1.0);
    float pull = bend * (1.0 - sqrt((2.0 - x) * x));
    float2 base = center + from / max(zoom, 0.001) - outDir * pull;
    float2 spread = outDir * pull * split;
    float3 color, channelAlpha;
    if (dot(spread, spread) < 0.04) {
        float4 sample = float4(layer.sample(base));
        color = sample.rgb;
        channelAlpha = sample.aaa;
    } else {
        // Filter alpha with each color channel: black glyphs carry their shape in alpha alone.
        float4 a = float4(layer.sample(base + spread));
        float4 b = float4(layer.sample(base + spread * 0.6667));
        float4 c = float4(layer.sample(base + spread * 0.3333));
        float4 d = float4(layer.sample(base));
        float4 e = float4(layer.sample(base - spread * 0.3333));
        float4 f = float4(layer.sample(base - spread * 0.6667));
        float4 g = float4(layer.sample(base - spread));
        float2 red = (a.ra + b.ra * 0.6667 + c.ra * 0.3333) * 0.5;
        float2 green = (b.ga * 0.3333 + c.ga * 0.6667 + d.ga + e.ga * 0.6667 + f.ga * 0.3333) / 3.0;
        float2 blue = (e.ba * 0.3333 + f.ba * 0.6667 + g.ba) * 0.5;
        color = float3(red.x, green.x, blue.x);
        channelAlpha = float3(red.y, green.y, blue.y);
    }

    // A single output alpha must cover all three channels while leaving empty glass transparent.
    float alpha = preservesTransparency > 0.5 ? max(channelAlpha.r, max(channelAlpha.g, channelAlpha.b)) : 1.0;
    float3 backdrop = darkMode > 0.5 ? float3(0.145) : float3(0.968);
    float3 shown = color + backdrop * (alpha - channelAlpha);

    // Optical glass clarity and chromatic saturation boost (Rec.709 luma).
    shown = clamp(shown * (darkMode > 0.5 ? 1.10 : 1.03), 0.0, alpha);
    float grey = dot(shown, float3(0.2126, 0.7152, 0.0722));
    shown = clamp(mix(float3(grey), shown, 1.65), 0.0, alpha);

    // Pure-white Fresnel key light (upper-left) and echo fill light (lower-right).
    float rimLine = clamp(1.0 + edge / 1.4, 0.0, 1.0);
    float rimGlow = clamp(1.0 + edge / max(2.2, 0.09 * min(size.x, size.y)), 0.0, 1.0);
    float keyLight = clamp(dot(outDir, float2(-0.7071, -0.7071)), 0.0, 1.0);
    float fillLight = clamp(dot(outDir, float2(0.7071, 0.7071)), 0.0, 1.0);
    float rimStrength = darkMode > 0.5 ? 0.52 : 0.70;
    float lit = rimStrength * (0.30 + 0.70 * max(keyLight, 0.60 * fillLight))
        * max(rimLine * rimLine, 0.42 * rimGlow * rimGlow);

    float cover = clamp(0.5 - edge, 0.0, 1.0);
    float4 glass = mix(float4(shown, alpha), float4(1.0), lit);
    if (preservesTransparency > 0.5) {
        return mix(outside, half4(glass), half(cover));
    }

    // Subtle hairline contour keeps clear glass edges legible on bright backgrounds.
    float contour = clamp(1.0 - abs(edge + 0.45) / 0.65, 0.0, 1.0) * (darkMode > 0.5 ? 0.18 : 0.11);
    shown = mix(glass.rgb, darkMode > 0.5 ? float3(1.0) : float3(0.0), contour);

    half4 insideColor = half4(half3(shown), 1.0h);
    return mix(outsideWithShadow, insideColor, half(cover));
}

// Liquid Metal perimeter shader adapted from MetalFxKit (MIT, Copyright (c) 2026 Jakub Antalik,
// https://libraries.dev/metal) and Paper Shaders `liquidMetal` (Apache-2.0, paper-design/shaders).
// Early-exits when layer alpha is near zero so stroked rims only shade border pixels on GPU.
#define MFX_PI 3.14159265358979323846
#define MFX_TEXEL (1.0 / 192.0)

static inline float mfx_mod(float x, float y) { return x - y * floor(x / y); }
static inline float2 mfx_mod(float2 x, float y) { return x - y * floor(x / y); }
static inline float3 mfx_mod(float3 x, float y) { return x - y * floor(x / y); }

static inline float2 mfx_rotate(float2 uv, float th) {
    return float2x2(float2(cos(th), sin(th)), float2(-sin(th), cos(th))) * uv;
}

static inline float3 mfx_permute(float3 x) { return mfx_mod(((x * 34.0) + 1.0) * x, 289.0); }

static float mfx_snoise(float2 v) {
    const float4 C = float4(0.211324865405187, 0.366025403784439, -0.577350269189626, 0.024390243902439);
    float2 i = floor(v + dot(v, C.yy));
    float2 x0 = v - i + dot(i, C.xx);
    float2 i1 = (x0.x > x0.y) ? float2(1.0, 0.0) : float2(0.0, 1.0);
    float4 x12 = x0.xyxy + C.xxzz;
    x12.xy -= i1;
    i = mfx_mod(i, 289.0);
    float3 p = mfx_permute(mfx_permute(i.y + float3(0.0, i1.y, 1.0)) + i.x + float3(0.0, i1.x, 1.0));
    float3 m = max(0.5 - float3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)), 0.0);
    m = m * m;
    m = m * m;
    float3 x = 2.0 * fract(p * C.www) - 1.0;
    float3 h = abs(x) - 0.5;
    float3 ox = floor(x + 0.5);
    float3 a0 = x - ox;
    m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);
    float3 g;
    g.x = a0.x * x0.x + h.x * x0.y;
    g.yz = a0.yz * x12.xz + h.yz * x12.yw;
    return 130.0 * dot(m, g);
}

static inline float mfx_ss(float e0, float e1, float x) {
    return smoothstep(e0, max(e1, e0 + 1e-6), x);
}

static float mfx_colorChanges(float c1, float c2, float stripe_p, float3 w, float blur, float bump, float tint, float tintA) {
    blur = max(blur, 1e-5);
    float ch = mix(c2, c1, mfx_ss(0.0, 2.0 * blur, stripe_p));
    float border = w[0];
    ch = mix(ch, c2, mfx_ss(border, border + 2.0 * blur, stripe_p));
    border = w[0] + 0.4 * (1.0 - bump) * w[1];
    ch = mix(ch, c1, mfx_ss(border, border + 2.0 * blur, stripe_p));
    border = w[0] + 0.5 * (1.0 - bump) * w[1];
    ch = mix(ch, c2, mfx_ss(border, border + 2.0 * blur, stripe_p));
    border = w[0] + w[1];
    ch = mix(ch, c1, mfx_ss(border, border + 2.0 * blur, stripe_p));
    float gradient_t = (stripe_p - w[0] - w[1]) / w[2];
    float gradient = mix(c1, c2, mfx_ss(0.0, 1.0, gradient_t));
    ch = mix(ch, gradient, mfx_ss(border, border + 0.5 * blur, stripe_p));
    ch = mix(ch, 1.0 - min(1.0, (1.0 - ch) / max(tint, 0.0001)), tintA);
    return ch;
}

struct MfxField {
    float direction;
    float bump;
    float edge;
    float diagBL;
    float diagTL;
};

static MfxField mfx_field(float2 uv, float t, float noise, float cw, float contour, float distortion, float angle) {
    MfxField f;
    float2 uvc = clamp(uv, 0.0, 1.0);
    float2 mask = min(uvc, 1.0 - uvc);
    float maskX = pow(mfx_ss(0.0, 0.5, mask.x), 0.25);
    float maskY = pow(mfx_ss(0.0, 0.5, mask.y), 0.25);
    float edge = clamp(1.0 - maskX * maskY, 0.0, 1.0);
    const float fwE = 0.002;
    edge = mix(mfx_ss(0.9 - 2.0 * fwE, 0.9, edge), edge, mfx_ss(0.0, 0.4, contour));
    edge = 1.2 * edge;

    float2 rotatedUV = uv - 0.5;
    float a = (-angle + 70.0) * MFX_PI / 180.0;
    float cosA = cos(a), sinA = sin(a);
    rotatedUV = float2(rotatedUV.x * cosA - rotatedUV.y * sinA, rotatedUV.x * sinA + rotatedUV.y * cosA) + 0.5;
    float diagBLtoTR = rotatedUV.x - rotatedUV.y;
    float diagTLtoBR = rotatedUV.x + rotatedUV.y;

    float2 grad_uv = uv - 0.5;
    float dist = length(grad_uv + float2(0.0, 0.2 * diagBLtoTR));
    grad_uv = mfx_rotate(grad_uv, (0.25 - 0.2 * diagBLtoTR) * MFX_PI);
    float direction = grad_uv.x;

    float uy = max(uvc.y, 0.0);
    float bump = pow(1.8 * dist, 1.2);
    bump = 1.0 - bump;
    bump *= pow(uy, 0.3);

    edge += (1.0 - edge) * distortion * noise;
    direction += diagBLtoTR;
    float sE = mfx_ss(0.0, 1.0, edge);
    direction -= 2.0 * noise * diagBLtoTR * (sE * (1.0 - sE));
    float c51 = mfx_ss(0.5, 1.0, contour);
    direction *= mix(1.0, 1.0 - edge, c51);
    direction -= 1.7 * edge * c51;
    direction += 0.2 * pow(contour, 4.0) * (1.0 - sE);

    bump *= clamp(pow(uy, 0.1), 0.3, 1.0);
    direction *= (0.1 + (1.1 - edge) * bump);
    direction *= (0.4 + 0.6 * (1.0 - mfx_ss(0.5, 1.0, edge)));
    direction += 0.18 * (mfx_ss(0.1, 0.2, uv.y) * (1.0 - mfx_ss(0.2, 0.4, uv.y)));
    direction += 0.03 * (mfx_ss(0.1, 0.2, 1.0 - uv.y) * (1.0 - mfx_ss(0.2, 0.4, 1.0 - uv.y)));
    direction *= (0.5 + 0.5 * uv.y * uv.y);
    direction *= cw;
    direction -= t;

    f.direction = direction;
    f.bump = bump;
    f.edge = edge;
    f.diagBL = diagBLtoTR;
    f.diagTL = diagTLtoBR;
    return f;
}

[[ stitchable ]] half4 mfxLiquidMetal(
    float2 position,
    half4 color,
    float2 uvOrigin,
    float2 uvScale,
    float time,
    float4 colorTint,
    float repetition,
    float softness,
    float shiftRed,
    float shiftBlue,
    float distortion,
    float contour,
    float angle,
    float opacityMul
) {
    float la = float(color.a);
    if (la <= 0.0005) return half4(0.0);

    float2 uv = uvOrigin + position * uvScale;
    float t = 0.3 * (time + 2.8);
    float cw = repetition * 2.0;

    float noise = mfx_snoise(uv - t);
    MfxField f = mfx_field(uv, t, noise, cw, contour, distortion, angle);
    MfxField fx = mfx_field(uv + float2(MFX_TEXEL, 0.0), t, noise, cw, contour, distortion, angle);
    MfxField fy = mfx_field(uv + float2(0.0, MFX_TEXEL), t, noise, cw, contour, distortion, angle);
    float fw = abs(fx.direction - f.direction) + abs(fy.direction - f.direction);

    float edge = f.edge, bump = f.bump, direction = f.direction;
    float diagBLtoTR = f.diagBL;

    const float fwE = 0.002;
    float2 uvc = clamp(uv, 0.0, 1.0);
    float2 mask = min(uvc, 1.0 - uvc);
    float rawEdge = clamp(1.0 - pow(mfx_ss(0.0, 0.5, mask.x), 0.25) * pow(mfx_ss(0.0, 0.5, mask.y), 0.25), 0.0, 1.0);
    float opacity = 1.0 - mfx_ss(0.9 - 2.0 * fwE, 0.9, rawEdge);

    float3 color1 = float3(0.98, 0.98, 1.0);
    float3 color2 = float3(0.1, 0.1, 0.1 + 0.1 * mfx_ss(0.7, 1.3, f.diagTL));

    float thin1 = 0.12 / cw * (1.0 - 0.4 * bump);
    float thin2 = 0.07 / cw * (1.0 + 0.4 * bump);
    float wide = 1.0 - thin1 - thin2;
    float3 w = float3(cw * thin1, cw * thin2, wide);

    float colorDispersion = clamp(1.0 - bump, 0.0, 1.0);
    float dR = colorDispersion;
    dR += 0.03 * bump * noise;
    dR += 5.0 * (mfx_ss(-0.1, 0.2, uv.y) * (1.0 - mfx_ss(0.1, 0.5, uv.y))) * (mfx_ss(0.4, 0.6, bump) * (1.0 - mfx_ss(0.4, 1.0, bump)));
    dR -= diagBLtoTR;
    float dB = colorDispersion * 1.3;
    dB += (mfx_ss(0.0, 0.4, uv.y) * (1.0 - mfx_ss(0.1, 0.8, uv.y))) * (mfx_ss(0.4, 0.6, bump) * (1.0 - mfx_ss(0.4, 0.8, bump)));
    dB -= 0.2 * edge;
    dR *= (shiftRed / 20.0);
    dB *= (shiftBlue / 20.0);

    float blur = softness / 15.0;
    w[1] -= 0.02 * mfx_ss(0.0, 1.0, edge + bump);

    float r = mfx_colorChanges(color1.r, color2.r, fract(direction + dR), w, blur + fw, bump, colorTint.r, colorTint.a);
    float g = mfx_colorChanges(color1.g, color2.g, fract(direction), w, blur + fw, bump, colorTint.g, colorTint.a);
    float b = mfx_colorChanges(color1.b, color2.b, fract(direction - dB), w, blur + fw, bump, colorTint.b, colorTint.a);

    float3 rgb = float3(r, g, b) * opacity;
    rgb += 1.0 / 256.0 * (fract(sin(dot(0.014 * position, float2(12.9898, 78.233))) * 43758.5453123) - 0.5);
    float k = opacityMul * la;
    return half4(half3(rgb * k), half(opacity * k));
}
