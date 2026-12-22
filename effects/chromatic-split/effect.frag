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

    float aspect = max(resolution.x / max(resolution.y, 1.0), 0.01);
    float angle = radians(p1);
    vec2 direction = vec2(cos(angle),sin(angle));
    if (p2 > 0.5) direction = (qt_TexCoord0-0.5) * vec2(aspect,1.0) * 2.0;
    float pulse = p3 > 0.0 ? 0.75 + 0.25*sin(time*p3*6.2831853) : 1.0;
    vec2 delta = direction / vec2(aspect,1.0) * p0 / 1080.0 * pulse;
    vec4 red = texture(source, clamp(qt_TexCoord0+delta,vec2(0.0),vec2(1.0)));
    vec4 blue = texture(source, clamp(qt_TexCoord0-delta,vec2(0.0),vec2(1.0)));
    vec4 result = vec4(red.r,original.g,blue.b,max(original.a,max(red.a,blue.a)));

    fragColor = mix(original, result, amount) * qt_Opacity;
}
