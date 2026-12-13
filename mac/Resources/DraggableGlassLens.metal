#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Composites a premultiplied SwiftUI layer sample over the host surface backdrop so dark text
/// and translucent track edges carry real luminance contrast during RGB chromatic dispersion.
static inline float3 sampleComposited(SwiftUI::Layer layer, float2 coord, float3 backdrop) {
    half4 sample = layer.sample(coord);
    return float3(sample.rgb) + backdrop * (1.0 - float(sample.a));
}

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
    float darkMode
) {
    float2 center = lensRect.xy;
    float2 size = max(lensRect.zw, float2(1.0));
    float2 halfSize = size * 0.5;
    float r = clamp(radius, 0.0, min(halfSize.x, halfSize.y));

    float2 from = position - center;
    float2 q = abs(from) - halfSize + r;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;

    half4 outside = layer.sample(position);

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

    float3 backdrop = darkMode > 0.5 ? float3(0.145) : float3(0.968);
    float3 shown;
    if (dot(spread, spread) < 0.04) {
        shown = sampleComposited(layer, base, backdrop);
    } else {
        // 7-tap continuous spectral dispersion: red bends less (+spread), blue bends more (-spread).
        float3 a = sampleComposited(layer, base + spread, backdrop);
        float3 b = sampleComposited(layer, base + spread * 0.6667, backdrop);
        float3 c = sampleComposited(layer, base + spread * 0.3333, backdrop);
        float3 d = sampleComposited(layer, base, backdrop);
        float3 e = sampleComposited(layer, base - spread * 0.3333, backdrop);
        float3 f = sampleComposited(layer, base - spread * 0.6667, backdrop);
        float3 g = sampleComposited(layer, base - spread, backdrop);
        shown = float3(
            (a.r + b.r * 0.6667 + c.r * 0.3333) * 0.5,
            (b.g * 0.3333 + c.g * 0.6667 + d.g + e.g * 0.6667 + f.g * 0.3333) / 3.0,
            (e.b * 0.3333 + f.b * 0.6667 + g.b) * 0.5
        );
    }

    // Optical glass clarity and chromatic saturation boost (Rec.709 luma).
    shown = clamp(shown * (darkMode > 0.5 ? 1.10 : 1.03), 0.0, 1.0);
    float grey = dot(shown, float3(0.2126, 0.7152, 0.0722));
    shown = clamp(mix(float3(grey), shown, 1.65), 0.0, 1.0);

    // Pure-white Fresnel key light (upper-left) and echo fill light (lower-right).
    float rimLine = clamp(1.0 + edge / 1.4, 0.0, 1.0);
    float rimGlow = clamp(1.0 + edge / max(2.2, 0.09 * min(size.x, size.y)), 0.0, 1.0);
    float keyLight = clamp(dot(outDir, float2(-0.7071, -0.7071)), 0.0, 1.0);
    float fillLight = clamp(dot(outDir, float2(0.7071, 0.7071)), 0.0, 1.0);
    float rimStrength = darkMode > 0.5 ? 0.52 : 0.70;
    float lit = rimStrength * (0.30 + 0.70 * max(keyLight, 0.60 * fillLight))
        * max(rimLine * rimLine, 0.42 * rimGlow * rimGlow);
    shown = mix(shown, float3(1.0), lit);

    // Subtle hairline contour keeps clear glass edges legible on bright backgrounds.
    float contour = clamp(1.0 - abs(edge + 0.45) / 0.65, 0.0, 1.0) * (darkMode > 0.5 ? 0.18 : 0.11);
    shown = mix(shown, darkMode > 0.5 ? float3(1.0) : float3(0.0), contour);

    float cover = clamp(0.5 - edge, 0.0, 1.0);
    half4 insideColor = half4(half3(shown), 1.0h);
    return mix(outsideWithShadow, insideColor, half(cover));
}
