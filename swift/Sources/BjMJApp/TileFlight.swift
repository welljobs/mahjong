import SwiftUI
import BjMJCore

// All geometry is in the game view's local space, including inside a resized Mac window.
private let tableSpace = "mahjong.discardFlight"

private struct RackTileFrame: Equatable {
    let card: Int
    let face: CGRect
    let suggested: Bool
}

private struct RackFrames: PreferenceKey {
    static var defaultValue: [Int: RackTileFrame] { [:] }
    static func reduce(value: inout [Int: RackTileFrame], nextValue: () -> [Int: RackTileFrame]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private struct LandingAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private struct FlyingRiverIndex: EnvironmentKey {
    static let defaultValue: Int? = nil
}

extension EnvironmentValues {
    var flyingRiverIndex: Int? {
        get { self[FlyingRiverIndex.self] }
        set { self[FlyingRiverIndex.self] = newValue }
    }
}

@MainActor
final class TileFlight: ObservableObject {
    struct Trip {
        let id = UUID()
        let card: Int
        let index: Int
        let source: CGRect
        let chicken: Bool
        let chargingChicken: Bool
        let wildcard: Bool
    }
    fileprivate static let duration: TimeInterval = 0.31
    @Published fileprivate(set) var active: Trip?
    fileprivate var rack: [Int: RackTileFrame] = [:]

    func discard(_ card: Int, from index: Int?, offset: CGSize = .zero, in vm: GameViewModel) {
        let source: RackTileFrame?
        if let index {
            source = rack[index]
        } else {
            source = rack.values.first { $0.suggested && $0.card == card }
        }
        let count = vm.discards[vm.humanSeat].count
        vm.play(card)
        let river = vm.discards[vm.humanSeat]
        guard river.count == count + 1, river.last == card,
              let source, source.card == card, !source.face.isEmpty else { return }
        active = Trip(card: card, index: count,
                      source: source.face.offsetBy(dx: offset.width, dy: offset.height),
                      chicken: vm.chickenEnabledForCurrentGame && ChickenScore.isFixedChicken(card),
                      chargingChicken: vm.isChargingChickenDiscard(seat: vm.humanSeat, index: count),
                      wildcard: vm.isWildcard(card))
    }

    fileprivate func finish(_ trip: Trip) {
        if active?.id == trip.id { active = nil }
    }
}

extension View {
    func captureRackTile(card: Int, index: Int, width: CGFloat, selected: Bool, suggested: Bool) -> some View {
        background(GeometryReader { proxy in
            let bounds = proxy.frame(in: .named(tableSpace))
            // The drawn tile's layout box includes an extra gap at its leading edge.
            let face = CGRect(x: bounds.maxX - width,
                              y: bounds.minY - (selected ? min(9, width * 0.16) : 0),
                              width: width, height: width * 1.38)
            Color.clear.preference(key: RackFrames.self, value: [index: RackTileFrame(
                card: card, face: face, suggested: suggested
            )])
        })
    }

    func flightDestination(_ inFlight: Bool) -> some View {
        opacity(inFlight ? 0 : 1)
            .anchorPreference(key: LandingAnchor.self, value: .bounds) { inFlight ? $0 : nil }
    }

    func playerTileFlights(_ flight: TileFlight, river: [Int]) -> some View {
        modifier(FlightLayer(flight: flight, river: river))
    }
}

private struct FlightLayer: ViewModifier {
    @ObservedObject var flight: TileFlight
    let river: [Int]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let trip = flight.active.flatMap { candidate in
            !reduceMotion && river.indices.last == candidate.index && river.last == candidate.card ? candidate : nil
        }
        let interrupted = trip == nil ? flight.active : nil
        content
            .environment(\.flyingRiverIndex, trip?.index)
            .onPreferenceChange(RackFrames.self) { flight.rack = $0 }
            .overlayPreferenceValue(LandingAnchor.self) { anchor in
                GeometryReader { proxy in
                    ZStack {
                        if let trip {
                            if let anchor, !proxy[anchor].isEmpty {
                                AirborneTile(trip: trip, end: proxy[anchor]) { flight.finish(trip) }
                                    .id(trip.id)
                            } else {
                                // An offscreen or removed discard still needs to become visible.
                                Color.clear.task(id: trip.id) {
                                    do { try await Task.sleep(nanoseconds: 350_000_000) } catch { return }
                                    flight.finish(trip)
                                }
                            }
                        }
                    }
                    .onChange(of: proxy.size) { _ in flight.active = nil }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .coordinateSpace(name: tableSpace)
            .task(id: interrupted?.id) {
                if let interrupted { flight.finish(interrupted) }
            }
            .onDisappear { flight.active = nil }
    }
}

private struct AirborneTile: View {
    let trip: TileFlight.Trip
    let end: CGRect
    let finish: () -> Void
    @State private var start: TimeInterval?

    var body: some View {
        TimelineView(.animation) { _ in
            let elapsed = start.map { ProcessInfo.processInfo.systemUptime - $0 } ?? 0
            let t = CGFloat(min(1, max(0, elapsed / TileFlight.duration)))
            let u = 1 - (1 - t) * (1 - t)
            let arch = 4 * u * (1 - u)
            let dx = end.midX - trip.source.midX, dy = end.midY - trip.source.midY
            let height = min(65, hypot(dx, dy) * 0.20) * arch
            let width = trip.source.width + (end.width - trip.source.width) * u
            MahjongTileView(card: trip.card, small: u >= 0.5, chicken: trip.chicken,
                           chargingChicken: trip.chargingChicken, wildcard: trip.wildcard,
                           tileWidth: trip.source.width)
                .scaleEffect(width / trip.source.width)
                .rotation3DEffect(.degrees(Double(-53 * arch)), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                .rotationEffect(.degrees(Double(max(-9, min(9, dx / 22)) * arch)))
                .shadow(color: .black.opacity(0.22 * arch), radius: 5 * arch, x: 0, y: height * 0.38)
                .position(x: trip.source.midX + dx * u, y: trip.source.midY + dy * u - height)
                .task(id: t >= 1) {
                    // Start at the mounted source and release the real tile only after drawing the landing.
                    if t >= 1 { finish() }
                    else if start == nil { start = ProcessInfo.processInfo.systemUptime }
                }
        }
    }
}
