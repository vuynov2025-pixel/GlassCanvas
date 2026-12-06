#include <metal_stdlib>
using namespace metal;

// Liquid-glass refraction.
// Displaces pixels of the panel's own content like a thick convex pane:
// almost nothing in the middle, a strong bend at the rim.
// No blur is involved — pixel positions change, colours stay sharp.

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

[[ stitchable ]] float2 refract(float2 position, float2 size, float radius, float amount) {
    float2 halfSize = size * 0.5;
    float2 p = position - halfSize;

    float d = sdRoundRect(p, halfSize, radius);
    if (d > 0.0) {
        return position;
    }

    const float rim = 30.0;
    float t = clamp(1.0 - (-d) / rim, 0.0, 1.0);
    float bend = t * t * t;

    float2 n = sdRoundRectGrad(p, halfSize, radius);

    // pull inward near the edge: looks like a convex lens
    float2 offset = -n * bend * amount * 26.0;

    // small tangential drift reads as thickness rather than a blur
    offset += float2(-n.y, n.x) * bend * amount * 3.0;

    return position + offset;
}
