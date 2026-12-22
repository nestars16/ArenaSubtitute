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
    vec4 c = texture(source, qt_TexCoord0);
    vec2 uv = qt_TexCoord0;
    float wave = 0.5 + 0.5 * sin(uv.x * 10.0 + uv.y * 7.0 + time * p0 * 3.0);
    vec3 light = vec3(0.7, 0.15, 1.0) * wave * p1;
    vec3 rgb = c.a > 0.00001 ? c.rgb / c.a : vec3(0.0);
    vec4 result = vec4((1.0 - (1.0 - rgb) * (1.0 - light)) * c.a, c.a);
    fragColor = mix(texture(source, qt_TexCoord0), result, amount) * qt_Opacity;
}
