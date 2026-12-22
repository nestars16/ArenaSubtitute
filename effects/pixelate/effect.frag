#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform Params {
    mat4 qt_Matrix;
    float qt_Opacity;
    float amount;
    float time;
    float p0;
    float p1;
    float p2;
    float p3;
    vec2 resolution;
};
layout(binding = 1) uniform sampler2D source;
void main() {
    vec2 cells = vec2(p0, max(1.0, p0 * resolution.y / max(1.0, resolution.x)));
    vec2 uv = (floor(qt_TexCoord0 * cells) + 0.5) / cells;
    vec4 result = texture(source, uv);
    fragColor = mix(texture(source, qt_TexCoord0), result, amount) * qt_Opacity;
}
