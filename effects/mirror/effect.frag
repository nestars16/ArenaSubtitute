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
    vec2 uv = qt_TexCoord0;
    if (p0 > 0.5) uv.x = abs(uv.x * 2.0 - 1.0);
    if (p1 > 0.5) uv.y = abs(uv.y * 2.0 - 1.0);
    vec4 result = texture(source, uv);
    fragColor = mix(texture(source, qt_TexCoord0), result, amount) * qt_Opacity;
}
