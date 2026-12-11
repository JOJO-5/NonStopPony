#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
// ImageFiltered binds the capsule's decorative child as the only input.
uniform sampler2D uSource;
out vec4 fragColor;

void main() {
  vec2 localUv = FlutterFragCoord().xy / uSize;
  vec2 halfSize = 0.5 * uSize;
  float shortSide = min(uSize.x, uSize.y);
  float radius = 0.38 * shortSide;

  // Rounded-rectangle distance and outward normal in pixel space so the rim
  // follows the capsule across different tab widths.
  vec2 position = (localUv - 0.5) * uSize;
  vec2 corner = abs(position) - (halfSize - radius);
  vec2 outside = max(corner, 0.0);
  float cornerDistance = length(outside);
  float inset = max(radius - cornerDistance - min(max(corner.x, corner.y), 0.0), 0.0);
  vec2 side = corner.x > corner.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
  vec2 normal = (cornerDistance > 0.0 ? outside / cornerDistance : side) * sign(position);

  float rim = 1.0 - smoothstep(0.0, 0.22 * shortSide, inset);
  vec2 warp = normal * (0.09 * shortSide * rim) / uSize;
  vec2 halfTexel = 0.5 / uSize;
  vec2 sampleUv = clamp(localUv - warp, halfTexel, 1.0 - halfTexel);
  // Flutter 3.38's GLES image-filter input has an inverted texture Y axis.
#ifdef IMPELLER_TARGET_OPENGLES
  sampleUv.y = 1.0 - sampleUv.y;
#endif

  vec4 refracted = texture(uSource, sampleUv);
  float lighting = dot(normal, vec2(-0.6, -0.8));
  float lip = 1.0 - smoothstep(0.025 * shortSide, 0.095 * shortSide, inset);
  float highlight = max(lighting, 0.0) * (0.12 * rim + 0.30 * lip);
  float shade = max(-lighting, 0.0) * 0.16 * rim;
  fragColor = mix(mix(refracted, vec4(0.24, 0.45, 0.50, 0.58), shade),
                 vec4(1.0), highlight);
}
