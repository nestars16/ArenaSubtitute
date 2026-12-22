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
    vec3 rgb = c.a > 0.00001 ? c.rgb / c.a : vec3(0.0);
    vec3 axis = normalize(vec3(1.0));
    float angle = radians(p0);
    vec3 rotated = rgb * cos(angle) + cross(axis, rgb) * sin(angle) + axis * dot(axis, rgb) * (1.0 - cos(angle));
    float gray = dot(rotated, vec3(0.2126, 0.7152, 0.0722));
    vec4 result = vec4(clamp(mix(vec3(gray), rotated, p1), 0.0, 1.0) * c.a, c.a);
    fragColor = mix(texture(source, qt_TexCoord0), result, amount) * qt_Opacity;
}
