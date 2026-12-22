#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 fragColor;
layout(std140,binding=0) uniform Params {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float style;
    vec2 resolution;
};
layout(binding=1) uniform sampler2D outgoing;
layout(binding=2) uniform sampler2D incoming;
// Stable screen-space ranks: no dependence on video pixels or animation time.
float bayer2(vec2 cell) {
    vec2 v = mod(cell, 2.0);
    return mod(v.x + v.y, 2.0) * 2.0 + v.y;
}
float rank4(vec2 cell) {
    return (4.0 * bayer2(cell) + bayer2(floor(cell / 2.0)) + 0.5) / 16.0;
}
float hashCell(vec2 cell) {
    vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}
void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(progress, 0.0, 1.0);
    // Exact endpoints also protect letterboxing and alpha.
    if (p <= 0.0) { fragColor = texture(outgoing, uv) * qt_Opacity; return; }
    if (p >= 1.0) { fragColor = texture(incoming, uv) * qt_Opacity; return; }
    vec2 size = max(resolution, vec2(1.0));
    vec2 pixel = uv * size;
    float scale = max(size.y / 720.0, 0.5);
    float blend = p;
    vec2 fromUV = uv;
    vec2 toUV = uv;
    if (style < 0.5) {
        blend = p;
    } else if (style < 1.5) {
        blend = step(rank4(floor(pixel / (4.0 * scale))), p);
    } else if (style < 2.5) {
        float rank = hashCell(floor(pixel / (24.0 * scale)));
        blend = smoothstep(rank - 0.035, rank + 0.035, p * 1.08 - 0.04);
    } else if (style < 3.5) {
        vec2 grid = pixel / (44.0 * scale);
        vec2 local = abs(fract(grid) - 0.5);
        float distance = local.x + local.y;
        float sweep = (uv.x + uv.y) * 0.5;
        float rank = 0.65 * sweep + 0.35 * distance;
        blend = smoothstep(rank - 0.015, rank + 0.015, p * 1.04 - 0.02);
    } else if (style < 4.5) {
        vec2 aspect = vec2(size.x / size.y, 1.0);
        vec2 centered = (uv - 0.5) * aspect;
        float radius = length(centered);
        float limit = length(aspect * 0.5);
        float edge = p * (limit + 0.16) - 0.08;
        float ring = exp(-pow((radius - edge) / 0.10, 2.0));
        vec2 direction = centered / max(radius, 0.0001) / aspect;
        float wave = sin((radius - edge) * 70.0) * ring * 0.024 * sin(p * 3.14159265);
        fromUV = clamp(uv + direction * wave, vec2(0.0), vec2(1.0));
        toUV = clamp(uv - direction * wave, vec2(0.0), vec2(1.0));
        blend = 1.0 - smoothstep(edge - 0.035, edge + 0.035, radius);
    }
    if (style >= 4.5 && style < 5.5) {
        // Procedural circle-pattern mask swept by a directional gradient.
        // Pattern geometry stays fixed as the clips animate.
        vec2 tile = fract(pixel / (42.0 * scale)) - 0.5;
        float shape = clamp(length(tile) / 0.70710678, 0.0, 1.0);
        float rank = uv.x * 0.62 + shape * 0.38;
        blend = smoothstep(rank - 0.018, rank + 0.018, p * 1.04 - 0.02);
    } else if (style >= 5.5 && style < 6.5) {
        // Mario-inspired pixelation peaks midway, then resolves into the next
        // clip. Blend to the incoming image instead of a solid-color midpoint.
        float peak = sin(p * 3.14159265);
        float block = 1.0 + floor(pow(peak, 1.4) * 64.0 * scale);
        vec2 snapped = clamp((floor(pixel / block) + 0.5) * block / size,
                             vec2(0.0), vec2(1.0));
        fromUV = mix(uv, snapped, smoothstep(0.0, 0.12, p));
        toUV = mix(uv, snapped, 1.0 - smoothstep(0.88, 1.0, p));
        blend = smoothstep(0.30, 0.70, p);
    } else if (style >= 6.5) {
        // Pixel Melt adaptation: pull outgoing columns downward; reveal the
        // incoming clip wherever the displaced source has left the canvas.
        float column = floor(pixel.x / (5.0 * scale));
        float jagged = hashCell(vec2(column, 7.0));
        float displacedY = uv.y - p / max(uv.y, 1.0 / size.y) - p * 0.8 * jagged;
        fromUV = vec2(uv.x, clamp(displacedY, 0.0, 1.0));
        blend = 1.0 - smoothstep(0.0, 1.0 / size.y, displacedY);
    }
    fragColor = mix(texture(outgoing, fromUV), texture(incoming, toUV), blend) * qt_Opacity;
}
