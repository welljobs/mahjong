import SwiftUI
import BjMJCore

struct MahjongTileView: View {
    let card: Int
    var small = false
    var large = false
    var faceDown = false
    var rotationDegrees: Double = 0
    var selected = false
    var recommended = false
    var drawn = false
    var highlight = false
    var chicken = false
    var chargingChicken = false
    var wildcard = false
    var tileWidth: CGFloat? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Explicit initializer keeps the drawing environment out of the call-site API.
    init(card: Int, small: Bool = false, large: Bool = false, faceDown: Bool = false,
         rotationDegrees: Double = 0, selected: Bool = false, recommended: Bool = false,
         drawn: Bool = false, highlight: Bool = false, chicken: Bool = false, chargingChicken: Bool = false,
         wildcard: Bool = false,
         tileWidth: CGFloat? = nil) {
        self.card = card
        self.small = small
        self.large = large
        self.faceDown = faceDown
        self.rotationDegrees = rotationDegrees
        self.selected = selected
        self.recommended = recommended
        self.drawn = drawn
        self.highlight = highlight
        self.chicken = chicken
        self.chargingChicken = chargingChicken
        self.wildcard = wildcard
        self.tileWidth = tileWidth
    }

    private var width: CGFloat { tileWidth ?? (small ? 25 : (large ? 70 : 43)) }
    private var height: CGFloat { width * 1.38 }
    private var sideways: Bool { abs(rotationDegrees.truncatingRemainder(dividingBy: 180)) == 90 }
    private var sealSize: CGFloat { max(8.5, min(17, width * 0.37)) }
    private var hasSeal: Bool { !faceDown && (chargingChicken || wildcard) }

    private var spokenName: String {
        if faceDown { return "暗牌" }
        var descriptions = [Card.string(card)]
        if chargingChicken { descriptions.append("冲锋鸡") }
        else if chicken { descriptions.append("鸡牌") }
        if wildcard { descriptions.append("癞子") }
        if drawn { descriptions.append("刚摸到") }
        if selected { descriptions.append("已选中") }
        if recommended { descriptions.append("建议出牌") }
        if highlight { descriptions.append(small ? "刚打出" : "可应牌") }
        return descriptions.joined(separator: "，")
    }

    var body: some View {
        let model = small ? TileBody.flat : TileBody.standing
        let lift = selected ? min(9, width * 0.16) : 0
        ZStack(alignment: .topLeading) {
            if let image = faceDown ? model.backImage : model.frontImage {
                Image(decorative: image, scale: 1)
                    .resizable().interpolation(.high)
            } else {
                model.face(at: width).fill(faceDown ? TilePrint.green : TilePrint.paper)
            }
            if hasSeal || selected || highlight {
                model.outline(at: width)
                    .stroke(!faceDown && chargingChicken ? TilePrint.red
                            : selected || highlight ? TilePrint.amber : TilePrint.blue,
                            lineWidth: 0.039 * width)
            }
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(selected ? 0.52 : 0.35),
                radius: width * (selected ? 0.09 : 0.031),
                x: width * (selected ? 0.055 : 0.021), y: width * (selected ? 0.13 : 0.047))
        .overlay(alignment: .topLeading) {
            printLayer
                .frame(width: width, height: width * TileBody.faceHeight)
                .transformEffect(model.faceTransform(at: width))
                .accessibilityHidden(true)
        }
        .rotation3DEffect(.degrees(selected && !reduceMotion ? -8 : 0),
                          axis: (x: 1, y: 0.18, z: 0), anchor: .bottom, perspective: 0.52)
        .offset(y: -lift)
        .rotationEffect(.degrees(rotationDegrees))
        .frame(width: sideways ? height : width, height: sideways ? width : height)
        .overlay(alignment: .topTrailing) {
            if hasSeal {
                // Keep both seals upright, including on the two sideways rivers.
                HStack(spacing: 1) {
                    if wildcard { seal("赖", background: TilePrint.blue, foreground: TilePrint.amber) }
                    if chargingChicken { seal("冲", background: TilePrint.red, foreground: .white) }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .padding(.leading, drawn ? min(12, width * 0.19) : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spokenName))
        .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.81), value: selected)
    }

    private func seal(_ text: String, background: Color, foreground: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: sealSize * 0.20, style: .continuous)
        return Text(text)
            .font(.system(size: sealSize * 0.78, weight: .bold))
            .foregroundColor(foreground)
            .frame(width: sealSize, height: sealSize)
            .background(shape.fill(background))
            .overlay(shape.strokeBorder(TilePrint.paper, lineWidth: 0.7))
    }

    @ViewBuilder private var printLayer: some View {
        if faceDown {
            TileBackPrint().padding(width * 0.09)
        } else if let suit = Card.suit(of: card) {
            let rank = Card.rank(of: card)
            ZStack {
                let artwork = TileFacePrint(suit: suit, rank: rank, indexed: width >= 34)
                    .padding(width * 0.016)
                if hasSeal {
                    // Reserve the end nearest the screen-upright seal before rotating the tile.
                    artwork.aspectRatio(1 / TileBody.faceHeight, contentMode: .fit)
                        .padding(rotationDegrees == -90 ? .bottom : .top, sealSize)
                } else {
                    artwork
                }
                if width >= 34 {
                    Text(String(rank))
                        .font(.system(size: width * 0.185, weight: .bold, design: .serif))
                        .foregroundColor(suit == .wan ? TilePrint.red : TilePrint.blue)
                        .frame(maxWidth: .infinity, maxHeight: .infinity,
                               alignment: hasSeal && rotationDegrees == 90 ? .topTrailing : .topLeading)
                        .padding(.horizontal, width * 0.10).padding(.top, width * 0.055)
                }
                if chicken && !chargingChicken {
                    Circle().fill(TilePrint.red)
                        .frame(width: max(2.4, width * 0.074), height: max(2.4, width * 0.074))
                        .frame(maxWidth: .infinity, maxHeight: .infinity,
                               alignment: wildcard ? .bottomTrailing : .topTrailing)
                        .padding(width * 0.10)
                }
                if recommended {
                    Capsule().fill(TilePrint.brass)
                        .frame(width: width * 0.31, height: max(1.6, width * 0.043))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, width * 0.065)
                }
            }
        }
    }
}

private enum TilePrint {
    static let paper = Color(red: 1, green: 0.974, blue: 0.881)
    static let red = Color(red: 0.735, green: 0.105, blue: 0.087)
    static let blue = Color(red: 0.064, green: 0.175, blue: 0.25)
    static let green = Color(red: 0.024, green: 0.377, blue: 0.235)
    static let brass = Color(red: 0.697, green: 0.443, blue: 0.082)
    static let amber = Color(red: 1, green: 0.69, blue: 0.20)
    static let backLine = Color(red: 0.72, green: 0.83, blue: 0.62)
}

/// Cross sections of a rounded resin tile, projected into the existing hit rectangle.
/// The same face transformation registers the printed artwork with its physical rim.
private struct TileBody {
    static let faceHeight: CGFloat = 1.40
    static let standing = TileBody(flat: false)
    static let flat = TileBody(flat: true)

    private struct Facet {
        let path: Path
        let light: Double
        let jade: Bool
    }
    private let front: CGAffineTransform
    private let frontFace: Path
    private let rim: Path
    let frontImage: CGImage?
    let backImage: CGImage?

    private init(flat: Bool) {
        // The rack shows the top of an upright tile. A flat discard shows its low front edge.
        let yaw = (flat ? 10.0 : 12.0) * .pi / 180
        let elevation = (flat ? -18.0 : 30.0) * .pi / 180
        let thickness: CGFloat = flat ? 0.30 : 0.46
        let sx = 1 / (cos(yaw) + thickness * sin(yaw))
        let skew = sin(yaw) * sin(elevation)
        let rise = -cos(yaw) * sin(elevation)
        let sy = 1.38 / (Self.faceHeight * cos(elevation) + abs(skew) + thickness * abs(rise))
        let transform = CGAffineTransform(a: cos(yaw) * sx, b: skew * sy, c: 0, d: cos(elevation) * sy,
                                          tx: 0, ty: -(min(0, skew) + thickness * min(0, rise)) * sy)
        front = transform
        let extent = CGRect(x: 0, y: 0, width: 1, height: Self.faceHeight)
        let corner: CGFloat = 0.128
        func outline(inset: CGFloat, z: CGFloat) -> Path {
            let plane = Path(roundedRect: extent.insetBy(dx: inset, dy: inset),
                             cornerRadius: corner - inset)
            return plane.applying(transform).offsetBy(dx: z * sin(yaw) * sx, dy: z * rise * sy)
        }

        func ring(inset: CGFloat, z: CGFloat) -> [CGPoint] {
            let r = corner - inset
            let centers = [CGPoint(x: 1 - corner, y: corner),
                           CGPoint(x: 1 - corner, y: Self.faceHeight - corner),
                           CGPoint(x: corner, y: Self.faceHeight - corner),
                           CGPoint(x: corner, y: corner)]
            return centers.enumerated().flatMap { quadrant, center in
                (0...8).map { step in
                    let angle = CGFloat(quadrant - 1) * .pi / 2 + CGFloat(step) * .pi / 16
                    let point = CGPoint(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
                        .applying(transform)
                    return CGPoint(x: point.x + z * sin(yaw) * sx, y: point.y + z * rise * sy)
                }
            }
        }
        // Back bevel, jade backing, ivory shoulder, front bevel and its polished lip.
        let sections: [(inset: CGFloat, z: CGFloat)] = [
            (0.036, thickness), (0, thickness - 0.037), (0, thickness * 0.64),
            (0, 0.049), (0.012, 0.018), (0.041, 0)
        ]
        let rings = sections.map { ring(inset: $0.inset, z: $0.z) }
        var sides: [Facet] = []
        var walls = Path()
        for band in 1..<rings.count {
            let far = rings[band - 1], near = rings[band]
            for i in near.indices {
                let j = (i + 1) % near.count
                let dx = near[j].x - near[i].x, dy = near[j].y - near[i].y
                // Cull facets facing away from the viewer.
                guard dx * (far[i].y - near[i].y) - dy * (far[i].x - near[i].x) < -0.000001 else { continue }
                let length = hypot(dx, dy)
                let keyLight = (-dy * 0.62 + dx * 0.78) / length
                let gloss: Double = band == 2 ? 0.07 : (band == 5 ? 0.12 : 0)
                let light = min(1.08, 0.84 + 0.19 * keyLight + gloss)
                var quad = Path()
                quad.addLines([near[i], near[j], far[j], far[i]])
                quad.closeSubpath()
                sides.append(Facet(path: quad, light: light, jade: band <= 2))
                walls.addPath(quad)
            }
        }
        let backFace = outline(inset: sections[0].inset, z: thickness)
        frontFace = outline(inset: 0.041, z: 0)
        rim = outline(inset: 0.061, z: 0)
        frontImage = Self.render(back: false, facets: sides, walls: walls, frontFace: frontFace, backFace: backFace)
        backImage = Self.render(back: true, facets: sides, walls: walls, frontFace: frontFace, backFace: backFace)
    }

    func faceTransform(at width: CGFloat) -> CGAffineTransform {
        CGAffineTransform(a: front.a, b: front.b, c: front.c, d: front.d, tx: front.tx * width, ty: front.ty * width)
    }

    func face(at width: CGFloat) -> Path {
        frontFace.applying(CGAffineTransform(scaleX: width, y: width))
    }

    func outline(at width: CGFloat) -> Path {
        rim.applying(CGAffineTransform(scaleX: width, y: width))
    }

    // The bevels are static. Submitting every facet to RenderBox for every tile
    // can exhaust the simulator's Metal XPC command-packet budget on a full table.
    private static func render(back: Bool, facets: [Facet], walls: Path,
                               frontFace: Path, backFace: Path) -> CGImage? {
        let pixels = 256
        let height = Int(ceil(CGFloat(pixels) * 1.38))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: pixels, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: CGFloat(pixels), y: -CGFloat(height) / 1.38)
        func rgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
            CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
        }
        let paper = rgb(1, 0.974, 0.881)
        let green = rgb(0.024, 0.377, 0.235)
        context.setFillColor(back ? paper : green)
        context.addPath(backFace.cgPath)
        context.fillPath()
        context.setLineWidth(0.003)
        for facet in facets {
            let s = facet.light
            let jade = back ? !facet.jade : facet.jade
            let color = jade
                ? rgb(0.13 * s, 0.49 * s, 0.34 * s)
                : rgb(min(1, 0.98 * s), min(1, 0.915 * s), 0.75 * s)
            // Subpixel overlap closes seams where two antialiased polygons meet.
            context.setFillColor(color)
            context.setStrokeColor(color)
            context.addPath(facet.path.cgPath)
            context.drawPath(using: .fillStroke)
        }
        func gradient(in path: Path, colors: [CGColor], stops: [CGFloat]? = nil,
                      start: CGPoint, end: CGPoint, stroke: CGFloat? = nil) {
            guard let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops) else { return }
            context.saveGState()
            context.addPath(path.cgPath)
            if let stroke {
                context.setLineWidth(stroke)
                context.replacePathWithStrokedPath()
            }
            context.clip()
            context.drawLinearGradient(gradient, start: start, end: end,
                                       options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            context.restoreGState()
        }
        gradient(in: walls, colors: [rgb(0, 0, 0, 0.12), rgb(1, 1, 1, 0.16), rgb(1, 1, 1, 0.29),
                                     rgb(0, 0, 0, 0), rgb(0, 0, 0, 0.22)],
                 stops: [0, 0.25, 0.36, 0.58, 1], start: CGPoint(x: -0.06, y: 0.35), end: CGPoint(x: 1.02, y: 0.56))
        gradient(in: frontFace, colors: back ? [rgb(0.19, 0.54, 0.39), green, rgb(0.038, 0.27, 0.20)]
                                             : [rgb(1, 0.997, 0.940), paper, rgb(0.93, 0.87, 0.731)],
                 start: CGPoint(x: 0.12, y: 0.36), end: CGPoint(x: 1.35, y: 1.45))
        gradient(in: frontFace, colors: [rgb(1, 1, 1, 0.90), rgb(1, 1, 1, 0.29), rgb(0, 0, 0, 0.19)],
                 start: .zero, end: CGPoint(x: 0.72, y: 1.3), stroke: 0.012)
        return context.makeImage()
    }
}

private struct TileFacePrint: View {
    let suit: Suit
    let rank: Int
    let indexed: Bool
    private let numerals = ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"]

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            if suit == .wan {
                Canvas { ink, size in
                    let font = Font.custom("STKaitiSC-Bold", size: width * 0.56).weight(.bold)
                    let numeral = Text(numerals[rank]).font(font).foregroundColor(TilePrint.blue)
                    let suitMark = Text("萬").font(font).foregroundColor(TilePrint.red)
                    ink.draw(numeral, at: CGPoint(x: width * 0.52, y: size.height * 0.31), anchor: .center)
                    ink.draw(suitMark, at: CGPoint(x: width * 0.5, y: size.height * 0.71), anchor: .center)
                }
            } else {
                Canvas { context, size in
                    var ink = context
                    ink.scaleBy(x: size.width / 100, y: size.height / 126)
                    if suit == .tiao && rank == 1 {
                        drawBird(in: ink)
                    } else {
                        drawMarks(in: ink)
                    }
                }
                .padding(.horizontal, width * (indexed ? 0.105 : 0.08))
                .padding(.top, width * (indexed ? 0.21 : 0.105))
                .padding(.bottom, width * (indexed ? 0.11 : 0.095))
            }
        }
    }

    // Index into a 3 × 3 carving grid. Seven dots and eight dots have a finer row pitch.
    private var slots: [Int] {
        switch rank {
        case 1: return [4]
        case 2: return [1, 7]
        case 3: return suit == .tong ? [0, 4, 8] : [1, 6, 8]
        case 4: return [0, 2, 6, 8]
        case 5: return [0, 2, 4, 6, 8]
        case 6: return suit == .tong ? [0, 2, 3, 5, 6, 8] : [0, 1, 2, 6, 7, 8]
        case 7: return [1, 3, 4, 5, 6, 7, 8]
        default: return Array(0...8)
        }
    }

    private var centers: [CGPoint] {
        if rank == 8 {
            return (0..<8).map { i in CGPoint(x: i.isMultiple(of: 2) ? 29 : 71, y: 17 + (i / 2) * 31) }
        }
        if rank == 7 && suit == .tong {
            return [CGPoint(x: 20, y: 12), CGPoint(x: 50, y: 33), CGPoint(x: 80, y: 54),
                    CGPoint(x: 26, y: 79), CGPoint(x: 74, y: 79),
                    CGPoint(x: 26, y: 111), CGPoint(x: 74, y: 111)]
        }
        let side: CGFloat = rank <= 6 ? 25 : 18
        return slots.map { slot in
            CGPoint(x: [side, 50, 100 - side][slot % 3], y: [23, 63, 103][slot / 3])
        }
    }

    private func dotColor(_ index: Int) -> Color {
        switch rank {
        case 2: return index == 0 ? TilePrint.green : TilePrint.blue
        case 3: return [TilePrint.blue, TilePrint.red, TilePrint.green][index]
        case 4: return index == 0 || index == 3 ? TilePrint.blue : TilePrint.green
        case 5: return [TilePrint.blue, TilePrint.green, TilePrint.red, TilePrint.green, TilePrint.blue][index]
        case 6: return index < 2 ? TilePrint.green : TilePrint.red
        case 7: return index < 3 ? TilePrint.green : TilePrint.red
        case 9: return [TilePrint.green, TilePrint.red, TilePrint.blue][index / 3]
        default: return TilePrint.blue
        }
    }

    private func drawMarks(in context: GraphicsContext) {
        if suit == .tong && rank == 1 {
            drawMedallion(in: context)
            return
        }
        for (index, center) in centers.enumerated() {
            if suit == .tong {
                let radius: CGFloat = rank == 2 ? 20 : (rank <= 6 ? 16 : 13)
                let disc = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: disc), with: .color(dotColor(index)))
                let ring = Path(ellipseIn: disc.insetBy(dx: radius * 0.295, dy: radius * 0.295))
                context.stroke(ring, with: .color(TilePrint.paper), lineWidth: radius * 0.16)
                let eye = Path(ellipseIn: disc.insetBy(dx: radius * 0.78, dy: radius * 0.78))
                context.fill(eye, with: .color(TilePrint.paper))
            } else {
                let h: CGFloat = rank <= 4 || rank == 6 ? 43 : (rank == 8 ? 22 : 30)
                let w: CGFloat = rank <= 5 ? 13 : 11
                let color = (rank == 7 && index == 0) || (rank == 9 && index % 3 == 1)
                    ? TilePrint.red : TilePrint.green
                let stem = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
                var stalk = Path()
                stalk.move(to: CGPoint(x: stem.minX, y: stem.minY))
                stalk.addQuadCurve(to: CGPoint(x: stem.minX + 0.8, y: stem.maxY),
                                   control: CGPoint(x: stem.midX - w * 0.18, y: stem.midY))
                stalk.addLine(to: CGPoint(x: stem.maxX, y: stem.maxY))
                stalk.addQuadCurve(to: CGPoint(x: stem.maxX, y: stem.minY),
                                   control: CGPoint(x: stem.midX + w * 0.20, y: stem.midY))
                stalk.closeSubpath()
                context.fill(stalk, with: .color(color))
                var nodes = Path()
                for y in [stem.minY + 2, center.y, stem.maxY - 2] {
                    nodes.move(to: CGPoint(x: center.x - w * 0.75, y: y + 0.8))
                    nodes.addLine(to: CGPoint(x: center.x + w * 0.75, y: y - 0.8))
                }
                context.stroke(nodes, with: .color(color), style: StrokeStyle(lineWidth: 3.8, lineCap: .round))
                var glint = Path()
                glint.move(to: CGPoint(x: center.x - w * 0.18, y: stem.minY + h * 0.2))
                glint.addLine(to: CGPoint(x: center.x - w * 0.18, y: center.y - 3))
                context.stroke(glint, with: .color(TilePrint.paper.opacity(0.77)), lineWidth: 2.4)
            }
        }
    }

    private func drawMedallion(in ink: GraphicsContext) {
        var stamp = ink
        stamp.translateBy(x: 50, y: 63)
        func circle(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
        }
        stamp.fill(circle(46), with: .color(TilePrint.blue))
        stamp.stroke(circle(40), with: .color(TilePrint.paper), lineWidth: 2.6)
        for petal in 0..<10 {
            var spoke = stamp
            spoke.rotate(by: .degrees(Double(petal) * 36))
            spoke.fill(Path(ellipseIn: CGRect(x: -3.8, y: -35, width: 7.6, height: 13)),
                       with: .color(TilePrint.paper))
        }
        stamp.fill(circle(20), with: .color(TilePrint.paper))
        stamp.fill(circle(16.5), with: .color(TilePrint.red))
        stamp.fill(circle(5), with: .color(TilePrint.paper))
    }

    /// A crested kingfisher with a long ink-green tail marks the one of bamboos.
    private func drawBird(in ink: GraphicsContext) {
        var silhouette = Path()
        silhouette.move(to: CGPoint(x: 4, y: 112))
        silhouette.addQuadCurve(to: CGPoint(x: 42, y: 62), control: CGPoint(x: 29, y: 82))
        silhouette.addQuadCurve(to: CGPoint(x: 53, y: 34), control: CGPoint(x: 52, y: 45))
        silhouette.addQuadCurve(to: CGPoint(x: 82, y: 35), control: CGPoint(x: 61, y: 11))
        silhouette.addQuadCurve(to: CGPoint(x: 76, y: 61), control: CGPoint(x: 81, y: 47))
        silhouette.addQuadCurve(to: CGPoint(x: 40, y: 83), control: CGPoint(x: 68, y: 85))
        silhouette.addLine(to: CGPoint(x: 12, y: 113))
        silhouette.addLine(to: CGPoint(x: 27, y: 88))
        silhouette.closeSubpath()
        ink.fill(silhouette, with: .color(TilePrint.green))

        var wing = Path()
        wing.move(to: CGPoint(x: 13, y: 92))
        wing.addQuadCurve(to: CGPoint(x: 68, y: 48), control: CGPoint(x: 53, y: 34))
        wing.addQuadCurve(to: CGPoint(x: 13, y: 92), control: CGPoint(x: 67, y: 71))
        ink.fill(wing, with: .color(TilePrint.blue))
        var feather = Path()
        feather.move(to: CGPoint(x: 27, y: 80))
        feather.addQuadCurve(to: CGPoint(x: 58, y: 56), control: CGPoint(x: 47, y: 58))
        ink.stroke(feather, with: .color(TilePrint.paper), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))

        var cap = Path()
        cap.move(to: CGPoint(x: 42, y: 15))
        cap.addQuadCurve(to: CGPoint(x: 70, y: 23), control: CGPoint(x: 59, y: 18))
        cap.addQuadCurve(to: CGPoint(x: 82, y: 33), control: CGPoint(x: 78, y: 24))
        cap.addQuadCurve(to: CGPoint(x: 54, y: 33), control: CGPoint(x: 70, y: 26))
        cap.addLine(to: CGPoint(x: 43, y: 27))
        cap.addLine(to: CGPoint(x: 54, y: 27))
        cap.closeSubpath()
        ink.fill(cap, with: .color(TilePrint.red))
        var bill = Path()
        bill.move(to: CGPoint(x: 80, y: 35))
        bill.addLine(to: CGPoint(x: 99, y: 40))
        bill.addLine(to: CGPoint(x: 80, y: 42))
        bill.closeSubpath()
        ink.fill(bill, with: .color(TilePrint.brass))
        ink.fill(Path(ellipseIn: CGRect(x: 70, y: 32, width: 7, height: 7)), with: .color(TilePrint.paper))
        ink.fill(Path(ellipseIn: CGRect(x: 72, y: 33, width: 3.6, height: 3.6)), with: .color(TilePrint.blue))

        var feet = Path()
        for x: CGFloat in [51, 65] {
            feet.move(to: CGPoint(x: x, y: 79))
            feet.addLine(to: CGPoint(x: x - 4, y: 94))
            feet.addLine(to: CGPoint(x: x + 4, y: 94))
        }
        ink.stroke(feet, with: .color(TilePrint.red), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
    }
}

private struct TileBackPrint: View {
    var body: some View {
        Canvas { ink, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 0.6, dy: 0.6)
            ink.stroke(Path(roundedRect: rect, cornerRadius: size.width * 0.055), with: .color(TilePrint.backLine), lineWidth: 0.75)
            var cuts = Path()
            for index in 0..<3 {
                let y = CGFloat(index) * 0.082
                cuts.move(to: CGPoint(x: size.width * 0.19, y: size.height * (0.56 + y)))
                cuts.addLine(to: CGPoint(x: size.width * 0.44, y: size.height * (0.38 + y)))
                cuts.addLine(to: CGPoint(x: size.width * 0.56, y: size.height * (0.47 + y)))
                cuts.addLine(to: CGPoint(x: size.width * 0.65, y: size.height * (0.40 + y)))
                cuts.addLine(to: CGPoint(x: size.width * 0.81, y: size.height * (0.53 + y)))
            }
            ink.stroke(cuts, with: .color(TilePrint.backLine), style: StrokeStyle(lineWidth: max(0.7, size.width * 0.023), lineJoin: .round))
        }
    }
}
