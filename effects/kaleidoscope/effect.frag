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
    vec2 pos = (qt_TexCoord0 - 0.5) * vec2(aspect,1.0);
    float radius = length(pos) / p2;
    float angle = atan(pos.y, pos.x + 0.000001) + radians(p1) + time*p3;
    float sector = 6.2831853 / max(2.0, floor(p0+0.5));
    angle = abs(mod(angle + sector*0.5, sector) - sector*0.5);
    vec2 uv = vec2(cos(angle),sin(angle)) * radius / vec2(aspect,1.0) + 0.5;
    uv = 1.0 - abs(mod(uv,2.0) - 1.0);
    vec4 result = texture(source, uv);

    fragColor = mix(original, result, amount) * qt_Opacity;
}
