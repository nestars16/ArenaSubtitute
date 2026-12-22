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
float grain(vec2 p) { return fract(sin(p.x*93.41 + p.y*27.83) * 15731.743); }
float noise(vec2 p) {
    vec2 cell = floor(p);
    vec2 t = fract(p); t = t*t*(3.0-2.0*t);
    return mix(mix(grain(cell),grain(cell+vec2(1.0,0.0)),t.x),
               mix(grain(cell+vec2(0.0,1.0)),grain(cell+vec2(1.0,1.0)),t.x),t.y);
}
vec4 sampleGlass(vec2 uv) { return texture(source,clamp(uv,vec2(0.0),vec2(1.0))); }

void main() {
    vec4 original = texture(source, qt_TexCoord0);

    float aspect = max(resolution.x / max(resolution.y, 1.0), 0.01);
    vec2 units = vec2(1.0 / aspect, 1.0) / 1080.0;
    vec2 domain = qt_TexCoord0 * vec2(aspect,1.0) * p2 + vec2(time*p3, time*p3*0.7);
    vec2 scatter = vec2(noise(domain), noise(domain + vec2(17.4,43.6))) * 2.0 - 1.0;
    vec2 uv = qt_TexCoord0 + scatter * units * p0;
    vec2 blur = units * p1;
    vec4 result = sampleGlass(uv) * 4.0;
    result += 2.0 * (sampleGlass(uv+vec2(blur.x,0.0)) + sampleGlass(uv-vec2(blur.x,0.0))
                  + sampleGlass(uv+vec2(0.0,blur.y)) + sampleGlass(uv-vec2(0.0,blur.y)));
    result += sampleGlass(uv+blur) + sampleGlass(uv-blur)
            + sampleGlass(uv+vec2(blur.x,-blur.y)) + sampleGlass(uv+vec2(-blur.x,blur.y));
    result /= 16.0;

    fragColor = mix(original, result, amount) * qt_Opacity;
}
