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
    vec4 original = texture(source, qt_TexCoord0);

    vec3 rgb = original.a > 0.00001 ? original.rgb/original.a : vec3(0.0);
    if (p3 > 0.5) rgb = vec3(dot(rgb,vec3(0.2126,0.7152,0.0722)));
    vec3 offsets = p3 > 0.5 ? vec3(0.0) : vec3(0.0,0.17,0.34);
    vec3 color = 0.5 - 0.5*cos(6.2831853*(rgb*p0+p1+time*p2+offsets));
    vec4 result = vec4(color*original.a,original.a);

    fragColor = mix(original, result, amount) * qt_Opacity;
}
