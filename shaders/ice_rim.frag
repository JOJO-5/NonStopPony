#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform sampler2D uSource;
out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec2 p = (uv - 0.5) / 0.48;
  float r = length(p);
  vec2 direction = p / max(r, 0.001);
  float inset = max(1.0 - r, 0.0);
  float coverage = 1.0 - smoothstep(0.986, 1.0, r);

  // Displace the painted light bands in a narrow annulus. The center stays
  // registered to the unfiltered background painting beneath the lens.
  float rim = (1.0 - smoothstep(0.045, 0.24, inset))
            * smoothstep(0.0, 0.06, inset);
  vec2 texel = 0.5 / uSize;
  vec2 at = clamp(uv - direction * vec2(0.105, 0.095) * rim,
                 texel, 1.0 - texel);
#ifdef IMPELLER_TARGET_OPENGLES
  at.y = 1.0 - at.y;
#endif

  vec4 ice = texture(uSource, at);
  float side = dot(direction, vec2(-0.64, -0.77));
  float lip = 1.0 - smoothstep(0.004, 0.06, inset);
  float cool = (0.12 * rim + 0.14 * lip) * (0.55 + 0.45 * max(-side, 0.0));
  float shine = lip * max(side, 0.0) * 0.52;
  ice = mix(ice, vec4(0.48, 0.79, 0.84, 1.0), cool);
  fragColor = mix(ice, vec4(1.0), shine) * coverage;
}
