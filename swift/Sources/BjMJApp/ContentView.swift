import SwiftUI
import BjMJCore
import BjMJGame

struct ContentView: View {
    @State private var session: GameViewModel?
    @State private var atTable = false
    @State private var selectedIndex: Int?

    var body: some View {
        Group {
            if atTable, let session {
                GameTableView(vm: session, selectedIndex: $selectedIndex) {
                    session.leaveTable()
                    atTable = false
                }
            } else {
                ClubHomeView(canResume: session != nil) {
                    if let session {
                        session.returnToTable()
                    } else {
                        session = GameViewModel.forAppLaunch()
                    }
                    atTable = true
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(MahjongPalette.seal)
    }
}

// The clear space between the controls and the hand is the playing area for
// seats and rivers. Resolve it on the full table so it also follows safe areas.
private struct PlayAreaAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private struct GameTableView: View {
    @ObservedObject var vm: GameViewModel
    @Binding var selectedIndex: Int?
    @StateObject private var tileFlight = TileFlight()
    let goHome: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let narrow = geometry.size.width < 610
            let shallow = geometry.size.height < 470
            let inset: CGFloat = shallow ? 6 : (narrow ? 12 : 24)
            let width = max(1, geometry.size.width - 2 * inset)
            let bottomPadding: CGFloat = shallow ? 5 : (narrow ? 10 : 14)
            let safe = geometry.safeAreaInsets
            let viewport = CGSize(width: geometry.size.width + safe.leading + safe.trailing,
                                  height: geometry.size.height + safe.top + safe.bottom)
            let columns = narrow ? 7 : 14
            let spacing: CGFloat = shallow ? 1 : 2
            let maxTile: CGFloat = narrow ? 51 : min(105, geometry.size.height * 0.15)
            let sizeLimit = min(maxTile, width / CGFloat(columns))
            // Even the outermost tiles of a lifted back row must fit on the narrower felt above them.
            let rackDepth = sizeLimit * 1.38 * (narrow ? 2 : 1) + (narrow ? 6 : 0) + min(9, sizeLimit * 0.16)
            let rackTop = viewport.height - safe.bottom - bottomPadding - rackDepth
            let railInset = TableFootprint(size: viewport).feltInset(atY: rackTop) + 3
            let feltWidth = viewport.width - 2 * railInset - abs(safe.leading - safe.trailing)
            let rackWidth = max(1, min(width, feltWidth, CGFloat(columns) * (maxTile + spacing) + 16))
            let tileWidth = min(maxTile, max(1, (rackWidth - CGFloat(columns - 1) * spacing - 12) / CGFloat(columns)))
            VStack(spacing: shallow ? 1 : 5) {
                masthead(width: width)
                Color.clear
                    .anchorPreference(key: PlayAreaAnchor.self, value: .bounds) { $0 }
                    .allowsHitTesting(false)
                rack(tileWidth: tileWidth, columns: columns, spacing: spacing, shallow: shallow)
                    .frame(width: rackWidth)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, inset)
            .padding(.top, shallow ? 2 : 6)
            .padding(.bottom, bottomPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .backgroundPreferenceValue(PlayAreaAnchor.self) { anchor in
            GeometryReader { surface in
                if let anchor {
                    TableScene(vm: vm, playArea: surface[anchor])
                }
            }
            .ignoresSafeArea(.container)
        }
        #if os(iOS)
        .statusBarHidden(true)
        #endif
        .foregroundColor(MahjongPalette.ivory)
        .playerTileFlights(tileFlight, river: vm.discards[vm.humanSeat])
        .onChange(of: vm.selectedCard) { if $0 == nil { selectedIndex = nil } }
        .sheet(isPresented: $vm.showRuleSettings) {
            RuleSettingsView(config: vm.ruleConfig, onSave: vm.saveRuleConfig, onResetScores: vm.resetMatchScores)
        }
        .sheet(isPresented: $vm.showLog) { logbook }
        .sheet(isPresented: $vm.showSettlement) {
            if let settlement = vm.settlement {
                SettlementView(settlement: settlement, result: vm.roundResult,
                               guiCard: vm.guiCardForCurrentGame) { vm.newGame() }
            }
        }
    }

    private func masthead(width: CGFloat) -> some View {
        let compact = width < 780
        return HStack(spacing: compact ? 1 : 8) {
            toolButton("返回首页", "chevron.left", compact: true, action: goHome)
                .accessibilityIdentifier("toolbar.home")
            Text("贵阳捉鸡")
                .font(MahjongPalette.title(compact ? 21 : 25)).tracking(1)
                .foregroundColor(MahjongPalette.ivory)
                .lineLimit(1).minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            toolButton("牌局记录", "list.bullet", compact: compact) { vm.showLog = true }
                .accessibilityIdentifier("toolbar.log")
            toolButton("牌规", "slider.horizontal.3", compact: compact) { vm.showRuleSettings = true }
                .accessibilityIdentifier("toolbar.settings")
            toolButton("新局", "plus", compact: compact) { vm.newGame() }
                .accessibilityIdentifier("toolbar.newGame")
            if vm.settlement != nil {
                choice("返回结算", primary: true) { vm.showSettlement = true }
                    .accessibilityIdentifier("toolbar.settlement")
            } else {
                autoButton
            }
        }
        .padding(.trailing, 4)
    }

    private var autoButton: some View {
        Button { vm.toggleAuto() } label: {
            HStack(spacing: 5) {
                Image(systemName: vm.autoRun ? "pause.fill" : "play.fill").font(.system(size: 9))
                Text(vm.autoRun ? "暂停" : "托管").font(.system(size: 13, weight: .semibold))
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .foregroundColor(vm.autoRun ? MahjongPalette.background : MahjongPalette.gold)
            .background(Capsule().fill(vm.autoRun ? MahjongPalette.gold : MahjongPalette.surface))
            .overlay(Capsule().strokeBorder(MahjongPalette.gold.opacity(0.48), lineWidth: 0.8))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("toolbar.auto")
    }

    private func toolButton(_ title: String, _ symbol: String, compact: Bool, action: @escaping () -> Void) -> some View {
        Button {
            GameAudioFeedback.shared.play(.tap)
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                if !compact { Text(title).font(.system(size: 13, weight: .medium)) }
            }
            .padding(.horizontal, compact ? 0 : 5)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title).help(title)
    }

    private var logbook: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { Text("牌局记录").font(MahjongPalette.title(27)); Spacer(); toolButton("关闭", "xmark", compact: true) { vm.showLog = false } }
            Rectangle().fill(MahjongPalette.ink).frame(height: 1)
            Text(vm.chickenEnabledForCurrentGame ? "本局鸡牌 · 幺鸡、乌骨鸡" : "本局关闭鸡分")
                .font(.subheadline).foregroundColor(MahjongPalette.quietInk)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(vm.log.enumerated().reversed()), id: \.offset) { event in
                        Text(event.element).font(.system(size: 14)).frame(maxWidth: .infinity, alignment: .leading)
                        Rectangle().fill(MahjongPalette.rule).frame(height: 0.5)
                    }
                }
            }
        }
        .padding(22).frame(idealWidth: 400, idealHeight: 440)
        .foregroundColor(MahjongPalette.ink).background(MahjongPalette.paper)
        .preferredColorScheme(.light)
    }

    private func rack(tileWidth: CGFloat, columns: Int, spacing: CGFloat, shallow: Bool) -> some View {
        let hand = vm.playerHands[vm.humanSeat]
        let drawnIndex = vm.lastDrawn?.seat == vm.humanSeat && vm.isHumanTurn
            ? hand.lastIndex(of: vm.lastDrawn?.card ?? 0) : nil
        let order = hand.indices.filter { $0 != drawnIndex } + (drawnIndex.map { [$0] } ?? [])
        // A long hand can offer hu, bao ting, a kong and a discard at once.
        let manyActions = vm.isHumanTurn && [vm.canSelfDrawWin, vm.canDeclareBaoTing, !vm.availableGangs.isEmpty]
            .filter { $0 }.count >= 2
        return VStack(spacing: shallow ? 0 : 3) {
            if columns == 7 && manyActions {
                turnStatus
                actionButtons
            } else {
                HStack(spacing: 6) {
                    turnStatus
                    Spacer(minLength: 0)
                    actionButtons
                }
            }
            VStack(spacing: shallow ? 3 : 6) {
                handRow(Array(order.prefix(columns)), drawnIndex: drawnIndex, tileWidth: tileWidth, spacing: spacing)
                if order.count > columns {
                    handRow(Array(order.dropFirst(columns)), drawnIndex: drawnIndex, tileWidth: tileWidth, spacing: spacing)
                }
            }
            .padding(.top, 6)
        }
    }

    private var turnStatus: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 7) {
                Circle().fill(turnColor).frame(width: 6, height: 6)
                    .shadow(color: turnColor.opacity(0.55), radius: 3)
                Text(turnText)
                    .font(MahjongPalette.title(17)).foregroundColor(MahjongPalette.ivory)
                if vm.calledSeats.contains(vm.humanSeat) {
                    Text("已报听").font(.system(size: 11, weight: .semibold)).foregroundColor(MahjongPalette.gold)
                }
            }
            actionHint
        }
        .padding(.leading, 5)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private func handRow(_ indices: [Int], drawnIndex: Int?, tileWidth: CGFloat, spacing: CGFloat) -> some View {
        let hand = vm.playerHands[vm.humanSeat]
        return HStack(alignment: .bottom, spacing: spacing) {
            ForEach(indices, id: \.self) { index in
                let card = hand[index]
                let isSelected = vm.selectedCard == card && selectedIndex == index
                let suggested = vm.recommendedCard == card && index == (drawnIndex.flatMap { hand[$0] == card ? $0 : nil } ?? hand.firstIndex(of: card))
                let playable = vm.isHumanTurn && !vm.autoRun && (!vm.calledSeats.contains(vm.humanSeat) || index == drawnIndex)
                let tile = MahjongTileView(
                    card: card, selected: isSelected, recommended: suggested,
                    drawn: index == drawnIndex,
                    highlight: vm.availableClaims.contains { $0.card == card && ($0.kind == .peng || $0.kind == .gang) },
                    chicken: vm.chickenEnabledForCurrentGame && ChickenScore.isFixedChicken(card),
                    wildcard: vm.isWildcard(card), tileWidth: tileWidth
                )
                Group {
                    if playable {
                        let select = {
                            if vm.selectedCard == card && selectedIndex == index {
                                tileFlight.discard(card, from: index, in: vm)
                            } else {
                                if vm.selectedCard == card { vm.selectedCard = nil }
                                selectedIndex = index
                                vm.select(card)
                            }
                        }
                        PushableHandTile(tile: tile, width: tileWidth, select: select) { offset in
                            guard vm.isHumanTurn, !vm.autoRun, vm.playerHands[vm.humanSeat] == hand else { return }
                            tileFlight.discard(card, from: index, offset: offset, in: vm)
                        }
                        .id(card)
                        .accessibilityIdentifier("hand.tile.\(index)")
                        .captureRackTile(card: card, index: index, width: tileWidth,
                                         selected: isSelected, suggested: suggested)
                    } else {
                        tile
                    }
                }
            }
        }
    }

    private var turnColor: Color { vm.isHumanTurn || !vm.availableClaims.isEmpty ? MahjongPalette.gold : MahjongPalette.jade }
    private var turnText: String {
        if vm.autoRun { return "托管中" }
        if !vm.availableClaims.isEmpty { return vm.isRobbingGang ? "可抢杠胡" : "请选择应牌" }
        if vm.isHumanTurn { return "轮到你出牌" }
        if vm.phase == .claiming { return "等待应牌" }
        if vm.phase == .gameOver { return "本局结束" }
        return ["你", "下家", "对家", "上家"][vm.currentSeat] + "行牌中"
    }

    private var actionHint: some View {
        let hint = vm.settlement != nil ? "点座位查看弃牌和副露" : vm.availableClaims.first.map { "可应牌 · " + Card.string($0.card) }
            ?? (vm.isHumanTurn ? vm.hintText : vm.log.last ?? "")
        return Text(hint)
            .font(.system(size: 12))
            .foregroundColor(MahjongPalette.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var actionButtons: some View {
        HStack(spacing: 5) {
            if vm.isHumanTurn {
                if vm.canSelfDrawWin { choice("自摸胡", primary: true) { vm.selfDrawWin() }.accessibilityIdentifier("action.hu") }
                if vm.canDeclareBaoTing { choice("报听") { vm.declareBaoTing() } }
                if vm.availableGangs.count == 1, let gang = vm.availableGangs.first {
                    choice(gang.title) { vm.declareGang(gang) }
                } else if !vm.availableGangs.isEmpty {
                    Menu("杠牌") {
                        ForEach(vm.availableGangs) { gang in
                            Button(gang.title) { vm.declareGang(gang) }
                        }
                    }.fixedSize()
                }
                if let card = vm.selectedCard ?? vm.recommendedCard {
                    choice("\(vm.selectedCard == nil ? "打推荐牌" : "打出") · \(Card.string(card))", primary: true) {
                        tileFlight.discard(card, from: vm.selectedCard != nil ? selectedIndex : nil, in: vm)
                    }
                        .accessibilityIdentifier("action.discard")
                }
            }
            ForEach(vm.availableClaims) { claim in
                choice(vm.isRobbingGang ? "抢杠胡" : claim.kind.rawValue, primary: true) { vm.claim(claim) }
            }
            if !vm.availableClaims.isEmpty { choice("过") { vm.passClaim() } }
        }
        .fixedSize()
        .disabled(vm.autoRun)
    }

    private func choice(_ title: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(title.count == 1 ? MahjongPalette.title(22) : .system(size: 14, weight: .semibold))
                .padding(.horizontal, title.count == 1 ? 8 : 12)
                .frame(minWidth: 45, minHeight: 34)
        }
        .buttonStyle(TableKeyStyle(primary: primary))
    }
}

private struct TableKeyStyle: ButtonStyle {
    let primary: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let pressed = configuration.isPressed
        let face = primary
            ? [MahjongPalette.champagne, MahjongPalette.gold, Color(red: 0.77, green: 0.62, blue: 0.38)]
            : [MahjongPalette.surface, MahjongPalette.background]
        return configuration.label
            .foregroundColor(primary ? MahjongPalette.background : MahjongPalette.ivory)
            .background(shape.fill(LinearGradient(colors: face, startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(shape.strokeBorder(primary ? MahjongPalette.champagne.opacity(0.8) : MahjongPalette.goldSoft.opacity(0.65),
                                        lineWidth: 0.8))
            .offset(y: pressed ? 1.5 : 0)
            .background(shape.fill(primary ? Color(red: 0.40, green: 0.28, blue: 0.14) : .black).offset(y: 2))
            .shadow(color: .black.opacity(pressed ? 0.18 : 0.38), radius: pressed ? 0.5 : 1.7, y: 2)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

private struct PushableHandTile: View {
    let tile: MahjongTileView
    let width: CGFloat
    let select: () -> Void
    let discard: (CGSize) -> Void
    @GestureState private var travel = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var commitDistance: CGFloat { width * 1.38 * 0.70 }

    private func pastDiscardLine(_ distance: CGSize) -> Bool {
        -distance.height >= commitDistance && abs(distance.width) <= width * 0.75
    }

    // The touch surface stays on the rack while its tile follows the finger or mouse.
    private func offset(for distance: CGSize) -> CGSize {
        guard !reduceMotion else { return .zero }
        return CGSize(width: max(-width * 0.48, min(width * 0.48, distance.width)),
                      height: max(-width * 1.55, min(0, distance.height)))
    }

    private var liftedTile: some View {
        let progress = reduceMotion ? 0 : max(0, min(1, -travel.height / commitDistance))
        let lateral = reduceMotion ? 0 : max(-1, min(1, travel.width / width))
        return ZStack {
            if progress > 0 {
                Ellipse()
                    .fill(.black.opacity(0.22 * progress))
                    .frame(width: width * 0.9, height: width * 0.18)
                    .blur(radius: width * 0.07)
                    .offset(y: width * 0.55)
                    .accessibilityHidden(true)
            }
            tile
                .rotation3DEffect(.degrees(-21 * progress), axis: (x: 1, y: 0, z: 0),
                                  anchor: .bottom, perspective: 0.5)
                .rotationEffect(.degrees(4 * lateral))
                .scaleEffect(1 + 0.045 * progress)
                .overlay(alignment: .top) {
                    if pastDiscardLine(travel) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(MahjongPalette.background, MahjongPalette.gold)
                            .offset(y: -11)
                            .accessibilityHidden(true)
                    }
                }
                .offset(offset(for: travel))
        }
        .frame(width: tile.drawn ? width + min(12, width * 0.19) : width, height: width * 1.38)
        .contentShape(Rectangle())
    }

    var body: some View {
        let drag = DragGesture(minimumDistance: 7, coordinateSpace: .global)
            .updating($travel) { value, state, _ in state = value.translation }
        #if os(macOS)
        Button(action: select) { liftedTile }
            .buttonStyle(.plain)
            .highPriorityGesture(drag.onEnded { movement in
                if pastDiscardLine(movement.translation) { discard(offset(for: movement.translation)) }
            })
            .zIndex(travel == .zero ? 0 : 1)
        #else
        liftedTile
            .gesture(drag.exclusively(before: TapGesture()).onEnded { result in
                switch result {
                case .first(let movement):
                    if pastDiscardLine(movement.translation) { discard(offset(for: movement.translation)) }
                case .second:
                    select()
                }
            })
            .zIndex(travel == .zero ? 0 : 1)
            .onChange(of: pastDiscardLine(travel)) { armed in
                if armed { TileTouchFeedback.prepareForRelease() }
            }
            .accessibilityRepresentation {
                Button(action: select) { tile }
                    .accessibilityHint("轻点两下选牌，再次轻点两下打出")
            }
        #endif
    }
}

/// 取三座山峰的负形作方印，在浅色纸面上作为牌社标记。
struct MountainSeal: View {
    var body: some View {
        Canvas { ctx, size in
            let scale = min(size.width / 42, size.height / 46)
            ctx.scaleBy(x: scale, y: scale)
            let rect = CGRect(x: 1, y: 1, width: 40, height: 44)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 3), with: .color(MahjongPalette.seal))
            ctx.stroke(Path(roundedRect: rect.insetBy(dx: 3.2, dy: 3.2), cornerRadius: 1), with: .color(MahjongPalette.paper.opacity(0.85)), lineWidth: 1)
            var peaks = Path()
            peaks.move(to: CGPoint(x: 6, y: 32)); peaks.addLine(to: CGPoint(x: 14, y: 20)); peaks.addLine(to: CGPoint(x: 18, y: 24)); peaks.addLine(to: CGPoint(x: 23, y: 15)); peaks.addLine(to: CGPoint(x: 35, y: 32))
            peaks.move(to: CGPoint(x: 12, y: 33)); peaks.addLine(to: CGPoint(x: 15, y: 28)); peaks.addLine(to: CGPoint(x: 17, y: 30))
            peaks.move(to: CGPoint(x: 19, y: 33)); peaks.addLine(to: CGPoint(x: 24, y: 24)); peaks.addLine(to: CGPoint(x: 29, y: 33))
            ctx.stroke(peaks, with: .color(MahjongPalette.ivory), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: 11, y: 11, width: 4.2, height: 4.2)), with: .color(MahjongPalette.ivory))
        }.accessibilityHidden(true)
    }
}

@main
struct MahjongApp: App {
    var body: some Scene {
        WindowGroup("黔山牌社 · 贵阳捉鸡") {
            #if os(macOS)
            ContentView().frame(minWidth: 520, idealWidth: 1140, minHeight: 540, idealHeight: 745)
            #else
            ContentView()
            #endif
        }
    }
}
