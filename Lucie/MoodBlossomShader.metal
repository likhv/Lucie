#include <metal_stdlib>
#include <RealityKit/RealityKit.h>

using namespace metal;

/// Cheap hash in [0, 1) for a 3D point (used for film grain).
static float hash31(float3 p)
{
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

/// Volumetric gradient for the 3D mood blossom (unlit).
///
/// The gradient lives in the solid's own 3D space: color depends on how far
/// a point is along a tilted axis that also points into depth, so the
/// bulging front and the thinner edges sit at different places in the
/// gradient. Over time the gradient slides along that axis, so color bands
/// travel diagonally through the volume and loop seamlessly.
///
/// Inputs from `CustomMaterial`:
///   - base color tint  → top color (cool)
///   - emissive color   → middle color (pale glow)
///   - custom.value.rgb → bottom color (warm)
///   - custom.value.w   → energy in [0, 1]; speeds up the travel
[[visible]]
void moodBlossomSurface(realitykit::surface_parameters params)
{
    float3 top = float3(params.material_constants().base_color_tint());
    float3 mid = float3(params.material_constants().emissive_color());
    float4 custom = params.uniforms().custom_parameter();
    float3 bottom = custom.rgb;
    float energy = saturate(custom.w);
    float time = params.uniforms().time();

    // Gradient direction: up, tilted right and angled into the surface
    // toward the viewer. It sways gently so the bands drift across the form.
    float sway = sin(time * 0.25) * 0.3;
    float3 axis = normalize(float3(0.45 + sway, 1.0, 0.7));
    float speed = 0.035 + 0.05 * energy;   // cycles per second

    float3 p = params.geometry().model_position();
    float3 n = normalize(params.geometry().normal());

    // No lighting at all: color is picked by which way the surface faces
    // relative to the tilted direction (plus a little position so flat-ish
    // areas still flow). Every curve, petal and edge turns the surface, so
    // it lands on a different part of the gradient and the form shows up
    // purely through color.
    float s = dot(n, axis) * 0.4 + dot(p, axis) * 0.12 - time * speed;

    // Seamless cycle bottom → mid → top with very soft blends: each color's
    // weight is a raised cosine offset by a third of the cycle, so there are
    // no visible band edges — the colors just melt into each other.
    const float tau = 6.2831853;
    float3 w = 0.5 + 0.5 * cos(tau * (s - float3(0.0, 1.0, 2.0) / 3.0));
    w = w * w;   // a touch more presence per color without hard edges
    float3 color = (bottom * w.x + mid * w.y + top * w.z) / (w.x + w.y + w.z);

    // Adaptive saturation: pale, washed-out parts of the gradient get a
    // strong push away from gray, already-colorful parts only a light one,
    // so the solid never fades to near-white mid-cycle.
    float chroma = max(color.r, max(color.g, color.b)) - min(color.r, min(color.g, color.b));
    float saturation = mix(2.6, 1.3, smoothstep(0.05, 0.35, chroma));
    float luma = dot(color, float3(0.2126, 0.7152, 0.0722));
    color = mix(float3(luma), color, saturation);

    // Subtle animated film grain.
    float grain = hash31(p * 420.0 + floor(time * 24.0));
    color += (grain - 0.5) * 0.025;

    // `.unlit` only renders the emissive output.
    params.surface().set_emissive_color(half3(saturate(color)));
}
