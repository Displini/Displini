// Based on the "warp" effect of Paper Shaders (https://github.com/paper-design/shaders), Copyright 2026 Paper,
// under the Apache License 2.0, see Licenses. Changed: rewritten in Metal for four colors and one pattern, with
// calculated noise instead of a texture, and with film grain.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float randomValue(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/// Random values that run smoothly into each other, one for each whole step of `p`.
static float smoothRandom(float2 p) {
    float2 cell = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(
        mix(randomValue(cell), randomValue(cell + float2(1, 0)), f.x),
        mix(randomValue(cell + float2(0, 1)), randomValue(cell + float2(1, 1)), f.x), f.y);
}

/// Four colors that flow into each other like watercolor, under film grain that stands still.
[[ stitchable ]] half4 flow(
    float2 position, half4 color, float4 bounds, half4 first, half4 second, half4 third, half4 fourth, float time
) {
    float2 point = position - bounds.xy;
    // In points from the middle, turned by 35 degrees.
    float2 p = (point - bounds.zw / 2) * 0.00714;
    p = float2(0.8192 * p.x - 0.5736 * p.y, 0.5736 * p.x + 0.8192 * p.y);

    float t = 0.0625 * time;
    float angle = smoothRandom(p + t) * 2 * M_PI_F;
    p += 1.2 * smoothRandom(p * 2 - t) * float2(cos(angle), sin(angle));
    for (int i = 1; i < 8; i++) {
        float n = float(i);
        p.x += 0.75 / n * cos(t + n * 1.5 * p.y);
        p.y += 0.75 / n * cos(t + n * p.x);
    }
    float shade = 3 * (0.5 + 0.5 * sin(p.x * 0.92) * cos(p.y * 0.92));
    half3 mixed = mix(first.rgb, second.rgb, half(smoothstep(0.0, 1.0, shade)));
    mixed = mix(mixed, third.rgb, half(smoothstep(1.0, 2.0, shade)));
    mixed = mix(mixed, fourth.rgb, half(smoothstep(2.0, 3.0, shade)));

    float grain = (randomValue(floor(point * 2)) - 0.5) * 0.34 + (smoothRandom(point * 1.8 + 90) - 0.5) * 0.2;
    // Less on very light and very dark colors, like film.
    half3 grained = mixed + half(grain) * 2 * min(mixed, 1 - mixed);
    return half4(saturate(grained) * color.a, color.a);
}
