import SwiftUI
import SceneKit
import Metal

#if os(macOS)
private typealias TableColor = NSColor
#else
private typealias TableColor = UIColor
#endif

/// Screen-space projection of the two long edges of the felt. Express positions
/// in the full window, including the safe areas around the controls.
struct TableFootprint {
    let size: CGSize

    func feltInset(atY y: CGFloat) -> CGFloat {
        let aspect = size.width / max(1, size.height)
        let wide = min(1, max(0, (aspect - 0.78) / 0.78))
        let far = 0.10 + 0.085 * wide
        let near = 0.015 + 0.045 * wide
        return size.width * (far + (near - far) * y / max(1, size.height))
    }

    var railWidth: CGFloat { min(32, max(8, size.width * 0.024)) }
}

/// The camera and its inverse use the same felt plane. Screen-space rack anchors
/// consequently remain aligned with their adjacent SwiftUI melds on rotation.
private struct TableCamera {
    let size: CGSize
    let sine: CGFloat = 0.8
    let cosine: CGFloat = 0.6
    let distance: CGFloat
    let focal: CGFloat
    let offset: CGFloat
    let feltHalfWidth: CGFloat

    init(size: CGSize) {
        self.size = size
        // The physical ends of the cabinet lie above and below the photograph.
        // Solve the lens from the two desired widths of the same rectangular bed.
        let outline = TableFootprint(size: size)
        let crop: CGFloat = 0.14
        let farSpan = 1 - 2 * outline.feltInset(atY: -crop * size.height) / size.width
        let nearSpan = 1 - 2 * outline.feltInset(atY: (1 + crop) * size.height) / size.width
        distance = cosine * (nearSpan + farSpan) / (nearSpan - farSpan)
        let farY = 1 + 2 * crop, nearY = farY
        focal = (farY * (distance + cosine) + nearY * (distance - cosine)) / (2 * sine)
        offset = farY * (distance + cosine) / focal - sine
        feltHalfWidth = farSpan * size.width / size.height * (distance + cosine) / focal
    }

    func point(onFelt screen: CGPoint) -> SIMD3<Float> {
        let ndcY = 1 - 2 * screen.y / size.height
        let z = (focal * offset - ndcY * distance) / (focal * sine - ndcY * cosine)
        let x = (screen.x / size.width * 2 - 1) * (size.width / size.height)
            * (distance - z * cosine) / focal
        return SIMD3(Float(x), 0, Float(z))
    }

    func worldUnitsPerPoint(at point: SIMD3<Float>) -> CGFloat {
        2 * (distance - CGFloat(point.z) * cosine) / (size.height * focal)
    }

    func configure(_ node: SCNNode) {
        let camera = SCNCamera()
        camera.projectionDirection = .vertical
        camera.fieldOfView = 2 * atan(1 / focal) * 180 / .pi
        camera.zNear = max(0.05, Double(distance - 2))
        camera.zFar = Double(distance + 5)
        node.camera = camera
        let target = SIMD3<Float>(0, Float(-offset * cosine), Float(offset * sine))
        node.simdPosition = target + SIMD3(0, Float(distance * sine), Float(distance * cosine))
        node.simdLook(at: target)
    }
}

/// Dimensions of a player's concealed tiles and public melds along a single rail.
struct TableRack {
    let seat: Int
    let concealedCount: Int
    let length: CGFloat
    let depth: CGFloat
    let gap: CGFloat
    let pitch: CGFloat
    let publicWidth: CGFloat
    let angle: Double
    let center: CGPoint
    let concealedCenter: CGPoint

    init(layout: TableLayout, seat: Int, concealedCount: Int, meldSizes: [Int]) {
        self.seat = seat
        self.concealedCount = concealedCount
        let side = seat == 1 || seat == 3
        length = side ? layout.sideRackLength : layout.northRackLength
        depth = side ? layout.sideRackDepth : layout.northRackDepth
        gap = max(1.4, depth * 0.12)
        let publicCount = meldSizes.reduce(0, +)
        let slots = max(concealedCount == 0 ? 1 : 14, concealedCount + publicCount)
        pitch = max(0, length - gap * CGFloat(meldSizes.count)) / CGFloat(slots)
        publicWidth = min(depth / 1.38, pitch)
        // Side racks converge toward the far edge of the felt.
        let slant = layout.rackSlant * 180 / .pi
        angle = seat == 3 ? -90 + slant : (seat == 1 ? 90 - slant : 0)
        center = layout.rackCenter(seat)
        let shift = -(CGFloat(publicCount) * publicWidth + gap * CGFloat(meldSizes.count)) / 2
        let radians = angle * .pi / 180
        concealedCenter = CGPoint(x: center.x + cos(radians) * shift,
                                  y: center.y + sin(radians) * shift)
    }
}

private enum Marquetry {
    static func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> TableColor {
        TableColor(red: red, green: green, blue: blue, alpha: 1)
    }

    static func finish(_ diffuse: Any, gloss: CGFloat = 0.18, shine: CGFloat = 0.42) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = diffuse
        material.specular.contents = color(gloss, gloss * 0.97, gloss * 0.90)
        material.shininess = shine
        return material
    }

    /// Periodic grain, pore and silk fibres are generated once per process.
    static let wood = texture(wood: true)
    static let felt = texture(wood: false)
    static let clothNap: CGImage = {
        let n = 96
        var pixels = [UInt8]()
        pixels.reserveCapacity(n * n * 4)
        for y in 0..<n {
            for x in 0..<n {
                let u = (Double(x) / Double(n - 1) - 0.36) / 0.72
                let v = (Double(y) / Double(n - 1) - 0.55) / 0.82
                let tone = UInt8(130 + 122 * exp(-1.70 * (u * u + v * v)))
                pixels.append(contentsOf: [tone, tone, tone, 255])
            }
        }
        let data = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }()

    private static func texture(wood: Bool) -> CGImage {
        let n = 256
        var bytes = [UInt8](repeating: 255, count: n * n * 4)
        var seed: UInt32 = 0xA71C
        for y in 0..<n {
            let v = Double(y) / Double(n) * 2 * Double.pi
            for x in 0..<n {
                seed = seed &* 1664525 &+ 1013904223
                let noise = Double(seed >> 24) / 255 - 0.5
                let u = Double(x) / Double(n) * 2 * Double.pi
                let i = (y * n + x) * 4
                let base: (Double, Double, Double)
                let tone: Double
                if wood {
                    let grain = v * 15 + 2 * sin(u + 0.65 * sin(v)) + 1.2 * cos(2 * u - v)
                    tone = 0.95 + 0.10 * sin(grain) + 0.042 * sin(4 * grain) + noise * 0.05
                    base = (91, 51, 34)
                } else {
                    let weave = ((x + y) % 4 < 2 ? 1.0 : -1.0) * 0.020
                    tone = 1 + noise * 0.12 + weave + 0.025 * sin(u + v) * cos(2 * u - v)
                    base = (41, 118, 99)
                }
                bytes[i] = UInt8(base.0 * tone)
                bytes[i + 1] = UInt8(base.1 * tone)
                bytes[i + 2] = UInt8(base.2 * tone)
            }
        }
        let provider = CGDataProvider(data: Data(bytes) as CFData)!
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }
}

private struct RackState: Equatable {
    let count: Int
    let center: CGPoint
    let pitch: CGFloat
    let depth: CGFloat
    let angle: Double

    init(_ rack: TableRack) {
        count = rack.concealedCount
        center = rack.concealedCenter
        pitch = rack.pitch
        depth = rack.depth
        angle = rack.angle
    }
}

/// A static camera, bevelled solids and a single key light. Only changes of
/// geometry or tile count require a new frame.
final class TableWorkshop {
    let scene = SCNScene()
    let eye = SCNNode()
    private let cabinet = SCNNode()
    private let racks = SCNNode()
    private var viewport: CGSize = .zero
    private var playArea: CGRect = .zero
    private var rackState: [RackState] = []
    private let ebony = Marquetry.finish(Marquetry.color(0.12, 0.092, 0.069), gloss: 0.30)
    private let brass = Marquetry.finish(Marquetry.color(0.75, 0.58, 0.32), gloss: 0.82, shine: 0.65)
    private let ivory = Marquetry.finish(Marquetry.color(0.90, 0.85, 0.67), gloss: 0.48)
    private let jadeInlay = Marquetry.finish(Marquetry.color(0.16, 0.52, 0.38), gloss: 0.48)
    private let jade = Marquetry.finish(Marquetry.color(0.07, 0.40, 0.29), gloss: 0.59)
    private let enamel = Marquetry.finish(Marquetry.color(0.048, 0.135, 0.138), gloss: 0.48, shine: 0.72)
    private let wood = Marquetry.finish(Marquetry.wood, gloss: 0.31, shine: 0.58)
    private let floorWood = Marquetry.finish(Marquetry.wood, gloss: 0.06)
    private let cloth = Marquetry.finish(Marquetry.felt, gloss: 0.09, shine: 0.20)
    private let braid = Marquetry.finish(Marquetry.color(0.30, 0.43, 0.32), gloss: 0.20)

    init() {
        scene.background.contents = Marquetry.color(0.13, 0.080, 0.069)
        for node in [eye, cabinet, racks] { scene.rootNode.addChildNode(node) }
        for material in [wood, floorWood, cloth] {
            material.diffuse.wrapS = .repeat
            material.diffuse.wrapT = .repeat
            material.diffuse.mipFilter = .linear
        }
        floorWood.multiply.contents = Marquetry.color(0.53, 0.51, 0.55)
        cloth.multiply.contents = Marquetry.clothNap
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = Marquetry.color(0.82, 0.89, 0.94)
        ambient.intensity = 340
        let fill = SCNNode()
        fill.light = ambient
        scene.rootNode.addChildNode(fill)

        let key = SCNLight()
        key.type = .directional
        key.color = Marquetry.color(1.0, 0.95, 0.84)
        key.intensity = 850
        key.castsShadow = true
        key.shadowMode = .forward
        key.shadowMapSize = CGSize(width: 1024, height: 1024)
        key.shadowRadius = 2.8
        key.shadowSampleCount = 8
        key.shadowBias = 0.001
        key.shadowColor = TableColor(white: 0.02, alpha: 0.55)
        let source = SCNNode()
        source.light = key
        source.simdPosition = [-2.8, 4.6, -2.1]
        source.simdLook(at: .zero)
        scene.rootNode.addChildNode(source)

        let edge = SCNLight()
        edge.type = .directional
        edge.color = Marquetry.color(0.73, 0.90, 0.88)
        edge.intensity = 520
        let rim = SCNNode()
        rim.light = edge
        rim.simdPosition = [1.8, 2.4, 3.6]
        rim.simdLook(at: .zero)
        scene.rootNode.addChildNode(rim)
    }

    func update(size: CGSize, playArea: CGRect, hands: [TableRack]) {
        guard size.width > 4, size.height > 4, !playArea.isEmpty else { return }
        let camera = TableCamera(size: size)
        let nextRacks = hands.map(RackState.init)
        let resized = viewport != size || self.playArea != playArea
        guard resized || nextRacks != rackState else { return }
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        if resized {
            viewport = size
            self.playArea = playArea
            camera.configure(eye)
            cabinet.childNodes.forEach { $0.removeFromParentNode() }
            buildCabinet(camera)
        }
        rackState = nextRacks
        racks.childNodes.forEach { $0.removeFromParentNode() }
        for hand in hands where hand.concealedCount > 0 {
            buildHand(hand, camera: camera)
        }
        SCNTransaction.commit()
    }

    private func buildCabinet(_ camera: TableCamera) {
        let unitAtCenter = camera.worldUnitsPerPoint(at: .zero)
        let rail = TableFootprint(size: viewport).railWidth * unitAtCenter
        let halfWidth = camera.feltHalfWidth + rail
        let width = 2 * halfWidth
        let depth: CGFloat = 2
        let widthUnit = min(width, depth)
        let skirt = min(0.155, widthUnit * 0.10)
        wood.diffuse.contentsTransform = SCNMatrix4MakeScale(SCNFloat(width / 1.2), 1.4, 1)
        cloth.diffuse.contentsTransform = SCNMatrix4MakeScale(SCNFloat(width / 0.64), 3.125, 1)
        floorWood.diffuse.contentsTransform = SCNMatrix4MakeScale(SCNFloat(width * 1.1), 1.7, 1)
        let floor = box(width: width * 3, height: 0.05, depth: 5, bevel: 0, material: floorWood)
        floor.simdPosition.y = Float(-skirt * 1.7 - 0.025)
        floor.castsShadow = false
        cabinet.addChildNode(floor)

        // The bottom plinth, walnut apron and two narrow inlays remain visible on the near side.
        func slab(_ inset: CGFloat, bottom: CGFloat, height: CGFloat, bevel: CGFloat,
                  material: SCNMaterial) {
            let block = box(width: width - 2 * inset, height: height, depth: depth - 2 * inset,
                            bevel: bevel, material: material)
            block.simdPosition.y = Float(bottom + height / 2)
            cabinet.addChildNode(block)
        }
        slab(rail * 0.32, bottom: -skirt * 1.58, height: skirt * 0.50, bevel: skirt * 0.15, material: ebony)
        slab(rail * 0.21, bottom: -skirt * 1.27, height: skirt * 0.10, bevel: skirt * 0.035, material: brass)
        slab(0, bottom: -skirt * 1.22, height: skirt * 1.35, bevel: rail * 0.38, material: wood)
        slab(-rail * 0.035, bottom: -skirt * 0.23, height: skirt * 0.055, bevel: skirt * 0.018, material: brass)
        slab(-rail * 0.018, bottom: -skirt * 0.80, height: skirt * 0.045, bevel: skirt * 0.015, material: brass)
        slab(rail * 0.72, bottom: skirt * 0.08, height: skirt * 0.12, bevel: rail * 0.08, material: brass)
        slab(rail * 0.82, bottom: skirt * 0.12, height: skirt * 0.10, bevel: rail * 0.05, material: ebony)
        slab(rail, bottom: skirt * 0.16, height: skirt * 0.075, bevel: rail * 0.055, material: cloth)

        let level = skirt * 0.24
        // Keep the top of the cloth on the plane used to unproject the 2D rack coordinates.
        cabinet.simdPosition.y = Float(-level)
        let rimHeight = rail * 0.27
        for side: CGFloat in [-1, 1] {
            let front = box(width: width - rail * 0.22, height: rimHeight, depth: rail * 0.62,
                            bevel: rimHeight * 0.38, material: wood)
            front.simdPosition = SIMD3(0, Float(skirt * 0.12 + rimHeight / 2), Float(side * (1 - rail * 0.39)))
            cabinet.addChildNode(front)
            let lateral = box(width: rail * 0.62, height: rimHeight, depth: depth - rail * 0.22,
                              bevel: rimHeight * 0.38, material: wood)
            lateral.simdPosition = SIMD3(Float(side * (halfWidth - rail * 0.39)),
                                         Float(skirt * 0.12 + rimHeight / 2), 0)
            cabinet.addChildNode(lateral)
        }

        // A quiet band of woven ornament circles the counter without entering the discard lanes.
        let layout = TableLayout(size: playArea.size, surfaceSize: viewport, origin: playArea.origin)
        let centre = camera.point(onFelt: CGPoint(x: playArea.midX, y: playArea.midY))
        let unit = camera.worldUnitsPerPoint(at: centre)
        let radius = min(CGFloat(0.45), layout.dial * unit * 0.96)
        let decoration = SCNNode()
        decoration.simdPosition = SIMD3(centre.x, Float(level + 0.0005), centre.z)
        cabinet.addChildNode(decoration)
        for i in 0..<12 {
            let angle = CGFloat(i) * .pi / 6
            func vertex(_ r: CGFloat, _ a: CGFloat) -> SIMD3<Float> {
                SIMD3(Float(cos(angle + a) * radius * r), 0, Float(sin(angle + a) * radius * r))
            }
            let tip = vertex(1, 0)
            let left = vertex(0.76, -0.15), right = vertex(0.76, 0.15)
            let centreFold = vertex(0.70, 0)
            for (a, b) in [(left,tip), (tip,right), (left,centreFold), (centreFold,right),
                           (vertex(0.75,-0.25), vertex(0.92,0)), (vertex(0.92,0), vertex(0.75,0.25))] {
                let delta = b - a
                let strip = box(width: CGFloat(simd_length(delta)), height: 0.0012,
                                depth: radius * 0.010, bevel: 0, material: braid)
                strip.simdPosition = (a + b) / 2
                strip.eulerAngles.y = -SCNFloat(atan2(delta.z, delta.x))
                decoration.addChildNode(strip)
            }
        }
        let woven = decoration.flattenedClone()
        woven.simdTransform = decoration.simdTransform
        woven.castsShadow = false
        decoration.removeFromParentNode()
        cabinet.addChildNode(woven)

        // Turned brass collar, green enamel and a milled chapter ring for the counter.
        let faceRadius = layout.dial * unit * 0.51
        func disc(_ r: CGFloat, _ bottom: CGFloat, _ height: CGFloat, _ material: SCNMaterial) {
            let cylinder = SCNCylinder(radius: r * faceRadius, height: height * faceRadius)
            cylinder.radialSegmentCount = 64
            cylinder.materials = [material]
            let wheel = SCNNode(geometry: cylinder)
            wheel.simdPosition = SIMD3(centre.x, Float(level + (bottom + height / 2) * faceRadius), centre.z)
            cabinet.addChildNode(wheel)
        }
        disc(1.00, 0.00, 0.065, ebony)
        disc(0.97, 0.06, 0.080, brass)
        disc(0.92, 0.14, 0.050, enamel)
        disc(0.75, 0.19, 0.008, brass)
        disc(0.73, 0.198, 0.008, enamel)
        let ticks = SCNNode()
        ticks.simdPosition = SIMD3(centre.x, Float(level + faceRadius * 0.195), centre.z)
        for i in 0..<48 {
            let major = i.isMultiple(of: 4)
            let angle = CGFloat(i) * .pi / 24
            let marker = box(width: faceRadius * (major ? 0.026 : 0.014), height: 0.0015,
                             depth: faceRadius * (major ? 0.096 : 0.045), bevel: 0, material: brass)
            marker.simdPosition = SIMD3(Float(sin(angle) * faceRadius * 0.837), 0, Float(cos(angle) * faceRadius * 0.837))
            marker.eulerAngles.y = SCNFloat(angle)
            ticks.addChildNode(marker)
        }
        let ring = ticks.flattenedClone()
        ring.simdTransform = ticks.simdTransform
        ring.castsShadow = false
        cabinet.addChildNode(ring)
    }

    private func buildHand(_ rack: TableRack, camera: TableCamera) {
        let radians = rack.angle * .pi / 180
        let dir = CGVector(dx: cos(radians), dy: sin(radians))
        let rackCenter = CGPoint(x: playArea.minX + rack.concealedCenter.x,
                                 y: playArea.minY + rack.concealedCenter.y)
        let middle = camera.point(onFelt: rackCenter)
        let unit = camera.worldUnitsPerPoint(at: middle)
        let side = rack.seat == 1 || rack.seat == 3
        let width = unit * rack.pitch * (side ? 1.17 : 0.95)
        let thickness = unit * rack.depth * (side ? 0.68 : 0.47)
        let height = unit * rack.depth * (side ? 0.85 : 1.0)
        let materials = SCNNode()
        let body = box(width: width, height: height, depth: thickness, bevel: min(width, thickness) * 0.14, material: ivory)
        body.simdPosition.y = Float(height / 2)
        materials.addChildNode(body)
        let back = box(width: width * 0.98, height: height * 0.94, depth: thickness * 0.51,
                       bevel: min(width, thickness) * 0.12, material: jade)
        back.simdPosition = SIMD3(0, Float(height * 0.48), Float(thickness * 0.30))
        materials.addChildNode(back)
        let lozenge = min(width * 0.31, height * 0.27)
        let seal = box(width: lozenge, height: lozenge, depth: thickness * 0.018,
                       bevel: lozenge * 0.07, material: jadeInlay)
        seal.eulerAngles.z = .pi / 4
        seal.simdPosition = SIMD3(0, Float(height * 0.49), Float(thickness * 0.56))
        materials.addChildNode(seal)
        let tile = materials.flattenedClone()
        for i in 0..<rack.concealedCount {
            let distance = (CGFloat(i) - CGFloat(rack.concealedCount - 1) / 2) * rack.pitch
            let screen = CGPoint(x: rackCenter.x + distance * dir.dx,
                                 y: rackCenter.y + distance * dir.dy + rack.depth * 0.30)
            let piece = tile.clone()
            piece.simdPosition = camera.point(onFelt: screen)
            piece.eulerAngles.y = rack.seat == 3 ? .pi / 2 : (rack.seat == 1 ? -.pi / 2 : 0)
            racks.addChildNode(piece)
        }
    }

    private func box(width: CGFloat, height: CGFloat, depth: CGFloat,
                     bevel: CGFloat, material: SCNMaterial) -> SCNNode {
        let shape = SCNBox(width: width, height: height, length: depth, chamferRadius: bevel)
        shape.chamferSegmentCount = bevel > 0 ? 3 : 1
        shape.materials = [material]
        return SCNNode(geometry: shape)
    }

}

// SceneKit reads back a frame only when a visible rack or the window dimensions
// change. SwiftUI owns the composed image, so sheets, screenshots and window
// resizes all see the same frame as the player.
private actor TableFrameRenderer {
    private var workshop: TableWorkshop?
    private var renderer: SCNRenderer?

    func snapshot(size: CGSize, playArea: CGRect, hands: [TableRack], scale: CGFloat) -> CGImage? {
        guard !Task.isCancelled, size.width > 4, size.height > 4,
              !playArea.isEmpty, let device = MTLCreateSystemDefaultDevice() else { return nil }
        let table = workshop ?? TableWorkshop()
        let gpu = renderer ?? SCNRenderer(device: device, options: nil)
        workshop = table
        renderer = gpu
        table.update(size: size, playArea: playArea, hands: hands)
        gpu.scene = table.scene
        gpu.pointOfView = table.eye
        let pixels = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let image = gpu.snapshot(atTime: 0, with: pixels, antialiasingMode: .multisampling2X)
        #if os(macOS)
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #else
        return image.cgImage
        #endif
    }
}

private struct TableFrameKey: Equatable {
    let size: CGSize
    let playArea: CGRect
    let scale: CGFloat
    let racks: [RackState]
}

struct TableDiorama: View {
    static let available = MTLCreateSystemDefaultDevice() != nil
    let size: CGSize
    let playArea: CGRect
    let hands: [TableRack]
    @Binding var frame: CGImage?
    @Environment(\.displayScale) private var displayScale
    @State private var renderer = TableFrameRenderer()

    var body: some View {
        let scale = min(displayScale, 2, 1900 / max(1, size.width, size.height))
        let key = TableFrameKey(size: size, playArea: playArea, scale: scale, racks: hands.map(RackState.init))
        Color.clear
            .task(id: key) {
                let image = await renderer.snapshot(size: size, playArea: playArea, hands: hands, scale: scale)
                if !Task.isCancelled { frame = image }
            }
    }
}
