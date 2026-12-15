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
