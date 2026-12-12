#include <flutter/runtime_effect.glsl>

uniform vec2 uViewport;
uniform vec2 uOrigin;

out vec4 fragColor;

float ribbon(float distance, float width, float softness) {
    return 1.0 - smoothstep(width, width + softness, abs(distance));
}

vec3 iceField(vec2 p) {
    vec3 color = mix(vec3(0.983, 0.995, 1.0), vec3(0.902, 0.961, 0.968),
                     clamp(p.y, 0.0, 1.0));

    float blue = exp(-2.5 * length((p - vec2(-0.02, 0.66)) * vec2(1.1, 0.86)));
    float mint = exp(-3.4 * length((p - vec2(1.01, 0.82)) * vec2(1.0, 0.7)));
    color = mix(color, vec3(0.695, 0.862, 0.950), blue * 0.46);
    color = mix(color, vec3(0.689, 0.892, 0.842), mint * 0.58);

    // Curves enter from outside the viewport and carry through to the dock.
    float first = p.y - (0.18 + 0.52 * p.x + 0.12 * sin(3.8 * p.x - 0.6));
    float second = p.y - (0.77 + 0.21 * p.x - 0.085 * sin(5.0 * p.x + 0.6));
    float shoulder = ribbon(first + 0.025, 0.020, 0.068);
    color = mix(color, vec3(0.700, 0.868, 0.927), shoulder * 0.39);
    color = mix(color, vec3(0.99, 1.0, 1.0), ribbon(first, 0.0015, 0.013) * 0.76);
    float lower = ribbon(second + 0.017, 0.025, 0.051);
    color = mix(color, vec3(0.624, 0.856, 0.847), lower * 0.54);
    return mix(color, vec3(0.985, 1.0, 0.993),
               ribbon(second, 0.002, 0.011) * 0.77);
}

void main() {
    vec2 p = (FlutterFragCoord().xy + uOrigin) / uViewport;
    // An open curved ridge, not a circle. Its continuous displacement has a
    // compressed face and a broader release, like light through poured glass.
    float ridge = 0.77 - 0.66 * p.y + 0.135 * sin(5.1 * p.y + 0.2);
    float distance = p.x - ridge;
    float front = (distance + 0.026) / 0.058;
    float back = (distance - 0.044) / 0.106;
    float compression = exp(-front * front);
    float release = exp(-back * back);
    vec2 displacement = vec2(0.081, -0.046) * compression
                      - vec2(0.046, -0.019) * release;
    vec3 color = iceField(p + displacement);
    color = mix(color, vec3(1.0), ribbon(distance, 0.0005, 0.025) * 0.17);
    fragColor = vec4(color, 1.0);
}
