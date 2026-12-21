#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uEdge;
uniform float uIntensity;
uniform float uLinear;
uniform sampler2D uFrame;
uniform sampler2D uLut;

out vec4 fragColor;

vec3 sampleSlice(vec2 rg, float blue) {
    vec2 position = rg + vec2(0.5, 0.5 + blue * uEdge);
    return texture(uLut, position / vec2(uEdge, uEdge * uEdge)).rgb;
}

vec3 toLinear(vec3 color) {
    return mix(color / 12.92, pow((color + 0.055) / 1.055, vec3(2.4)),
               step(0.04045, color));
}

vec3 toSRGB(vec3 color) {
    return mix(color * 12.92, 1.055 * pow(color, vec3(1.0 / 2.4)) - 0.055,
               step(0.0031308, color));
}

void main() {
    vec2 uv = FlutterFragCoord().xy / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
    uv.y = 1.0 - uv.y;
#endif
    vec4 source = texture(uFrame, uv);
    vec3 rgb = clamp(source.rgb / max(source.a, 0.001), 0.0, 1.0);
    if (uLinear > 0.5) rgb = toLinear(rgb);
    vec3 cell = rgb * (uEdge - 1.0);
    vec3 lo = sampleSlice(cell.rg, floor(cell.b));
    vec3 hi = sampleSlice(cell.rg, ceil(cell.b));
    vec3 color = mix(rgb, mix(lo, hi, fract(cell.b)), uIntensity);
    if (uLinear > 0.5) color = toSRGB(color);
    fragColor = vec4(color * source.a, source.a);
}
