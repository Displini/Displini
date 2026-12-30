#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// Positions are in points, so the texture is equally coarse on every screen.

static float hash(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/// Random values that run smoothly into each other, one for each whole step of `p`.
static float smoothNoise(float2 p) {
    float2 cell = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(
        mix(hash(cell), hash(cell + float2(1, 0)), f.x),
        mix(hash(cell + float2(0, 1)), hash(cell + float2(1, 1)), f.x), f.y);
}

/// How high the paper is: long fibers in two directions, with something finer in between.
static float sheet(float2 p) {
    float2 w = p + 6 * float2(smoothNoise(p / 23), smoothNoise(p / 23 + 40));
    float fibers = smoothNoise(float2(w.x * 0.8 + w.y * 0.6, (w.y * 0.8 - w.x * 0.6) * 7) / 11)
        + smoothNoise(float2(w.x * 0.5 - w.y * 0.87, (w.y * 0.5 + w.x * 0.87) * 7) / 13 + 70);
    return 0.4 * fibers + 0.45 * smoothNoise(p / 2.3) + 0.5 * smoothNoise(p / 5.1 + 9);
}

/// Paper lit from one side, with film grain. `top` is where the view starts on the screen, and `night` is 0 or 1.
[[ stitchable ]] half4 paper(float2 position, half4 color, float top, float night) {
    float2 p = position + float2(0, top);
    float relief = sheet(p) - sheet(p + 0.9);
    float grain = hash(floor(p * 1.5)) - 0.5;
    float shade = relief * (0.05 - 0.018 * night) + grain * (0.05 - 0.015 * night);
    return half4(saturate(color.rgb + half(shade)) * color.a, color.a);
}

/// Thin lines, like light on the bottom of a pool.
static float caustic(float2 p, float time) {
    float lines = 0;
    float2 q = p;
    for (int i = 0; i < 3; i++) {
        q = p + float2(cos(time * 0.5 - q.x + i) + sin(time * 0.4 + q.y), sin(time * 0.5 - q.y + i) + cos(time * 0.4 + q.x));
        lines += 1 / (1 + 30 * abs(sin(q.x) * cos(q.y)));
    }
    return lines / 3;
}

/// Water in front of `color`, up to `level`, from 0 to 1.
[[ stitchable ]] half4 water(float2 position, half4 color, float4 bounds, half4 ink, float level, float time) {
    float2 p = position - bounds.xy;
    // The waves are below the edge at 0, and above it at 1.
    float surface = mix(bounds.w + 4, -4.0, level) + 1.6 * sin(p.x * 0.035 + time * 1.3) + sin(p.x * 0.061 - time * 0.9);
    float depth = p.y - surface;
    float isWet = smoothstep(-0.5, 0.5, depth);
    float edge = isWet * (1 - smoothstep(1.0, 2.2, depth));
    float amount = isWet * (0.1 + 0.18 * caustic(p / 24, time)) + 0.25 * edge;
    return half4(mix(color.rgb, ink.rgb, half(amount)), color.a);
}
