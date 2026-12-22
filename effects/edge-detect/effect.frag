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
float luminance(vec2 uv) {
    vec4 c = texture(source, clamp(uv, vec2(0.0), vec2(1.0)));
    return dot(c.rgb, vec3(0.2126,0.7152,0.0722));
}

void main() {
    vec4 original = texture(source, qt_TexCoord0);

    float aspect = max(resolution.x / max(resolution.y, 1.0), 0.01);
    float radius = max(p0 / 1080.0, 1.0 / max(resolution.y, 1.0));
    vec2 d = vec2(radius / aspect, radius);
    vec2 uv = qt_TexCoord0;
    float a = luminance(uv + d * vec2(-1.0,-1.0));
    float b = luminance(uv + d * vec2( 0.0,-1.0));
    float c = luminance(uv + d * vec2( 1.0,-1.0));
    float e = luminance(uv + d * vec2(-1.0, 0.0));
    float f = luminance(uv + d * vec2( 1.0, 0.0));
    float g = luminance(uv + d * vec2(-1.0, 1.0));
    float h = luminance(uv + d * vec2( 0.0, 1.0));
    float i = luminance(uv + d * vec2( 1.0, 1.0));
    vec2 gradient = vec2(c + 2.0*f + i - a - 2.0*e - g,
                         g + 2.0*h + i - a - 2.0*b - c);
    float edge = clamp(length(gradient) * p1, 0.0, 1.0);
    vec3 tint = p3 > 0.5 ? 0.5 + 0.5 * cos(vec3(0.0,2.1,4.2) + time*p2 + uv.x*3.0 + uv.y*2.0) : vec3(1.0);
    vec4 result = vec4(tint * edge * original.a, original.a);

    fragColor = mix(original, result, amount) * qt_Opacity;
}
