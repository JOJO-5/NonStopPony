#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uRefraction;

out vec4 fragColor;

// One continuous ribbon crosses the panel in both directions. The two samples
// on either side of its shoulder read as a body of colored light and its seam.
vec3 iceTexture(vec2 uv) {
    vec3 ice = mix(vec3(0.963, 0.987, 0.989), vec3(0.897, 0.949, 0.955), uv.y);
    float caustic = exp(-3.2 * length(uv - vec2(0.76, 0.49)));
    ice = mix(ice, vec3(0.774, 0.920, 0.914), 0.63 * caustic);

    float ribbonY = 0.70 - 0.34 * uv.x + 0.075 * sin(5.8 * uv.x + 0.30);
    float distance = uv.y - ribbonY;
    float ribbon = smoothstep(-0.031, -0.013, distance)
        * (1.0 - smoothstep(0.014, 0.044, distance));
    vec3 ribbonColor = mix(
        vec3(0.53, 0.79, 0.82),
        vec3(0.53, 0.80, 0.75),
        smoothstep(0.10, 0.91, uv.x)
    );
    ice = mix(ice, ribbonColor, 0.77 * ribbon);
    float seam = 1.0 - smoothstep(0.0015, 0.007, abs(distance + 0.019));
    return mix(ice, vec3(0.988, 1.0, 1.0), seam * 0.93);
}

// Warp a rounded silhouette before measuring its edge. The upper shoulder,
// left lobe and taper at the bottom right have different curvature.
vec2 lensCoords(vec2 p) {
    vec2 q = (p - vec2(0.507, 0.510)) / vec2(0.450, 0.331);
    q.x += 0.16 * q.y + 0.11 * q.y * q.y;
    q.y += 0.13 * q.x + 0.12 * sin(2.55 * q.x);
    q.y *= 1.0 + 0.13 * q.x;
    return q;
}

float lensRadius(vec2 p) {
    vec2 a = abs(lensCoords(p));
    return pow(pow(a.x, 2.85) + pow(a.y, 2.85), 1.0 / 2.85);
}

void main() {
    vec2 p = FlutterFragCoord().xy / uSize;
    float radius = lensRadius(p);
    float inset = 1.0 - radius;
    vec2 stepUV = 1.0 / uSize;
    vec2 gradient = vec2(
        lensRadius(p + vec2(stepUV.x, 0.0)) - radius,
        lensRadius(p + vec2(0.0, stepUV.y)) - radius
    );
    vec2 normal = gradient / max(length(gradient), 0.0001);
    float inside = smoothstep(0.0, 0.010, inset);

    // Broad center magnification and a steeper displacement at the bezel.
    // The two terms fade separately, so the rim folds the seam while the
    // center still shows a recognizable, enlarged version of the ribbon.
    vec2 center = vec2(0.507, 0.510);
    vec2 zoomed = center + (p - center) * 0.78;
    float zoom = smoothstep(0.027, 0.25, inset);
    float bevel = smoothstep(0.001, 0.047, inset)
        * (1.0 - smoothstep(0.065, 0.29, inset));
    vec2 offset = (zoomed - p) * zoom
        - normal * (28.0 * stepUV) * bevel;
    vec3 color = iceTexture(p + offset * uRefraction);

    // Directional shadows and highlights follow the changing edge normal.
    vec2 light = normalize(vec2(-0.66, -0.76));
    float lit = dot(normal, light);
    float bright = smoothstep(-0.12, 0.88, lit);
    float dark = smoothstep(0.08, 0.92, -lit);
    float outsideShadow = (1.0 - smoothstep(0.025, 0.115, -inset))
        * (1.0 - inside);
    color = mix(color, vec3(0.44, 0.61, 0.65), outsideShadow * dark * 0.27);
    color = mix(color, vec3(0.94, 0.995, 0.997), inside * 0.065);

    float rim = inside * (1.0 - smoothstep(0.04, 0.18, inset));
    color = mix(color, vec3(0.43, 0.63, 0.66), dark * rim * 0.43);
    color = mix(color, vec3(1.0), bright * rim * 0.82);
    float glint = inside * (1.0 - smoothstep(0.007, 0.027, abs(inset - 0.021)));
    color = mix(color, vec3(0.99, 1.0, 1.0), glint * (0.28 + 0.55 * bright));

    float coverage = smoothstep(0.0, 0.16, p.y);
    fragColor = vec4(color * coverage, coverage);
}
