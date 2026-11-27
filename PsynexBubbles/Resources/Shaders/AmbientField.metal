//
//  AmbientField.metal
//  PsynexBubbles
//
//  The background behind the bubbles, drawn for every pixel of the screen.
//
//  Three layers, from bottom to top:
//   1. Four soft colour fields over the canvas. Each is a Gaussian blob that slowly orbits,
//      breathes and drifts in hue, so the background keeps morphing without drawing the eye.
//   2. The opening: a band of brand colour radiates from the seed while the fields bloom out of
//      that point on springs.
//   3. One soft ripple when the seed settles, in step with a haptic.
//
//  Where each field is, how far it reaches and how strong it is are the same for every pixel of
//  a frame, so `AmbientFieldParameters.swift` works them out once and passes them in. A pixel
//  then costs one exponential per field instead of nine trigonometric and exponential calls.
//
//  Units: positions in points, times in seconds, sizes as shares of the screen width.
//

#include <metal_stdlib>
using namespace metal;

namespace ambient {

// MARK: - The opening

// The colour band travels past the top of the screen in this time.
constant float waveDuration = 1.1;
constant float waveTravel = 1.3;           // screen heights
constant float waveWidth = 0.09;           // screen heights
constant float waveHueSpeed = 0.15;        // turns per second around the seed
constant float waveLightOpacity = 0.45;
constant float waveDarkOpacity = 0.6;
// The first four colours are the canvas and the fields; the rest are the band's spectrum.
constant int spectrumStart = 4;

// The ripple, timed with `IntroTimeline.settle` in Swift.
constant float settleTime = 1.0;
constant float rippleSpeed = 520.0;        // points per second
constant float rippleWidth = 14.0;         // points
constant float rippleLife = 0.9;
constant float rippleLightOpacity = 0.35;
constant float rippleDarkOpacity = 0.08;

// MARK: - The colour fields

// Mirrors `AmbientFieldParameters.fieldCount` and `stride` in Swift.
constant int fieldCount = 4;
constant int stride = 5;
// Index of each field's colour in the colour array: aqua, blue, violet, magenta.
constant int tints[fieldCount] = { 1, 2, 3, 7 };

// A slow domain warp bends the soft edges into organic shapes.
constant float warpDistance = 28.0;         // points
constant float2 warpScale = float2(170.0, 190.0);
constant float2 warpSpeed = float2(0.11, 0.09);

// MARK: - Helpers

// A Gaussian bump: 1 at `centre`, falling off over `width`.
static float bell(float value, float centre, float width) {
    return exp(-pow((value - centre) / width, 2.0));
}

// One colour field at this moment, read from the parameter array.
struct Field {
    float2 centre;
    float falloff;      // 1 / (reach² / 2), so the field fades to about 14 % at its reach
    float weight;       // opacity at the centre
    float hueShift;     // share of the next field's colour mixed in
};

static Field load(device const float *p) {
    return Field { float2(p[0], p[1]), p[2], p[3], p[4] };
}

// The four drifting colour fields over the canvas.
static half3 fields(float2 position, float elapsed, device const float *parameters, int count,
                    device const half4 *colors) {
    half3 color = colors[0].rgb;
    float2 warped = position + warpDistance * float2(sin(position.y / warpScale.x + elapsed * warpSpeed.x),
                                                     cos(position.x / warpScale.y - elapsed * warpSpeed.y));

    for (int index = 0; index < min(count, fieldCount); ++index) {
        Field field = load(parameters + index * stride);
        float2 offset = warped - field.centre;
        float weight = field.weight * exp(-dot(offset, offset) * field.falloff);
        int neighbour = tints[(index + 1) % fieldCount];
        half3 tint = mix(colors[tints[index]].rgb, colors[neighbour].rgb, half(field.hueShift));
        color = mix(color, tint, half(saturate(weight)));
    }
    return color;
}

// The band of brand colour radiating from the seed during the opening.
static half3 wave(half3 color, float2 offset, float distance, float height, float elapsed, bool isDark,
                  device const half4 *colors, int colorCount) {
    float share = saturate(elapsed / waveDuration);

    if (share >= 1.0 || colorCount <= spectrumStart) return color;

    // Ease-out cubic: fast at first, gently arriving.
    float front = height * waveTravel * (1.0 - pow(1.0 - share, 3.0));
    float band = exp(-pow((distance - front) / (waveWidth * height), 2.0)) * pow(1.0 - share, 1.5);
    int spectrum = colorCount - spectrumStart;
    // The hue goes around the seed and turns slowly, like light through a prism.
    float hue = fract(atan2(offset.y, offset.x) / (2.0 * M_PI_F) + elapsed * waveHueSpeed) * float(spectrum);
    int first = int(hue) % spectrum;
    half3 tint = mix(colors[spectrumStart + first].rgb, colors[spectrumStart + (first + 1) % spectrum].rgb, half(fract(hue)));
    return mix(color, tint, half(band * (isDark ? waveDarkOpacity : waveLightOpacity)));
}

// One soft ring of light as the seed settles.
static half3 ripple(half3 color, float distance, float elapsed, bool isDark) {
    float age = elapsed - settleTime;

    if (age <= 0.0 || age >= rippleLife) return color;

    float ring = bell(distance, age * rippleSpeed, rippleWidth) * (1.0 - age / rippleLife);
    return mix(color, half3(1.0h), half(ring * (isDark ? rippleDarkOpacity : rippleLightOpacity)));
}

} // namespace ambient

// MARK: - Entry point

// fields: `stride` floats per colour field from `AmbientFieldParameters.values`.
// colors: canvas, aqua, blue, violet, then the spectrum used by the opening band.
[[ stitchable ]] half4 ambientField(float2 position, float4 bounds, float elapsed, float2 origin, float isDark,
                                    device const float *fields, int fieldFloatCount,
                                    device const half4 *colors, int colorCount) {
    bool dark = isDark > 0.5;
    float2 offset = position - origin;
    float distance = length(offset);

    half3 color = ambient::fields(position, elapsed, fields, fieldFloatCount / ambient::stride, colors);
    color = ambient::wave(color, offset, distance, bounds.w, elapsed, dark, colors, colorCount);
    color = ambient::ripple(color, distance, elapsed, dark);

    return half4(color, 1.0h);
}
