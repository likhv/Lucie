#include <metal_stdlib>

using namespace metal;

// MARK: - Helpers

/// Cheap hash in [0, 1) for a 3D point (used for film grain).
static float hash31(float3 p)
{
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

/// Outline radius at angle `theta`, normalized so the outermost point is 1:
/// soft cosine petals for pleasant moods, a straight-sided star for
/// unpleasant ones, a plain circle at neutral.
static float blossomRadius(float theta, float valence)
{
    float distance = abs(valence - 0.5) * 2.0;
    bool isPleasant = valence >= 0.5;
    float petals = isPleasant ? 6.0 : 10.0;
    float amplitude = distance * (isPleasant ? 0.16 : 0.22);
    float radius = 1.0 / (1.0 + amplitude);

    if (isPleasant) {
        return radius * (1.0 + amplitude * cos(petals * theta));
    }

    // Straight-sided star: interpolate along the chord between tip and notch.
    const float tau = 6.2831853;
    float angle = theta - tau * floor(theta / tau);
    float segment = M_PI_F / petals;
    float index = floor(angle / segment);
    float a0 = index * segment;
    float a1 = a0 + segment;
    bool isTipFirst = fmod(index, 2.0) < 0.5;
    float outer = radius * (1.0 + amplitude);
    float inner = radius * (1.0 - amplitude);
    float r0 = isTipFirst ? outer : inner;
    float r1 = isTipFirst ? inner : outer;
    float line = r0 * r1 * sin(segment) / (r0 * sin(angle - a0) + r1 * sin(a1 - angle));
    return radius * (1.0 - distance) + line * distance;
}

/// Half-thickness of the imagined pillow, relative to its radius.
constant float kDepth = 0.42;

/// Height of the inflated pillow at point `q` (shape space, radius ≈ 1):
/// the same surface as the old 3D mesh, z = d · √(1 − ρ²), where ρ is the
/// point's distance from the center relative to the outline at that angle.
static float pillowHeight(float2 q, float valence)
{
    float rho = length(q) / blossomRadius(atan2(q.y, q.x), valence);
    return kDepth * sqrt(max(0.0, 1.0 - rho * rho));
}

static float2 rotate(float2 p, float angle)
{
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// MARK: - Shader

/// The mood blossom drawn entirely in 2D, faking the inflated 3D look.
///
/// For every pixel it works out where the pillow surface would be and which
/// way it faces (from the height's slope), then colors it with a gradient
/// that runs along a tilted direction and slides over time, so the form
/// shows through color alone. Spin and wobble are applied in the shader too.
///
/// Arguments: view size, time (s), valence (0…1), and the mood's three
/// gradient colors (cool top, pale middle, warm bottom).
[[ stitchable ]]
half4 moodBlossom(float2 position, half4 sourceColor,
                  float2 size, float time, float valence,
                  float3 top, float3 mid, float3 bottom)
{
    // Shape space: centered, y up, outline radius ≈ 1 filling ~96% of the view.
    float scale = min(size.x, size.y) * 0.48;
    float2 p = (position - size * 0.5) / scale;
    p.y = -p.y;

    // Slow spin in the screen plane (like the old 3D model).
    float spin = time * 0.25;
    float2 q = rotate(p, -spin);

    float theta = atan2(q.y, q.x);
    float r = blossomRadius(theta, valence);
    float rho = length(q) / r;

    // Anti-aliased edge: ~1 pixel wide.
    float pixel = 1.0 / scale;
    float alpha = saturate(((1.0 - rho) * r) / pixel + 0.5);
    if (alpha <= 0.0) {
        return half4(0.0);
    }

    // Surface normal from the slope of the pillow (finite differences in
    // screen space, so it already includes the spin).
    float e = 1.5 * pixel;
    float h  = pillowHeight(q, valence);
    float hx = pillowHeight(rotate(p + float2(e, 0.0), -spin), valence);
    float hy = pillowHeight(rotate(p + float2(0.0, e), -spin), valence);
    float3 n = normalize(float3(-(hx - h) / e, -(hy - h) / e, 1.0));

    // Gentle wobble: tilt the surface a little over time (~15°), so the
    // colors roll across the form like the 3D model's tilt did.
    float tiltY = sin(time * 0.6) * 0.26;
    float tiltX = cos(time * 0.45) * 0.2;
    n.xz = rotate(n.xz, tiltY);
    n.yz = rotate(n.yz, tiltX);

    float3 point = float3(p, h);

    // Gradient direction: up, tilted right and angled into the surface
    // toward the viewer, swaying gently.
    float energy = abs(valence - 0.5) * 2.0;
    float sway = sin(time * 0.25) * 0.3;
    float3 axis = normalize(float3(0.45 + sway, 1.0, 0.7));
    float speed = 0.035 + 0.05 * energy;   // cycles per second

    // Color by which way the surface faces relative to the tilted direction,
    // plus a little position so flatter areas still flow.
    float s = dot(n, axis) * 0.4 + dot(point, axis) * 0.12 - time * speed;

    // Seamless cycle bottom → mid → top with very soft raised-cosine blends.
    const float tau = 6.2831853;
    float3 w = 0.5 + 0.5 * cos(tau * (s - float3(0.0, 1.0, 2.0) / 3.0));
    w = w * w;
    float3 color = (bottom * w.x + mid * w.y + top * w.z) / (w.x + w.y + w.z);

    // Adaptive saturation: pale parts get a strong push, colorful parts a light one.
    float chroma = max(color.r, max(color.g, color.b)) - min(color.r, min(color.g, color.b));
    float saturation = mix(2.6, 1.3, smoothstep(0.05, 0.35, chroma));
    float luma = dot(color, float3(0.2126, 0.7152, 0.0722));
    color = mix(float3(luma), color, saturation);

    // Subtle animated film grain.
    float grain = hash31(float3(position, floor(time * 24.0)));
    color += (grain - 0.5) * 0.025;

    color = saturate(color);
    return half4(half3(color * alpha), half(alpha));
}
