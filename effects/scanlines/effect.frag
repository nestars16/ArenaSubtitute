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
    float line = smoothstep(0.25, 0.75, fract(qt_TexCoord0.y * p0));
    vec4 result = vec4(c.rgb * (1.0 - line * p1), c.a);
    fragColor = mix(texture(source, qt_TexCoord0), result, amount) * qt_Opacity;
}
