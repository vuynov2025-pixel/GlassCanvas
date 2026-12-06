#include <metal_stdlib>
using namespace metal;

// Liquid-glass refraction + optional softening.
// Pixels are displaced like a thick convex pane; the rim bends strongly,
// the middle barely moves. `blur` is a separate, small 4-tap average that
// only runs at the very edge, so the centre stays perfectly sharp.

static float sdRoundRect(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

static float2 sdRoundRectGrad(float2 p, float2 b, float r) {
    const float e = 0.5;
    float dx = sdRoundRect(p + float2(e, 0.0), b, r) - sdRoundRect(p - float2(e, 0.0), b, r);
    float dy = sdRoundRect(p + float2(0.0, e), b, r) - sdRoundRect(p - float2(0.0, e), b, r);
    float2 g = float2(dx, dy);
    float len = length(g);
    return len > 0.0001 ? g / len : float2(0.0);
}

static float4 tap(texture2d<float> content, float2 point) {
    float2 maxP = float2(content.get_width() - 1.0, content.get_height() - 1.0);
    return content.sample(sampler(coord::pixel), clamp(point, float2(0.0), maxP));
}

[[ stitchable ]] half4 refract(float2 position,
                               texture2d<float> content,
                               float2 size,
                               float radius,
                               float bend,
                               float softness) {
    float2 halfSize = size * 0.5;
    float2 p = position - halfSize;

    float d = sdRoundRect(p, halfSize, radius);
    if (d > 0.0) {
        return half4(tap(content, position));
    }

    const float rim = 30.0;
    float t = clamp(1.0 - (-d) / rim, 0.0, 1.0);
    float falloff = t * t * t;

    float2 n = sdRoundRectGrad(p, halfSize, radius);

    // convex lens: pull the sample toward the centre near the rim
    float2 offset = -n * falloff * bend * 26.0;

    // tangential drift reads as glass thickness, not a filter
    offset += float2(-n.y, n.x) * falloff * bend * 3.0;

    float2 point = position + offset;

    if (softness > 0.001) {
        // softness is applied only near the rim, never in the middle
        float amount = falloff * softness * 6.0;
        if (amount > 0.05) {
            float4 c0 = tap(content, point);
            float4 c1 = tap(content, point + float2(amount, 0.0));
            float4 c2 = tap(content, point - float2(amount, 0.0));
            float4 c3 = tap(content, point + float2(0.0, amount));
            float4 c4 = tap(content, point - float2(0.0, amount));
            return half4((c0 + c1 + c2 + c3 + c4) / 5.0);
        }
    }

    return half4(tap(content, point));
}
