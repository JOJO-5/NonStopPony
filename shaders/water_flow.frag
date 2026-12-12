#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 size;
uniform vec2 imageSize;
uniform float seconds;
uniform vec2 tilt;
uniform float swell;
uniform float flowing;
uniform vec3 sky;
uniform sampler2D water;
out vec4 fragColor;

void main() {
    vec2 pos = FlutterFragCoord().xy;
    vec2 uv = pos / size;
    vec2 p = (pos - size * 0.5) / min(size.x, size.y);
    // Flow along the diagonal crest. Intersecting waves travel at different
    // phase velocities, so the leading and trailing edges bend independently.
    vec2 along = vec2(-0.8, 0.6);
    vec2 across = vec2(0.6, 0.8);
    float s = dot(p, along);
    float n = dot(p, across);
    float a = 8.0*s + 3.0*n - 1.65*seconds;
    float b = 13.0*n - 5.0*s + 1.14*seconds + 0.55*sin(a);
    float c = 23.0*s + 9.0*n - 2.48*seconds + 0.7*sin(b);
    float energy = 0.62*flowing + 0.35*length(tilt) + 1.15*swell;
    vec2 slope = across * (sin(a) + 0.48*sin(b)) +
                 along * (0.46*cos(b) + 0.18*sin(c));
    vec2 displacement = energy * 5.4 * slope +
        tilt * (9.0 + 4.0*cos(b)) + 2.2 * across * dot(tilt, along) * sin(c);
    // Pin the boundary of the oversized texture and match BoxFit.cover.
    vec2 edge = smoothstep(vec2(0.0), vec2(0.065), min(uv, 1.0-uv));
    vec2 cover = imageSize * max(size.x/imageSize.x, size.y/imageSize.y);
    vec2 sampleUV = (pos - size*0.5 - displacement*edge) / cover + 0.5;
    vec3 base = texture(water, sampleUV).rgb;
    float light = (0.034*cos(a) + 0.018*cos(b) + 0.009*sin(c)) * energy;
    // Tint the water, keeping the bright moving crests distinct at night.
    float horizon = smoothstep(0.0, 1.0, uv.y + 0.22 * (uv.x - 0.5));
    vec3 dawn = mix(vec3(1.06, 1.0, 1.0), vec3(1.27, 0.99, 0.81), horizon);
    vec3 dusk = mix(vec3(0.98, 0.83, 0.99), vec3(1.20, 0.87, 0.80), horizon);
    vec3 color = base * (vec3(1.0) + sky.x * (dawn - 1.0) + sky.y * (dusk - 1.0));
    float crest = smoothstep(0.73, 1.0, base.r);
    vec3 moon = mix(vec3(0.56, 0.68, 0.83), vec3(0.18, 0.33, 0.57), horizon);
    moon += (base - vec3(0.74, 0.86, 0.97)) * 0.65 + 0.22 * crest;
    fragColor = vec4(clamp(mix(color, moon, sky.z) + light, 0.0, 1.0), 1.0);
}
