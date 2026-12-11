#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform sampler2D uBackdrop;
out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  vec2 center = uv - vec2(0.5);
  float rim = smoothstep(0.22, 0.50, max(abs(center.x), abs(center.y)));
  vec2 offset = center * rim * 0.20;
  vec2 pixel = 1.0 / uSize;
  vec2 at = clamp(uv - offset, pixel, 1.0 - pixel);
  vec4 refracted = texture(uBackdrop, at);
  float sheen = pow(max(0.0, 1.0 - uv.x * 0.40 - uv.y), 3.0);
  fragColor = mix(refracted, vec4(1.0), 0.20 * sheen + 0.08 * rim);
}
