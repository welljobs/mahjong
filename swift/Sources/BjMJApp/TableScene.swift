import SwiftUI
import BjMJCore
import BjMJGame

/// Four seat markers double as entrances to their complete public tile histories.
struct TableScene: View {
    @ObservedObject var vm: GameViewModel
    /// The area between the toolbar and the player's rack, in full-table coordinates.
    let playArea: CGRect
    @State private var inspectedSeat: Int?
    @State private var dioramaFrame: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.flyingRiverIndex) private var flyingRiverIndex

    private let directions = ["南", "东", "北", "西"]
    private let players = ["你", "下家", "对家", "上家"]
    private let cloth = Color(red: 0.045, green: 0.15, blue: 0.15)
    private let linen = Color(red: 0.99, green: 0.95, blue: 0.83)
    private let brass = Color(red: 0.94, green: 0.78, blue: 0.48)

    var body: some View {
        GeometryReader { geo in
            let layout = TableLayout(size: playArea.size, surfaceSize: geo.size, origin: playArea.origin)
            let hands = (0..<4).map { seat in
                TableRack(layout: layout, seat: seat,
                          concealedCount: seat == vm.humanSeat ? 0 : vm.playerHands[seat].count,
                          meldSizes: vm.melds[seat].map { $0.cards.count })
            }
            ZStack {
                if let dioramaFrame {
                    Image(decorative: dioramaFrame, scale: 1)
                        .resizable().allowsHitTesting(false).accessibilityHidden(true)
                } else {
                    FeltTable(dial: layout.dial, dialCenter: CGPoint(x: playArea.midX, y: playArea.midY))
                }
                if TableDiorama.available {
                    TableDiorama(size: geo.size, playArea: playArea, hands: hands, frame: $dioramaFrame)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                ZStack {
                    centerDial(diameter: layout.dial)
                        .position(x: layout.size.width / 2, y: layout.size.height / 2)
                    ForEach(0..<4, id: \.self) { seat in
                        if seat != vm.humanSeat || !vm.melds[seat].isEmpty {
                            tableHand(hands[seat])
                        }
                        river(seat, layout: layout)
                        seatMarker(seat, layout: layout)
                            .position(layout.seatCenter(seat))
                    }
                }
                .frame(width: layout.size.width, height: layout.size.height)
                .position(x: playArea.midX, y: playArea.midY)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("table.surface")
        }
    }

    private func isActive(_ seat: Int) -> Bool {
        guard vm.phase != .gameOver else { return false }
        return vm.phase == .claiming ? vm.availableClaims.contains { $0.seat == seat } : vm.currentSeat == seat
    }

    private func seatMarker(_ seat: Int, layout: TableLayout) -> some View {
        let active = isActive(seat)
        let side = seat == 1 || seat == 3
        let compact = layout.tight
        let size: CGFloat = layout.shallow ? 24 : (compact ? 27 : 32)
        let score = vm.playerScores[seat]
        let amount = Text("\(score > 0 ? "+" : "")\(score) 分")
            .font(.system(size: compact ? 10 : 11, weight: .medium)).monospacedDigit()
            .foregroundColor(linen.opacity(0.92))
        let alignment: Alignment = side ? (seat == 3 ? .leading : .trailing) : (seat == 0 ? .top : .bottom)
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        return Button {
            inspectedSeat = seat
        } label: {
            Group {
                if side && layout.sideBadgeWidth < 69 {
                    VStack(spacing: 0) {
                        Text(directions[seat]).font(MahjongPalette.title(compact ? 16 : 19))
                            .foregroundColor(active ? brass : linen)
                        HStack(spacing: 2) {
                            Text(players[seat]).font(.system(size: 10, weight: .semibold))
                            seatStatus(seat)
                        }
                        amount
                    }
                    .padding(.horizontal, 2).padding(.vertical, 2)
                    .frame(width: layout.sideBadgeWidth)
                } else {
                    HStack(spacing: 4) {
                        medallion(seat, size: size, active: active)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 2) {
                                Text(players[seat]).font(.system(size: compact ? 11 : 13, weight: .semibold))
                                seatStatus(seat)
                            }
                            amount
                        }
                    }
                    .padding(3)
                    .frame(maxWidth: side ? layout.sideBadgeWidth : layout.seatWidth)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.72)
            .foregroundColor(linen)
            .background(shape.fill(LinearGradient(colors: [
                Color(red: 0.095, green: 0.205, blue: 0.194),
                Color(red: 0.027, green: 0.078, blue: 0.081)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(shape.strokeBorder(brass.opacity(active ? 0.86 : 0.43), lineWidth: active ? 1.1 : 0.7))
            .shadow(color: .black.opacity(0.40), radius: 1.6, y: 1.2)
            .frame(width: layout.seatWidth, height: layout.seatHeight, alignment: alignment)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(directions[seat])位\(players[seat])，\(score)分，\(vm.playerHands[seat].count)张手牌")
        .accessibilityValue([seat == vm.tableDealerSeat ? "庄家" : nil,
                             vm.calledSeats.contains(seat) ? "已报听" : nil,
                             active ? (vm.phase == .claiming ? "等待应牌" : "当前行牌") : nil]
            .compactMap { $0 }.joined(separator: "，"))
        .accessibilityHint("查看弃牌与副露")
        .accessibilityIdentifier("table.seat.\(seat)")
        .popover(isPresented: Binding(get: { inspectedSeat == seat }, set: { if !$0 { inspectedSeat = nil } })) {
            seatHistory(seat)
        }
    }

    private func medallion(_ seat: Int, size: CGFloat, active: Bool) -> some View {
        let dark = Color(red: 0.07, green: 0.18, blue: 0.18)
        let face = active ? [linen, brass, Color(red: 0.73, green: 0.49, blue: 0.21)]
                          : [Color(red: 0.18, green: 0.35, blue: 0.33), dark]
        let shape = RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
        return ZStack {
            shape.fill(LinearGradient(colors: face, startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(active ? linen : brass.opacity(0.64), lineWidth: 0.8)
            shape.inset(by: 2.4).strokeBorder(active ? dark.opacity(0.41) : linen.opacity(0.15), lineWidth: 0.6)
            Text(directions[seat]).font(MahjongPalette.title(size * 0.65))
                .foregroundColor(active ? dark : linen)
        }
        .frame(width: size, height: size)
        .shadow(color: active ? brass.opacity(0.35) : .black.opacity(0.30), radius: active ? 5 : 1, y: 1)
    }

    @ViewBuilder private func seatStatus(_ seat: Int) -> some View {
        if seat == vm.tableDealerSeat { statusMark("庄", color: brass) }
        if vm.calledSeats.contains(seat) { statusMark("听", color: Color(red: 0.61, green: 0.95, blue: 0.78)) }
    }

    private func statusMark(_ title: String, color: Color) -> some View {
        Text(title).font(.system(size: 9, weight: .bold))
            .foregroundColor(cloth).padding(.horizontal, 2)
            .background(color, in: RoundedRectangle(cornerRadius: 2))
    }

    private func tableHand(_ rack: TableRack) -> some View {
        let seat = rack.seat
        let groups = vm.melds[seat]
        return HStack(alignment: .bottom, spacing: rack.gap) {
            if rack.concealedCount > 0 {
                Group {
                    if dioramaFrame != nil { Color.clear }
                    else { StandingTiles(count: rack.concealedCount) }
                }
                .frame(width: rack.pitch * CGFloat(rack.concealedCount), height: rack.depth)
            }
            ForEach(Array(groups.enumerated()), id: \.offset) { _, meld in
                HStack(spacing: 0) {
                    ForEach(Array(meld.cards.enumerated()), id: \.offset) { index, card in
                        let back = meld.kind == .anGang && (seat != vm.humanSeat || index == 0 || index == 3)
                        MahjongTileView(card: card, small: true, faceDown: back,
                                        wildcard: vm.isWildcard(card), tileWidth: rack.publicWidth)
                    }
                }
            }
        }
        .frame(width: rack.length, height: rack.depth)
        .rotationEffect(.degrees(rack.angle))
        .shadow(color: .black.opacity(0.58), radius: 1.3, x: 1.0, y: 2.6)
        .position(rack.center)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func centerDial(diameter d: CGFloat) -> some View {
        ZStack {
            if dioramaFrame == nil {
                Circle().fill(cloth).overlay(Circle().strokeBorder(brass, lineWidth: 1))
                    .scaleEffect(y: 0.82)
            }
            ForEach(0..<4, id: \.self) { seat in
                if isActive(seat) {
                    let side = seat == 1 || seat == 3
                    Capsule().fill(brass)
                        .frame(width: side ? d * 0.034 : d * 0.21, height: side ? d * 0.15 : d * 0.032)
                        .offset(x: seat == 3 ? -d * 0.44 : (seat == 1 ? d * 0.44 : 0),
                                y: seat == 2 ? -d * 0.35 : (seat == 0 ? d * 0.36 : 0))
                }
            }
            VStack(spacing: -1) {
                Text("\(vm.remainingTiles)").font(.system(size: d * 0.32, weight: .semibold, design: .serif))
                    .monospacedDigit().foregroundColor(linen)
                Text("余牌").font(.system(size: max(7, d * 0.10), weight: .medium))
                    .foregroundColor(brass)
            }
        }
        .frame(width: d, height: d)
        .offset(y: dioramaFrame != nil ? -d * 0.095 : 0)
        .accessibilityElement(children: .ignore).accessibilityLabel("牌墙剩余\(vm.remainingTiles)张")
        .accessibilityIdentifier("table.wall")
    }

    private func river(_ seat: Int, layout: TableLayout) -> some View {
        let cards = vm.discards[seat]
        let handFlight = seat == vm.humanSeat && flyingRiverIndex != nil
        let bank = layout.river(seat)
        let indices = bank.visibleIndices(count: cards.count)
        let width = layout.tileWidth
        let distance = min(30, 0.13 * layout.size.height)
        let dx: CGFloat = seat == 3 ? -distance : (seat == 1 ? distance : 0)
        let dy: CGFloat = seat == 2 ? -distance : (seat == 0 ? distance : 0)
        let entry = AnyTransition.modifier(
            active: RiverLanding(dx: dx, dy: dy, flight: 1),
            identity: RiverLanding(dx: dx, dy: dy, flight: 0))
        return ZStack(alignment: .topLeading) {
            ForEach(indices, id: \.self) { index in
                let card = cards[index]
                let latest = vm.lastDiscard?.seat == seat && vm.lastDiscard?.card == card && index == cards.indices.last
                riverTile(card: card, seat: seat, index: index, width: width, rotation: bank.rotation, latest: latest)
                    .overlay(alignment: .top) {
                        if latest {
                            Image(systemName: "arrowtriangle.down.fill")
                                .font(.system(size: max(6, width * 0.38), weight: .black))
                                .foregroundColor(brass).shadow(color: .black, radius: 1, y: 1)
                                .offset(y: -max(5, width * 0.34))
                                .accessibilityHidden(true)
                        }
                    }
                    .flightDestination(handFlight && flyingRiverIndex == index)
                    .transition(reduceMotion || handFlight ? .identity : .asymmetric(insertion: entry, removal: .opacity))
                    .position(bank.center(slot: index - indices.lowerBound))
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .animation(reduceMotion || handFlight ? nil : .spring(response: 0.29, dampingFraction: 0.83), value: cards)
        .allowsHitTesting(false)
    }

    private func isChicken(_ card: Int) -> Bool {
        vm.chickenEnabledForCurrentGame && ChickenScore.isFixedChicken(card)
    }

    private func riverTile(card: Int, seat: Int, index: Int, width: CGFloat, rotation: Double = 0,
                           latest: Bool) -> some View {
        MahjongTileView(card: card, small: true, rotationDegrees: rotation, highlight: latest,
                        chicken: isChicken(card), chargingChicken: vm.isChargingChickenDiscard(seat: seat, index: index),
                        wildcard: vm.isWildcard(card), tileWidth: width)
    }

    private func seatHistory(_ seat: Int) -> some View {
        let river = vm.discards[seat]
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("\(directions[seat])位 · \(players[seat])").font(.system(size: 19, weight: .semibold, design: .serif))
                    Spacer()
                    Button { inspectedSeat = nil } label: { Image(systemName: "xmark.circle").font(.title3) }
                        .buttonStyle(.plain).accessibilityLabel("关闭").accessibilityIdentifier("seat.history.close")
                }
                if !vm.melds[seat].isEmpty {
                    ForEach(Array(vm.melds[seat].enumerated()), id: \.offset) { _, meld in
                        HStack(spacing: 3) {
                            Text(meld.kind.rawValue).frame(width: 35, alignment: .leading)
                            ForEach(Array(meld.cards.enumerated()), id: \.offset) { _, card in
                                MahjongTileView(card: card, small: true,
                                                faceDown: meld.kind == .anGang && seat != vm.humanSeat && vm.phase != .gameOver,
                                                chicken: isChicken(card), wildcard: vm.isWildcard(card), tileWidth: 22)
                            }
                        }
                    }
                }
                Text("弃牌 · \(river.count) 张").font(.subheadline)
                if !river.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 3), count: 8), alignment: .leading, spacing: 3) {
                        ForEach(Array(river.enumerated()), id: \.offset) { index, card in
                            let latest = vm.lastDiscard?.seat == seat && vm.lastDiscard?.card == card && index == river.indices.last
                            riverTile(card: card, seat: seat, index: index, width: 24, latest: latest)
                        }
                    }
                }
            }.padding(20).foregroundColor(linen)
        }.frame(idealWidth: 280, maxWidth: 315, minHeight: 155, idealHeight: 265).background(cloth)
    }
}

/// An incoming tile tips toward its river and loses its air gap on contact.
private struct RiverLanding: AnimatableModifier {
    let dx: CGFloat
    let dy: CGFloat
    var flight: CGFloat
    var animatableData: CGFloat {
        get { flight }
        set { flight = newValue }
    }

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(Double(flight) * 42),
                              axis: (x: dy == 0 ? 0 : -dy, y: dx, z: 0), perspective: 0.45)
            .scaleEffect(1 + 0.30 * flight)
            .shadow(color: .black.opacity(Double(max(0, flight)) * 0.4),
                    radius: max(0, flight) * 4, x: flight * 3, y: flight * 5)
            .offset(x: dx * flight, y: dy * flight - 5 * flight)
    }
}

/// Cells grow along the owner's edge first, then outwards towards their rack.
struct DiscardRiver {
    let seat: Int
    let first: CGPoint
    let along: CGVector
    let outwards: CGVector
    let perLine: Int
    let lines: Int
    let tileSize: CGSize

    var rotation: Double { seat == 3 ? 90 : (seat == 1 ? -90 : 0) }
    var capacity: Int { perLine * lines }

    func center(slot: Int) -> CGPoint {
        let column = CGFloat(slot % perLine)
        let row = CGFloat(slot / perLine)
        return CGPoint(x: first.x + column * along.dx + row * outwards.dx,
                       y: first.y + column * along.dy + row * outwards.dy)
    }

    func visibleIndices(count: Int) -> Range<Int> {
        let overflow = max(0, count - capacity)
        // Retire a complete row so tiles stay in their columns. On a one-row
        // screen keep the most recent complete run; the seat opens the full history.
        let start = lines == 1 ? overflow : (overflow + perLine - 1) / perLine * perLine
        return start..<count
    }

    var bounds: CGRect {
        let last = center(slot: capacity - 1)
        return CGRect(x: min(first.x, last.x) - tileSize.width / 2,
                      y: min(first.y, last.y) - tileSize.height / 2,
                      width: abs(first.x - last.x) + tileSize.width,
                      height: abs(first.y - last.y) + tileSize.height)
    }
}

/// Screen positions are local to the safe play area. Use the full table's
/// projected felt edge when placing each of the two side racks.
struct TableLayout {
    let size: CGSize
    private let footprint: TableFootprint
    private let origin: CGPoint

    init(size: CGSize, surfaceSize: CGSize? = nil, origin: CGPoint = .zero) {
        self.size = size
        self.origin = origin
        footprint = TableFootprint(size: surfaceSize ?? size)
    }

    var shallow: Bool { size.height < 240 }
    var tight: Bool { size.width < 550 || shallow }
    var seatWidth: CGFloat { tight ? min(83, max(63, size.width * 0.18)) : 104 }
    var seatHeight: CGFloat { shallow ? 44 : (tight ? 51 : 58) }
    var dial: CGFloat { max(1, min(96, size.width * 0.105, size.height * 0.26)) }
    private var gap: CGFloat { tight ? 4 : 6 }
    private var endInset: CGFloat { min(12, max(2, size.height * 0.014)) }

    var northRackDepth: CGFloat { min(35, size.width * 0.055, size.height * 0.077) }
    var northRackLength: CGFloat {
        max(1, min(size.width * 0.39, northRackDepth * 14.5, size.width - 2 * (seatWidth + gap * 2)))
    }
    var sideRackLength: CGFloat { min(460, size.height * 0.78, size.width * 0.69) }
    var sideRackDepth: CGFloat { min(31, max(10, sideRackLength * 0.10)) }
    var rackSlant: CGFloat {
        atan((footprint.feltInset(atY: 0) - footprint.feltInset(atY: footprint.size.height))
             / max(1, footprint.size.height))
    }
    private var rackSpan: CGFloat { sin(rackSlant) * sideRackLength + cos(rackSlant) * sideRackDepth }

    private func sideRackX(_ seat: Int) -> CGFloat {
        let inset = footprint.feltInset(atY: origin.y + size.height / 2)
        let clearance = max(8, size.width * 0.031) + sideRackDepth / 2
        let minDistance = min(46, seatWidth * 0.64) + gap + rackSpan / 2
        let left = max(minDistance, inset - origin.x + clearance)
        let right = min(size.width - minDistance, footprint.size.width - inset - origin.x - clearance)
        return seat == 3 ? left : right
    }

    var sideBadgeWidth: CGFloat {
        let space = min(sideRackX(3), size.width - sideRackX(1)) - rackSpan / 2 - 2 * gap
        return min(seatWidth, max(37, space))
    }

    func seatCenter(_ seat: Int) -> CGPoint {
        let side = gap + seatWidth / 2
        let end = endInset + seatHeight / 2
        switch seat {
        case 0: return CGPoint(x: side, y: size.height - end)
        case 1: return CGPoint(x: size.width - side, y: size.height / 2)
        case 2: return CGPoint(x: (size.width + northRackLength + seatWidth) / 2 + gap, y: end)
        default: return CGPoint(x: side, y: size.height / 2)
        }
    }

    func rackCenter(_ seat: Int) -> CGPoint {
        if seat == 0 || seat == 2 {
            let end = endInset + northRackDepth / 2
            return CGPoint(x: size.width / 2, y: seat == 2 ? end : size.height - end)
        }
        return CGPoint(x: sideRackX(seat), y: size.height / 2)
    }

    private var riverHalfWidth: CGFloat {
        let rackMargin = max(sideRackX(3), size.width - sideRackX(1)) + rackSpan / 2
        return size.width / 2 - max(rackMargin, gap + seatWidth) - gap
    }

    private var endDepth: CGFloat {
        size.height / 2 - dial / 2 - endInset - northRackDepth - 2 * gap
    }

    var tileWidth: CGFloat {
        let displayWidth = max(16, min(40, size.width * 0.031))
        let twoRows = (endDepth - 1) / (2 * 1.38)
        return max(1, min(displayWidth, max(17, twoRows), endDepth / 1.38,
                          (riverHalfWidth - dial / 2 - gap) / 1.38))
    }

    func river(_ seat: Int) -> DiscardRiver {
        let face = tileWidth
        let depth = face * 1.38
        let seam = max(0.65, face * 0.035)
        let pitch = face + seam
        let rowPitch = depth + seam
        let cx = size.width / 2, cy = size.height / 2
        func count(in space: CGFloat, pitch: CGFloat, limit: Int) -> Int {
            max(1, min(limit, Int((space + seam + 0.0001) / pitch)))
        }

        // Each owner starts near one corner of the counter. The two long ends
        // of neighbouring banks pass one another on different sides of it.
        let endWidth = min(northRackLength, 2 * (riverHalfWidth - depth - gap))
        let endLines = count(in: endDepth, pitch: rowPitch, limit: 3)
        let endColumns = count(in: endWidth, pitch: pitch, limit: endLines == 1 ? 9 : 6)
        let centered = CGFloat(endColumns - 1) * pitch / 2
        // Starting two tile widths off-axis matches the first discard at a
        // physical table. Wide one-row layouts may also need space at the far end.
        let endLead = max(min(centered, 2 * pitch), 2 * centered + face / 2 - riverHalfWidth)
        if seat == 0 || seat == 2 {
            let direction: CGFloat = seat == 0 ? 1 : -1
            return DiscardRiver(seat: seat, first: CGPoint(
                x: cx - direction * endLead,
                y: cy + direction * (dial / 2 + gap + depth / 2)),
                along: CGVector(dx: direction * pitch, dy: 0),
                outwards: CGVector(dx: 0, dy: direction * rowPitch),
                perLine: endColumns, lines: endLines,
                tileSize: CGSize(width: face, height: depth))
        }

        let sideLength = size.height - 2 * (endInset + seatHeight + gap)
        let sideLead = max(0, min(1.55 * pitch, (dial - face) / 2, (sideLength - face) / 2))
        let sideColumns = count(in: sideLength / 2 + sideLead + face / 2, pitch: pitch, limit: 6)
        let inner = max(endLead + face / 2, dial / 2) + gap
        let direction: CGFloat = seat == 1 ? 1 : -1
        return DiscardRiver(seat: seat, first: CGPoint(
            x: cx + direction * (inner + depth / 2),
            y: cy + direction * sideLead),
            along: CGVector(dx: 0, dy: -direction * pitch),
            outwards: CGVector(dx: direction * rowPitch, dy: 0),
            perLine: sideColumns, lines: count(in: riverHalfWidth - inner, pitch: rowPitch, limit: 3),
            tileSize: CGSize(width: depth, height: face))
    }
}

/// A projected rack, with a thin ivory cap over each jade back and a shadow between adjacent tiles.
private struct StandingTiles: View {
    let count: Int

    var body: some View {
        Canvas { context, size in
            guard count > 0 else { return }
            let h = size.height
            let pitch = size.width / CGFloat(count)
            let dark = Color(red: 0.025, green: 0.20, blue: 0.15)
            let top = Color(red: 0.40, green: 0.76, blue: 0.57)
            let green = Color(red: 0.05, green: 0.43, blue: 0.32)
            for index in 0..<count {
                let x = CGFloat(index) * pitch
                let body = CGRect(x: x, y: 0, width: pitch - 0.35, height: h)
                let radius = min(2.25, pitch * 0.15)
                let outline = Path(roundedRect: body, cornerRadius: radius)
                context.fill(outline, with: .color(Color(red: 0.45, green: 0.43, blue: 0.31)))
                var tile = context
                tile.clip(to: outline)
                let cap = CGRect(x: x, y: 0, width: body.width, height: h * 0.31)
                tile.fill(Path(cap), with: .linearGradient(
                    Gradient(colors: [.white, Color(red: 0.91, green: 0.87, blue: 0.68)]),
                    startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x, y: cap.maxY)))
                let face = CGRect(x: x, y: h * 0.25, width: body.width, height: h * 0.72)
                tile.fill(Path(roundedRect: face, cornerRadius: radius), with: .linearGradient(
                    Gradient(colors: [top, green, dark]),
                    startPoint: CGPoint(x: face.minX, y: face.minY), endPoint: CGPoint(x: face.maxX, y: face.maxY)))
                let inset = face.insetBy(dx: max(0.8, pitch * 0.11), dy: max(0.8, h * 0.085))
                tile.stroke(Path(roundedRect: inset, cornerRadius: 0.8), with: .color(top.opacity(0.70)), lineWidth: 0.55)
                if pitch > 8 {
                    let dx = pitch * 0.16, dy = face.height * 0.21
                    let center = CGPoint(x: face.midX, y: face.midY)
                    var diamond = Path()
                    diamond.addLines([CGPoint(x: center.x, y: center.y - dy), CGPoint(x: center.x + dx, y: center.y),
                                      CGPoint(x: center.x, y: center.y + dy), CGPoint(x: center.x - dx, y: center.y)])
                    diamond.closeSubpath()
                    tile.fill(diamond, with: .color(top.opacity(0.40)))
                }
            }
        }
    }
}

/// First frame and non-Metal rendering use the same angled rails as the camera.
private struct FeltTable: View {
    let dial: CGFloat
    let dialCenter: CGPoint
    private let inlay = Color(red: 0.84, green: 0.69, blue: 0.41)

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let outline = TableFootprint(size: size)
            Canvas { context, _ in
                let w = size.width, h = size.height, rail = outline.railWidth
                let outer = railPath(outline, offset: -rail)
                context.fill(outer, with: .linearGradient(Gradient(colors: [
                    Color(red: 0.22, green: 0.14, blue: 0.10), Color(red: 0.30, green: 0.17, blue: 0.11),
                    Color(red: 0.16, green: 0.10, blue: 0.075)
                ]), startPoint: .zero, endPoint: CGPoint(x: w * 0.64, y: h)))
                context.stroke(outer, with: .color(.black.opacity(0.7)), lineWidth: 1.8)
                context.stroke(railPath(outline, offset: -rail * 0.85), with: .color(inlay.opacity(0.35)), lineWidth: 0.8)
                let bed = railPath(outline, offset: 0)
                var felt = context
                felt.clip(to: bed)
                felt.scaleBy(x: w, y: h)
                felt.fill(Path(CGRect(x: 0, y: 0, width: 1, height: 1)), with: .radialGradient(
                    Gradient(stops: [
                        .init(color: Color(red: 0.17, green: 0.48, blue: 0.41), location: 0),
                        .init(color: Color(red: 0.10, green: 0.37, blue: 0.33), location: 0.45),
                        .init(color: Color(red: 0.033, green: 0.20, blue: 0.21), location: 0.80),
                        .init(color: Color(red: 0.018, green: 0.13, blue: 0.15), location: 1)
                    ]), center: CGPoint(x: 0.40, y: 0.31), startRadius: 0, endRadius: 0.81))
                context.stroke(railPath(outline, offset: -rail * 0.13), with: .color(inlay.opacity(0.72)), lineWidth: 1.1)
                context.stroke(bed, with: .color(.black.opacity(0.62)), lineWidth: 1.5)
                rosette(context: context, center: dialCenter, radius: dial * 0.96)
            }
            if let grain = Self.grain {
                Image(decorative: grain, scale: 1).interpolation(.none)
                    .resizable(resizingMode: .tile).blendMode(.softLight).opacity(0.16)
            }
        }
        .background(LinearGradient(colors: [Color(red: 0.12, green: 0.073, blue: 0.065),
                                            Color(red: 0.19, green: 0.115, blue: 0.09)],
                                   startPoint: .topTrailing, endPoint: .bottomLeading))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func railPath(_ outline: TableFootprint, offset: CGFloat) -> Path {
        let size = outline.size
        let top: CGFloat = -8, bottom = size.height + 8
        let middleWidth = max(1, size.width - 2 * outline.feltInset(atY: size.height / 2))
        func edge(_ y: CGFloat) -> CGFloat {
            let felt = outline.feltInset(atY: y)
            return felt + offset * (size.width - 2 * felt) / middleWidth
        }
        var path = Path()
        path.addLines([CGPoint(x: edge(top), y: top), CGPoint(x: size.width - edge(top), y: top),
                       CGPoint(x: size.width - edge(bottom), y: bottom), CGPoint(x: edge(bottom), y: bottom)])
        path.closeSubpath()
        return path
    }

    private func rosette(context: GraphicsContext, center: CGPoint, radius: CGFloat) {
        var stamp = context
        stamp.translateBy(x: center.x, y: center.y)
        stamp.scaleBy(x: radius, y: radius)
        let thread = GraphicsContext.Shading.color(Color(red: 0.68, green: 0.85, blue: 0.66).opacity(0.18))
        var petal = Path()
        petal.addLines([CGPoint(x: -0.17, y: -0.63), CGPoint(x: -0.13, y: -0.78),
                        CGPoint(x: 0, y: -1), CGPoint(x: 0.13, y: -0.78), CGPoint(x: 0.17, y: -0.63)])
        petal.move(to: CGPoint(x: -0.07, y: -0.75))
        petal.addLine(to: CGPoint(x: 0, y: -0.87))
        petal.addLine(to: CGPoint(x: 0.07, y: -0.75))
        for _ in 0..<12 {
            stamp.stroke(petal, with: thread, lineWidth: 0.011)
            stamp.rotate(by: .degrees(30))
        }
        for r in [CGFloat(0.60), 0.63] {
            stamp.stroke(Path(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)),
                         with: thread, lineWidth: 0.009)
        }
    }

    // A small repeatable grain tile avoids redrawing the felt fibre by fibre when a player acts.
    private static let grain: CGImage? = {
        let side = 96
        var pixels = [UInt8]()
        pixels.reserveCapacity(side * side)
        var seed: UInt32 = 0x514D
        for y in 0..<side {
            for x in 0..<side {
                seed = 1664525 &* seed &+ 1013904223
                let weave = (x + y).isMultiple(of: 3) ? 20 : 0
                pixels.append(UInt8(40 + weave + Int(seed >> 25)))
            }
        }
        guard let source = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                       provider: source, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }()
}
