//
//  BubbleFilm.metal
//  PsynexBubbles
//
//  The soap film over every bubble, drawn for each pixel of the film layer.
//
//  How one pixel is coloured, in order:
//   1. Find the bubble: the layer colour encodes its index (S3), or a loop searches for it (S1).
//   2. Unstretch the pixel, so the film always lives on a round unit disc, `q`.
//   3. Pretend the disc is a sphere seen from the front (a "sphere impostor"): `z` is how much the
//      surface faces the viewer, 1 at the centre and 0 at the rim.
//   4. Read the film thickness there: the simulated grid from `FilmFlow.swift` plus a fine octave.
//   5. Turn thickness and viewing angle into colour: thin-film interference, the rainbow.
//   6. Decide how visible the film is: almost clear in the middle, bright at the rim (Fresnel).
//   7. Add reflections of an imagined photo studio: upright from the front wall, point-mirrored
//      from the back wall.
//   8. While popping: cut the hole, draw the rainbow rim and the ring left behind.
//
//  Units: positions in points, `q` in bubble radii, film thickness in nanometres.
//  Output: premultiplied colour, so transparent pixels cost nothing to composite.
//

#include <metal_stdlib>
using namespace metal;

namespace film {

// MARK: - Layout shared with Swift

// Floats per bubble in the parameter array. Mirrors `FilmParameters.append` in Swift.
constant int stride = 12;
// Most bubbles on screen; the index encoding in the layer colour divides by this.
constant int capacity = 40;
// The thickness grid of one bubble is `fieldSize` × `fieldSize`. Mirrors `FilmPatch.size`.
constant int fieldSize = 12;

// MARK: - Constants

// Thickness range of a visible soap film, in nanometres.
constant float maximumThickness = 1000.0;
// Fine detail added on top of the coarse simulated grid.
constant float fineFlowAmplitude = 80.0;
constant float fineFlowScale = 2.3;
constant float fineFlowSpeed = 1.3;

// Refractive index of soapy water.
constant float filmIndex = 1.33;
// Display gamma used to encode the analytic colour like the lookup table.
constant float displayGamma = 2.2;

// Size of the lookup table built by `ThinFilmTable.swift`: thickness × cosine of the view angle.
constant float tableWidth = 256.0;
constant float tableHeight = 16.0;
constant float tableFirstCosine = 0.05;

// Brand grading: the interference order repeats about every 420 nm of thickness.
constant float brandCycle = 420.0;

// Contrast and lift of the film colour, so the rainbow stays soft over a face.
constant half colorContrast = 0.80h;
constant half colorLift = 0.08h;

// Opacity of the film: almost clear facing the viewer, nearly solid at grazing angles.
constant float faceOpacity = 0.07;
constant float rimOpacity = 0.88;
// Below about 20 nm a film reflects nothing (destructive interference): "black film".
constant float blackFilmThickness = 20.0;
constant float visibleFilmThickness = 130.0;

// The thin dark (or, in dark mode, light) line at the outline.
constant float rimStart = 0.90;
constant float rimPeak = 0.975;
constant half rimDarkening = 0.72h;
constant half rimBrightening = 1.35h;
constant half rimOpacityFloor = 0.75h;

// Reflections of the studio.
constant float minimumFacing = 0.25;
constant float studioScale = 0.85;
constant half frontHighlightOpacity = 0.92h;
constant half backHighlightStrength = 0.45h;
// The back wall has its own film, slightly different from the front.
constant float backWallSeedOffset = 0.37;
constant half backColorShare = 0.5h;

// The studio, in reflection space: positions and sizes are in bubble radii.
constant float2 keyCentre = float2(-0.33, -0.40);
constant float keyTiltDrift = 0.25;
constant float keySine = 0.643;              // sin 40°
constant float keyCosine = 0.766;            // cos 40°
constant float keyBend = 0.7;
constant float2 keyHalfSize = float2(0.17, 0.05);
constant float keyCorner = 0.05;
constant float2 keySoftness = float2(0.035, 0.05);
constant float keyBrightness = 0.90;
constant float2 fillCentre = float2(0.30, 0.34);
constant float fillTiltDrift = 0.15;
constant float2 fillHalfSize = float2(0.035, 0.03);
constant float fillCorner = 0.03;
constant float2 fillSoftness = float2(0.01, 0.025);
constant float fillBrightness = 0.60;

// Popping, after Taylor–Culick film retraction: a hole opens from the touch point.
constant float popSweep = 0.08;           // seconds for the hole to cross the bubble
constant float popFade = 0.1;             // seconds for the ring to fade
constant float popFadeStart = 0.75;       // share of the sweep when the ring starts to fade
constant float holeDiameters = 2.0;       // the hole travels the whole diameter
constant float rimBaseWidth = 0.05;
constant float rimGrowth = 0.13;          // the rim gathers film, so it widens as √t
constant float shockGap = 0.05;
constant float shockWidth = 0.05;
constant float shockDarkening = 0.18;
constant float sweepEndStart = 0.85;
constant float ringGrowth = 0.08;
constant float ringInner = 0.02;
constant float ringOuter = 0.09;
constant float ringStart = 0.001;
constant half popTintShare = 0.7h;
constant half popBandOpacity = 0.95h;

// The rainbow on the popping rim: a thickness sweep that walks through the interference orders.
constant float rainbowBase = 330.0;
constant float rainbowPerRadius = 260.0;
constant float rainbowPerRadian = 45.0;
constant float rainbowCycle = 900.0;
constant float rainbowSpan = 700.0;
constant float rainbowFloor = 180.0;

// S1 search: a popping bubble covers its ring, a whole one its outline plus anti-aliasing.
constant float popReach = 1.2;
constant float edgeMargin = 1.5;

// MARK: - Types

struct Scene {
    float time;
    float2 light;
    float2 gravity;
    float quality;      // 0 full, 1 reduced, 2 minimal
    float model;        // 0 lookup table, 1 analytic
    float brandGrade;
    float isDark;
};

// One bubble, read from the parameter array.
struct Bubble {
    float2 centre;
    float radius;
    // Inverse of the bubble's stretch, as the symmetric matrix [[a, b], [b, c]].
    float3 inverseStretch;
    float seed;
    float opacity;
    float popAge;       // seconds since the pop, or negative while whole
    float2 popOrigin;   // touch point in bubble radii
};

static Bubble load(device const float *p) {
    return Bubble { float2(p[0], p[1]), max(p[2], 1.0), float3(p[3], p[4], p[5]), p[6], p[7], p[8], float2(p[9], p[10]) };
}

// The pixel in the bubble's own round coordinates.
static float2 unstretch(Bubble bubble, float2 position) {
    float2 offset = position - bubble.centre;
    float3 m = bubble.inverseStretch;
    return float2(m.x * offset.x + m.y * offset.y, m.y * offset.x + m.z * offset.y) / bubble.radius;
}

// MARK: - Film thickness

// The colour flow of the Psynex sphere, reused as fine thickness detail: four slow sine waves.
static float flow(float3 n, float time, float seed) {
    float3 p = n * 2.2 + seed * 17.0;
    return sin(p.x * 1.5 + time * 0.82) * 0.30
         + sin(p.y * 2.0 + time * 0.66) * 0.25
         + sin(p.z * 1.8 + time * 0.90) * 0.25
         + sin((p.x + p.z) * 1.2 + time * 0.50) * 0.20;
}

// Bilinear thickness from the bubble's simulated grid (see `FilmFlow.swift`).
static float fieldThickness(device const float *field, float2 q) {
    float2 grid = clamp((q + 1.0) * 0.5 * float(fieldSize) - 0.5, 0.0, float(fieldSize - 1));
    int column = min(int(grid.x), fieldSize - 2);
    int row = min(int(grid.y), fieldSize - 2);
    float2 share = grid - float2(column, row);
    float top = mix(field[row * fieldSize + column], field[row * fieldSize + column + 1], share.x);
    float bottom = mix(field[(row + 1) * fieldSize + column], field[(row + 1) * fieldSize + column + 1], share.x);
    return mix(top, bottom, share.y);
}

// The simulated grid carries drainage, swirls and sloshing; the fine octave adds detail the coarse
// grid cannot hold.
static float thickness(device const float *field, float2 q, float z, float seed, float time, float quality) {
    float d = fieldThickness(field, q);

    if (quality < 1.5) {
        d += fineFlowAmplitude * flow(float3(q * fineFlowScale, z), time * fineFlowSpeed, seed);
    }
    return clamp(d, 0.0, maximumThickness);
}

// MARK: - Film colour

// Spectral sensitivity of the eye in Fourier space, a Gaussian fit to the CIE colour matching
// functions. Belcour and Barla, "A Practical Extension to Microfacet Theory for the Modeling of
// Varying Iridescence", SIGGRAPH 2017: https://belcour.github.io/blog/research/publication/2017/05/01/brdf-thin-film.html
// Ported from three.js (MIT): https://github.com/mrdoob/three.js/blob/dev/src/renderers/shaders/ShaderChunk/iridescence_fragment.glsl.js
// The numbers are the published fit and are kept exactly as in the source.
static float3 sensitivity(float opticalPath, float shift) {
    float phase = 2.0 * M_PI_F * opticalPath * 1.0e-9;
    float3 val = float3(5.4856e-13, 4.4201e-13, 5.2481e-13);
    float3 pos = float3(1.6810e+06, 1.7953e+06, 2.2084e+06);
    float3 var = float3(4.3278e+09, 9.3046e+09, 6.6121e+09);
    float3 xyz = val * sqrt(2.0 * M_PI_F * var) * cos(pos * phase + shift) * exp(-phase * phase * var);
    xyz.x += 9.7470e-14 * sqrt(2.0 * M_PI_F * 4.5282e+09) * cos(2.2399e+06 * phase + shift)
        * exp(-4.5282e+09 * phase * phase);
    xyz /= 1.0685e-7;
    // CIE XYZ to linear Rec. 709 (the sRGB primaries).
    float3x3 toRec709 = float3x3(float3(3.2404542, -0.9692660, 0.0556434),
                                 float3(-1.5371385, 1.8760108, -0.2040259),
                                 float3(-0.4985314, 0.0415560, 1.0572252));
    return toRec709 * xyz;
}

// Thin-film colour computed directly, without the table: the comparison variant in the reviewer
// panel. Schlick's approximation gives the reflectance of each surface; two interference orders
// are enough for a soap film.
static float3 analytic(float d, float cosine) {
    float sine2 = (1.0 - cosine * cosine) / (filmIndex * filmIndex);
    float cosineInside = sqrt(1.0 - sine2);
    float r0 = pow((filmIndex - 1.0) / (filmIndex + 1.0), 2.0);
    float r12 = r0 + (1.0 - r0) * pow(1.0 - cosine, 5.0);
    float t121 = 1.0 - r12;
    float r23 = r0 + (1.0 - r0) * pow(1.0 - cosineInside, 5.0);
    float opticalPath = 2.0 * filmIndex * d * cosineInside;
    float r123 = clamp(r12 * r23, 1.0e-5, 0.9999);
    float rs = t121 * t121 * r23 / (1.0 - r123);
    float average = r12 + rs;
    float3 intensity = float3(average);
    float cm = rs - t121;

    for (int m = 1; m <= 2; ++m) {
        cm *= sqrt(r123);
        intensity += cm * 2.0 * sensitivity(float(m) * opticalPath, float(m) * 2.0 * M_PI_F);
    }
    // Relative to the incoherent average, like the lookup table, then display encoded.
    return pow(max(intensity / average, 0.0), float3(1.0 / displayGamma));
}

// The film colour for a thickness and viewing angle. By default one texture read from the table
// that `ThinFilmTable.swift` builds at launch from the Airy formula and the CIE observer.
static half3 filmColor(float d, float cosine, Scene scene, texture2d<half> table) {
    if (scene.model > 0.5) {
        return half3(analytic(d, cosine));
    }
    constexpr sampler linear(address::clamp_to_edge, filter::linear);
    // Sample at texel centres, so the edges of the table are not blended with the border.
    float u = (d / maximumThickness) * ((tableWidth - 1.0) / tableWidth) + 0.5 / tableWidth;
    float v = saturate((cosine - tableFirstCosine) / (1.0 - tableFirstCosine)) * ((tableHeight - 1.0) / tableHeight)
        + 0.5 / tableHeight;
    return table.sample(linear, float2(u, v)).rgb;
}

// Pulls the physical hue towards the brand palette, walking it in the same interference order.
static half3 graded(half3 color, float d, device const half4 *palette, int count, float grade) {
    if (count < 1) return color;

    float position = fract(d / brandCycle) * float(count);
    int first = int(position) % count;
    int second = (first + 1) % count;
    half3 brand = mix(palette[first].rgb, palette[second].rgb, half(fract(position)));
    half lightness = max(max(color.r, color.g), color.b);
    return mix(color, brand * lightness, half(grade));
}

// MARK: - Reflections

// Signed distance to a rounded box. Inigo Quilez: https://iquilezles.org/articles/distfunctions2d/
static float roundedBox(float2 p, float2 halfSize, float radius) {
    float2 delta = abs(p) - halfSize + radius;
    return length(max(delta, 0.0)) + min(max(delta.x, delta.y), 0.0) - radius;
}

// Two soft boxes of an imagined photo studio, looked up in the direction the bubble reflects:
// a long key light at the top left, bent into a bean by the curved surface, and a small fill
// at the bottom right. Both drift with the tilt (`light`).
static float studio(float2 p, float2 light) {
    float2 key = p - keyCentre - light * keyTiltDrift;
    // Rotate and bend along the sphere into a bean shape.
    key = float2(key.x * keyCosine - key.y * keySine, key.x * keySine + key.y * keyCosine);
    key.y -= keyBend * key.x * key.x;
    float2 fill = p - fillCentre - light * fillTiltDrift;

    float keyShape = roundedBox(key, keyHalfSize, keyCorner);
    float fillShape = roundedBox(fill, fillHalfSize, fillCorner);

    return keyBrightness * (1.0 - smoothstep(-keySoftness.x, keySoftness.y, keyShape))
         + fillBrightness * (1.0 - smoothstep(-fillSoftness.x, fillSoftness.y, fillShape));
}

// Porter–Duff "over" for premultiplied colours.
static half4 over(half4 top, half4 bottom) {
    return top + bottom * (1.0h - top.a);
}

// MARK: - Popping

// The hole, its rainbow rim and the ring left behind, applied over the whole film.
static half4 popEffect(half4 result, Bubble bubble, float2 q, float distance, float edge, float coverage,
                       Scene scene, texture2d<half> table) {
    float travel = length(q - bubble.popOrigin);
    float sweep = bubble.popAge / popSweep;
    float hole = holeDiameters * sweep;
    float width = rimBaseWidth + rimGrowth * sqrt(saturate(sweep));

    result *= half(smoothstep(hole - edge, hole + edge, travel));
    // A thickness shock runs ahead of the rim and darkens the film a little.
    float shock = 1.0 - smoothstep(0.0, shockWidth, abs(travel - hole - width - shockGap));
    result.rgb *= 1.0h - half(shockDarkening * shock * coverage);

    float band = (1.0 - smoothstep(width * 0.5, width, abs(travel - hole))) * coverage
        * (1.0 - smoothstep(sweepEndStart, 1.0, sweep));
    // Past the far side the collected film is a ring that grows a little and fades.
    float fade = saturate((bubble.popAge - popSweep * popFadeStart) / popFade);
    float ring = (1.0 - smoothstep(ringInner, ringOuter, abs(distance - 1.0 - ringGrowth * fade)))
        * step(ringStart, fade) * (1.0 - fade);
    float strength = max(band, ring);

    if (strength > 0.0) {
        float angle = atan2(q.y - bubble.popOrigin.y, q.x - bubble.popOrigin.x);
        float rainbow = rainbowBase + rainbowPerRadius * travel + rainbowPerRadian * angle;
        float sweepThickness = fract(rainbow / rainbowCycle) * rainbowSpan + rainbowFloor;
        half3 tint = saturate(filmColor(sweepThickness, 1.0, scene, table) * popTintShare);
        half bandAlpha = half(strength) * popBandOpacity;
        result = over(half4(tint * bandAlpha, bandAlpha), result);
    }
    return result;
}

// MARK: - Shading

// Premultiplied colour of one bubble at a point.
static half4 shade(float2 position,
                   device const float *parameters,
                   device const float *field,
                   Scene scene,
                   device const half4 *palette,
                   int paletteCount,
                   texture2d<half> table) {
    Bubble bubble = load(parameters);
    float2 q = unstretch(bubble, position);
    bool isPopping = bubble.popAge >= 0.0;

    // Anti-aliasing: the outline fades over one point on each side.
    float distance = length(q);
    float edge = 1.0 / bubble.radius;
    float coverage = 1.0 - smoothstep(1.0 - edge, 1.0 + edge, distance);

    if (coverage <= 0.0 && !isPopping) return half4(0.0h);

    // Sphere impostor: z is the cosine of the viewing angle on the imagined sphere.
    float z = sqrt(max(0.0, 1.0 - min(distance * distance, 1.0)));
    float d = thickness(field, q, z, bubble.seed, scene.time, scene.quality);
    half3 color = graded(filmColor(d, z, scene, table), d, palette, paletteCount, scene.brandGrade);
    color = saturate(color * colorContrast + colorLift);

    // Fresnel: almost clear over the face, bright and saturated towards the rim.
    float rimShare = 1.0 - z;
    half alpha = half(faceOpacity + rimOpacity * rimShare * sqrt(rimShare));
    // Black film reflects nothing, so very thin patches are see-through.
    alpha *= half(smoothstep(blackFilmThickness, visibleFilmThickness, d));

    half rim = half(smoothstep(rimStart, rimPeak, distance) * (1.0 - smoothstep(rimPeak, 1.0, distance)));
    color = mix(color, color * (scene.isDark > 0.5 ? rimBrightening : rimDarkening), rim);
    alpha = max(alpha, rim * rimOpacityFloor);

    // The front wall mirrors the studio upright. On a sphere the reflected direction moves faster
    // than the surface point towards the rim; dividing by z² models that, clamped at the edge.
    float2 reflected = q * z / max(z * z, minimumFacing);
    half front = half(studio(reflected * studioScale, scene.light));
    color = mix(color, half3(1.0h), front);
    alpha = max(alpha, front * frontHighlightOpacity);

    // The back wall shows the studio again, point-mirrored and in its own film colour.
    if (scene.quality < 0.5) {
        half back = half(studio(-reflected * studioScale, scene.light)) * backHighlightStrength;
        if (back > 0.0h) {
            float backDepth = thickness(field, -q, z, bubble.seed + backWallSeedOffset, scene.time, 1.0);
            half3 backColor = saturate(filmColor(backDepth, z, scene, table) * backColorShare + backColorShare);
            color = mix(color, backColor, back);
            alpha = max(alpha, back);
        }
    }

    half4 result = half4(color * alpha, alpha) * half(coverage);

    if (isPopping) {
        result = popEffect(result, bubble, q, distance, edge, coverage, scene, table);
    }

    return result * half(bubble.opacity);
}

} // namespace film

// MARK: - Entry points

#define FILM_ARGUMENTS \
    device const float *bubbles, int floatCount, device const float *fields, int fieldCount, float time, float2 light, \
    float2 gravity, float quality, float model, float brandGrade, float isDark, device const half4 *palette, \
    int paletteCount, texture2d<half> table

// Strategy S3: the red channel of the layer colour carries the bubble index, so each pixel does a
// constant amount of work. Strategy S2 reuses it with a single bubble per layer.
[[ stitchable ]] half4 bubbleFilmIndexed(float2 position, half4 color, FILM_ARGUMENTS) {
    if (color.a == 0.0h) return half4(0.0h);

    int last = floatCount / film::stride - 1;
    int index = clamp(int(floor(float(color.r) * float(film::capacity))), 0, last);
    film::Scene scene = { time, light, gravity, quality, model, brandGrade, isDark };

    device const float *field = fields + index * film::fieldSize * film::fieldSize;
    return film::shade(position, bubbles + index * film::stride, field, scene, palette, paletteCount, table);
}

// Strategy S1: every covered pixel searches for its bubble. Kept for the comparison.
[[ stitchable ]] half4 bubbleFilmLoop(float2 position, half4 color, FILM_ARGUMENTS) {
    if (color.a == 0.0h) return half4(0.0h);

    int count = floatCount / film::stride;
    int found = -1;

    for (int index = 0; index < count; ++index) {
        film::Bubble bubble = film::load(bubbles + index * film::stride);
        float2 offset = film::unstretch(bubble, position) * bubble.radius;
        bool isPopping = bubble.popAge >= 0.0;
        float reach = isPopping ? bubble.radius * film::popReach : bubble.radius + film::edgeMargin;

        if (dot(offset, offset) <= reach * reach) {
            found = index;
            // A whole bubble wins over the ring of a popping neighbour.
            if (!isPopping) break;
        }
    }

    if (found < 0) return half4(0.0h);

    film::Scene scene = { time, light, gravity, quality, model, brandGrade, isDark };

    device const float *field = fields + found * film::fieldSize * film::fieldSize;
    return film::shade(position, bubbles + found * film::stride, field, scene, palette, paletteCount, table);
}
