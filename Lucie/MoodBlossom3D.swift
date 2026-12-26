import SwiftUI
import RealityKit
import Metal

/// A 3D, "inflated" version of `MoodBlossom`: the same outline (soft petals
/// for pleasant moods, a straight-sided star for unpleasant ones) puffed up
/// into a pillow-like solid and rendered with RealityKit.
struct MoodBlossom3DView: View {
    /// 0 = very unpleasant, 0.5 = neutral, 1 = very pleasant.
    var valence: Double

    var body: some View {
        RealityView { content in
            content.camera = .virtual

            let blossom = BlossomEntity()
            blossom.apply(valence: valence)
            content.add(blossom)

            // Camera looking down -z at the blossom: a narrow 20° field of
            // view from far away flattens the perspective (close to an
            // orthographic look). At this distance the outline (radius 1)
            // fills ~90% of a square frame: 1 / (tan(10°) · 0.9) ≈ 6.3.
            let camera = Entity()
            camera.components.set(PerspectiveCameraComponent(near: 1, far: 20, fieldOfViewInDegrees: 20))
            camera.position = [0, 0, 6.3]
            content.add(camera)

            // No lights: the material is unlit and colors itself in the shader.

            // Frontal spin in the screen plane (like the 2D blossom), with a
            // visible wobble (~15°) so the sides and thickness come into view.
            let clock = Clock()
            _ = content.subscribe(to: SceneEvents.Update.self) { event in
                clock.time += Float(event.deltaTime)
                let t = clock.time
                let spin = simd_quatf(angle: t * 0.25, axis: [0, 0, 1])
                let tiltY = simd_quatf(angle: sin(t * 0.6) * 0.26, axis: [0, 1, 0])
                let tiltX = simd_quatf(angle: cos(t * 0.45) * 0.2, axis: [1, 0, 0])
                blossom.orientation = tiltY * tiltX * spin
            }
        } update: { content in
            for case let blossom as BlossomEntity in content.entities {
                blossom.apply(valence: valence)
            }
        } placeholder: {
            // Replaces RealityView's default loading indicator: show nothing
            // while the scene is set up.
            Color.clear
        }
    }

    /// Mutable time accumulator captured by the update subscription.
    private final class Clock {
        var time: Float = 0
    }
}

/// Owns one reusable `MoodBlossomGeometry` and only touches it when the
/// valence actually changes.
private final class BlossomEntity: Entity {
    private var geometry: MoodBlossomGeometry?
    private var material: (any RealityKit.Material)?
    private var valence: Double?

    func apply(valence newValue: Double) {
        guard newValue != valence else { return }
        valence = newValue

        if geometry == nil {
            geometry = try? MoodBlossomGeometry()
        }
        guard let geometry else { return }

        // Rewrites the vertex buffer in place; the GPU resource is reused.
        geometry.update(valence: newValue)

        // Reuse the same material and only change its parameters. Building a
        // fresh `CustomMaterial` each time makes RealityKit re-prepare it,
        // which shows up as the solid blinking out for a frame or two.
        let updated = MoodBlossomGeometry.material(valence: newValue, reusing: material)
        material = updated

        if var model = components[ModelComponent.self] {
            model.materials = [updated]
            components.set(model)
        } else {
            components.set(ModelComponent(mesh: geometry.resource, materials: [updated]))
        }
    }
}

// MARK: - Mesh generation

/// A fixed-topology grid mesh whose vertices are rewritten in place when the
/// valence changes. Indices are written once at creation.
final class MoodBlossomGeometry {
    /// Angular resolution around the outline. A multiple of 20 and 12 so
    /// every star tip/notch and petal peak lands exactly on a vertex.
    static let segments = 120
    /// Rings from the front pole to the back pole.
    static let rings = 32
    /// Half-thickness of the solid relative to its radius.
    static let depth: Float = 0.42

    private struct Vertex {
        var position: SIMD3<Float>
        var normal: SIMD3<Float>
    }

    let resource: MeshResource
    private let mesh: LowLevelMesh

    // Trig tables, computed once.
    private let cosTheta: [Float]
    private let sinTheta: [Float]
    private let cosPhi: [Float]
    private let sinPhi: [Float]

    private static var columns: Int { segments + 1 }   // duplicated seam column
    private static var rows: Int { rings + 1 }

    init() throws {
        let thetas = (0..<Self.columns).map { 2 * Float.pi * Float($0) / Float(Self.segments) }
        let phis = (0..<Self.rows).map { Float.pi * Float($0) / Float(Self.rings) }
        cosTheta = thetas.map(cos)
        sinTheta = thetas.map(sin)
        cosPhi = phis.map(cos)
        sinPhi = phis.map(sin)

        let indexCount = Self.segments * Self.rings * 6
        var descriptor = LowLevelMesh.Descriptor()
        descriptor.vertexAttributes = [
            .init(semantic: .position, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.position) ?? 0),
            .init(semantic: .normal, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.normal) ?? 16)
        ]
        descriptor.vertexLayouts = [.init(bufferIndex: 0, bufferStride: MemoryLayout<Vertex>.stride)]
        descriptor.indexType = .uint32
        descriptor.vertexCapacity = Self.columns * Self.rows
        descriptor.indexCapacity = indexCount

        let mesh = try LowLevelMesh(descriptor: descriptor)

        mesh.withUnsafeMutableIndices { raw in
            let indices = raw.bindMemory(to: UInt32.self)
            var k = 0
            for j in 0..<Self.rings {
                for i in 0..<Self.segments {
                    let a = UInt32(j * Self.columns + i)
                    let b = a + 1
                    let c = a + UInt32(Self.columns)
                    let d = c + 1
                    // Counter-clockwise when viewed from outside.
                    indices[k] = a; indices[k + 1] = c; indices[k + 2] = b
                    indices[k + 3] = b; indices[k + 4] = c; indices[k + 5] = d
                    k += 6
                }
            }
        }

        // The outline never exceeds radius 1, so these bounds hold for every valence.
        let bounds = BoundingBox(min: [-1, -1, -Self.depth], max: [1, 1, Self.depth])
        mesh.parts.replaceAll([LowLevelMesh.Part(indexCount: indexCount, topology: .triangle, bounds: bounds)])

        self.mesh = mesh
        self.resource = try MeshResource(from: mesh)
    }

    /// Rewrites positions and normals for `valence`.
    ///
    /// Surface: p(θ, φ) = (r·sinφ·cosθ, r·sinφ·sinθ, d·cosφ).
    /// Its outward normal ∂p/∂φ × ∂p/∂θ (divided by sinφ) has the closed form
    /// (d·sinφ·(r′·sinθ + r·cosθ), d·sinφ·(r·sinθ − r′·cosθ), r²·cosφ),
    /// which also gives the correct ±z at the poles.
    func update(valence: Double) {
        let columns = Self.columns
        let rows = Self.rows
        let depth = Self.depth

        // The outline and its slope depend only on θ: compute once per column.
        let step = 2 * Float.pi / Float(Self.segments)
        let epsilon = step * 0.25
        var radii = [Float](repeating: 0, count: columns)
        var slopes = [Float](repeating: 0, count: columns)
        for i in 0..<columns {
            let theta = Float(i) * step
            radii[i] = Self.radius(theta: theta, valence: valence)
            slopes[i] = (Self.radius(theta: theta + epsilon, valence: valence)
                         - Self.radius(theta: theta - epsilon, valence: valence)) / (2 * epsilon)
        }

        mesh.withUnsafeMutableBytes(bufferIndex: 0) { raw in
            let vertices = raw.bindMemory(to: Vertex.self)
            var k = 0
            for j in 0..<rows {
                let sp = sinPhi[j]
                let cp = cosPhi[j]
                for i in 0..<columns {
                    let r = radii[i]
                    let dr = slopes[i]
                    let ct = cosTheta[i]
                    let st = sinTheta[i]
                    let position = SIMD3<Float>(r * sp * ct, r * sp * st, depth * cp)
                    let normal = SIMD3<Float>(depth * sp * (dr * st + r * ct),
                                              depth * sp * (r * st - dr * ct),
                                              r * r * cp)
                    vertices[k] = Vertex(position: position, normal: simd_normalize(normal))
                    k += 1
                }
            }
        }
    }

    /// The glowing gradient material (Metal surface shader in
    /// `MoodBlossomShader.metal`), falling back to plain PBR if the shader
    /// can't be loaded.
    /// Pass the previously returned material as `existing` to update its
    /// parameters instead of creating a new one.
    static func material(valence: Double, reusing existing: (any RealityKit.Material)? = nil) -> any RealityKit.Material {
        let glow = MoodGlowPalette.colors(for: valence)

        var custom: CustomMaterial?
        if let existing = existing as? CustomMaterial {
            custom = existing
        } else if let shader = glowShader {
            custom = try? CustomMaterial(surfaceShader: shader, lightingModel: .unlit)
        }
        guard var material = custom else {
            return fallbackMaterial(valence: valence)
        }

        // Stronger moods (either direction) make the surface flow faster.
        let energy = Float(abs(valence - 0.5) * 2)
        material.baseColor = .init(tint: glow.top)
        material.emissiveColor = .init(color: glow.mid)
        material.custom.value = SIMD4(glow.bottom, energy)
        return material
    }

    /// Loads the Metal library and shader and builds a material ahead of
    /// time (this also spins up RealityKit, ~0.7s on first touch), so the
    /// first blossom on screen doesn't pay for it. Safe to call off the main
    /// thread; call once at app launch.
    nonisolated static func prewarm() {
        guard let shader = glowShader else { return }
        _ = try? CustomMaterial(surfaceShader: shader, lightingModel: .unlit)
    }

    /// Loaded once; creating materials afterwards is cheap.
    nonisolated private static let glowShader: CustomMaterial.SurfaceShader? = {
        guard let library = MTLCreateSystemDefaultDevice()?.makeDefaultLibrary() else { return nil }
        return CustomMaterial.SurfaceShader(named: "moodBlossomSurface", in: library)
    }()

    private static func fallbackMaterial(valence: Double) -> PhysicallyBasedMaterial {
        let color = UIColor(MoodBlossom.color(for: valence))
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = 0.0
        material.roughness = 0.4
        material.clearcoat = 1.0
        material.clearcoatRoughness = 0.15
        material.emissiveColor = .init(color: color)
        material.emissiveIntensity = 0.12
        return material
    }

    /// Outline radius at angle `theta`, normalized so the outermost point is 1.
    /// Same math as the 2D `BlossomShape`.
    static func radius(theta: Float, valence: Double) -> Float {
        let distance = Float(abs(valence - 0.5) * 2)
        let isPleasant = valence >= 0.5
        let petals: Float = isPleasant ? 6 : 10
        let amplitude = distance * (isPleasant ? 0.16 : 0.22)
        let radius = 1 / (1 + amplitude)

        if isPleasant {
            return radius * (1 + amplitude * cos(petals * theta))
        }

        // Straight-sided star: interpolate along the chord between tip and notch.
        let wrapped = theta.truncatingRemainder(dividingBy: 2 * .pi)
        let angle = wrapped < 0 ? wrapped + 2 * .pi : wrapped
        let segment = Float.pi / petals
        let index = (angle / segment).rounded(.down)
        let a0 = index * segment
        let a1 = a0 + segment
        let isTipFirst = Int(index) % 2 == 0
        let outer = radius * (1 + amplitude)
        let inner = radius * (1 - amplitude)
        let r0 = isTipFirst ? outer : inner
        let r1 = isTipFirst ? inner : outer
        let line = r0 * r1 * sin(segment) / (r0 * sin(angle - a0) + r1 * sin(a1 - angle))
        return radius * (1 - distance) + line * distance
    }
}

// MARK: - Glow palette

/// Three-tone glowing gradients for the 3D blossom (cool top, pale glowing
/// band, warm bottom), following the same mood progression as
/// `MoodBlossom.color(for:)`:
/// violet (unpleasant) → blue (neutral) → aqua → amber → sunset (pleasant).
enum MoodGlowPalette {
    private typealias Stop = (top: SIMD3<Float>, mid: SIMD3<Float>, bottom: SIMD3<Float>)

    /// Built from the app's pastel mood scale (`MoodBlossom.color(for:)`):
    /// `top` is a slightly richer take on the pastel, `mid` a lighter but
    /// still clearly tinted version of it (never near-white), and `bottom`
    /// a gentle neighboring hue for soft variety.
    private static let stops: [Stop] = [
        ([0.70, 0.58, 0.98], [0.85, 0.76, 1.00], [0.90, 0.74, 0.98]), // #BFA3FF lavender
        ([0.62, 0.64, 0.98], [0.80, 0.81, 1.00], [0.80, 0.70, 1.00]), // #B0B5FF periwinkle
        ([0.60, 0.71, 0.98], [0.78, 0.86, 1.00], [0.74, 0.72, 1.00]), // #ABC4FF
        ([0.58, 0.76, 0.98], [0.76, 0.88, 1.00], [0.76, 0.78, 1.00]), // #A9D3FF accent (neutral)
        ([0.55, 0.83, 0.91], [0.76, 0.95, 0.96], [0.72, 0.85, 1.00]), // #A3E3F0 aqua
        ([1.00, 0.82, 0.55], [1.00, 0.93, 0.74], [1.00, 0.78, 0.66]), // #FFE3A3 butter
        ([1.00, 0.70, 0.57], [1.00, 0.85, 0.76], [1.00, 0.78, 0.80]), // #FFC2A3 peach
    ]

    /// UIColor versions, for the material's color properties and SwiftUI.
    static func colors(for valence: Double) -> (top: UIColor, mid: UIColor, bottom: SIMD3<Float>) {
        let stop = interpolated(valence)
        return (uiColor(stop.top), uiColor(stop.mid), stop.bottom)
    }

    private static func interpolated(_ valence: Double) -> Stop {
        let position = Float(min(max(valence, 0), 1)) * Float(stops.count - 1)
        let lower = min(Int(position), stops.count - 2)
        let t = SIMD3<Float>(repeating: position - Float(lower))
        let a = stops[lower], b = stops[lower + 1]
        return (simd_mix(a.top, b.top, t), simd_mix(a.mid, b.mid, t), simd_mix(a.bottom, b.bottom, t))
    }

    private static func uiColor(_ rgb: SIMD3<Float>) -> UIColor {
        UIColor(red: CGFloat(rgb.x), green: CGFloat(rgb.y), blue: CGFloat(rgb.z), alpha: 1)
    }
}

// MARK: - Preview

private struct MoodBlossom3DPreview: View {
    @State private var valence = 0.8

    var body: some View {
        VStack(spacing: 24) {
            MoodBlossom3DView(valence: valence)
                .frame(height: 360)

            VStack(spacing: 8) {
                Slider(value: $valence, in: 0...1)
                HStack {
                    Text("Unpleasant")
                    Spacer()
                    Text(valence, format: .number.precision(.fractionLength(2)))
                        .monospacedDigit()
                    Spacer()
                    Text("Pleasant")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.07))
    }
}

#Preview("Interactive") {
    MoodBlossom3DPreview()
        .preferredColorScheme(.dark)
}

#Preview("Valences") {
    VStack(spacing: 0) {
        ForEach([0.0, 0.5, 1.0], id: \.self) { valence in
            MoodBlossom3DView(valence: valence)
        }
    }
    .background(Color(white: 0.07))
    .preferredColorScheme(.dark)
}

#Preview("Mood Widget") {
    // Shown the way the composer presents it: in its glass, at the bottom.
    MoodCheckInWidget(onClose: {})
        .glassEffect(.regular, in: .rect(cornerRadius: 40))
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}

#Preview("Brain") {
    NavigationStack {
        BrainView()
    }
    .preferredColorScheme(.dark)
}
