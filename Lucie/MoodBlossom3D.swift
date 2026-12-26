import SwiftUI
import RealityKit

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

            // Camera looking down -z at the blossom.
            let camera = Entity()
            camera.components.set(PerspectiveCameraComponent())
            camera.position = [0, 0, 3.4]
            content.add(camera)

            // Key light from the upper left, soft fill from the lower right.
            let key = DirectionalLight()
            key.light.intensity = 2800
            key.look(at: .zero, from: [-1.5, 2, 2.5], relativeTo: nil)
            content.add(key)

            let fill = PointLight()
            fill.light.intensity = 9000
            fill.light.attenuationRadius = 10
            fill.position = [1.8, -1.4, 2]
            content.add(fill)

            // Frontal spin in the screen plane (like the 2D blossom), with only
            // a slight wobble so the light still catches the depth.
            let clock = Clock()
            _ = content.subscribe(to: SceneEvents.Update.self) { event in
                clock.time += Float(event.deltaTime)
                let t = clock.time
                let spin = simd_quatf(angle: t * 0.25, axis: [0, 0, 1])
                let tiltY = simd_quatf(angle: sin(t * 0.6) * 0.08, axis: [0, 1, 0])
                let tiltX = simd_quatf(angle: cos(t * 0.45) * 0.06, axis: [1, 0, 0])
                blossom.orientation = tiltY * tiltX * spin
            }
        } update: { content in
            for case let blossom as BlossomEntity in content.entities {
                blossom.apply(valence: valence)
            }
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

        let material = MoodBlossomGeometry.material(valence: newValue)
        if var model = components[ModelComponent.self] {
            model.materials = [material]
            components.set(model)
        } else {
            components.set(ModelComponent(mesh: geometry.resource, materials: [material]))
        }
    }
}

// MARK: - Mesh generation

/// A fixed-topology grid mesh whose vertices are rewritten in place when the
/// valence changes. Indices are written once at creation.
final class MoodBlossomGeometry {
    /// Angular resolution around the outline. A multiple of 20 and 12 so
    /// every star tip/notch and petal peak lands exactly on a vertex.
    static let segments = 240
    /// Rings from the front pole to the back pole.
    static let rings = 48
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

    static func material(valence: Double) -> PhysicallyBasedMaterial {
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
