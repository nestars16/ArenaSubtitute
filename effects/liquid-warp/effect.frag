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
    vec2 pos = (qt_TexCoord0-0.5) * vec2(aspect,1.0);
    float phase = time*p2;
    float theta = sin(length(pos)*p1*3.0-phase)*p3*0.12;
    vec2 rotated = vec2(pos.x*cos(theta)-pos.y*sin(theta),pos.x*sin(theta)+pos.y*cos(theta));
    vec2 wave = vec2(sin(pos.y*p1*6.2831853+phase),cos(pos.x*p1*6.2831853-phase*0.8));
    vec2 uv = (rotated+wave*p0/1080.0)/vec2(aspect,1.0)+0.5;
    uv = 1.0 - abs(mod(uv,2.0)-1.0);
    vec4 result = texture(source,uv);

    fragColor = mix(original, result, amount) * qt_Opacity;
}
