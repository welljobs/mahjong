import SwiftUI
import BjMJCore
import BjMJGame

private enum Paper {
    static let page = Color(red: 0.966, green: 0.948, blue: 0.899)
    static let ink = Color(red: 0.091, green: 0.159, blue: 0.212)
    static let quiet = Color(red: 0.337, green: 0.351, blue: 0.348)
    static let rule = ink.opacity(0.22)
    static let seal = Color(red: 0.624, green: 0.214, blue: 0.152)
    static let positive = Color(red: 0.126, green: 0.359, blue: 0.302)
    static let heading = Font.custom("Songti SC", size: 30, relativeTo: .largeTitle).weight(.bold)
}

private struct SheetRule: View {
    var body: some View {
        Rectangle().fill(Paper.rule).frame(height: 1).accessibilityHidden(true)
    }
}

private struct SheetHeading: View {
    let title: String
    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(Paper.seal).frame(width: 4, height: 18)
            Text(title).font(Paper.heading)
            Spacer()
        }
        .accessibilityAddTraits(.isHeader)
    }
}

private struct PaperAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline)
            .padding(.horizontal, 18).padding(.vertical, 11)
            .foregroundColor(Paper.page)
            .background(Paper.ink.opacity(configuration.isPressed ? 0.70 : 1),
                        in: RoundedRectangle(cornerRadius: 4))
    }
}

private struct SectionHeading: View {
    let title: String
    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.custom("Songti SC", size: 19, relativeTo: .headline).weight(.bold))
            SheetRule()
        }
        .padding(.bottom, 2)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct PaperLine: View {
    let title: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(detail).font(.subheadline).foregroundColor(Paper.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct SheetSize: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        content.frame(minWidth: 440, idealWidth: 580, maxWidth: 660,
                      minHeight: 400, idealHeight: 570, maxHeight: 700)
        #else
        content.frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
    }
}

struct RuleSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RuleConfig
    @State private var showManual = false
    @State private var showReset = false
    let onSave: (RuleConfig) -> Void
    let onResetScores: () -> Void

    init(config: RuleConfig, onSave: @escaping (RuleConfig) -> Void, onResetScores: @escaping () -> Void) {
        _draft = State(initialValue: config)
        self.onSave = onSave
        self.onResetScores = onResetScores
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetHeading(title: "玩法设置").padding(.horizontal, 22).padding(.top, 22)
            HStack(spacing: 22) {
                tab("牌局设置", manual: false)
                tab("玩法手册", manual: true)
                Spacer()
            }
            .padding(.horizontal, 22).padding(.top, 12)
            SheetRule()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if showManual { manual } else { controls }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(showManual)
            }
            SheetRule()
            HStack {
                Button("取消") {
                    GameAudioFeedback.shared.play(.tap)
                    dismiss()
                }
                .buttonStyle(.plain).padding(.vertical, 8)
                Spacer()
                Button("保存设置") {
                    GameAudioFeedback.shared.play(.tap)
                    onSave(draft)
                    dismiss()
                }
                .buttonStyle(PaperAction())
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
        .foregroundColor(Paper.ink).background(Paper.page).tint(Paper.ink)
        .preferredColorScheme(.light)
        .modifier(SheetSize())
        .alert("清零累计分数？", isPresented: $showReset) {
            Button("取消", role: .cancel) { }
            Button("清零", role: .destructive) { onResetScores() }
        } message: { Text("四个座位的累计分数会清零，当前牌局将继续。") }
    }

    private func tab(_ title: String, manual: Bool) -> some View {
        Button { showManual = manual } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .foregroundColor(showManual == manual ? Paper.ink : Paper.quiet)
                .padding(.vertical, 9)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(showManual == manual ? Paper.seal : .clear).frame(height: 3)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(showManual == manual ? .isSelected : [])
    }

    @ViewBuilder private var controls: some View {
        Text("保存后从下一局生效。").font(.subheadline).foregroundColor(Paper.quiet)
        toggle("平胡必须自摸", "有通行证时仍可点炮", $draft.pingHuNeedsSelfDraw)
        SheetRule()
        toggle("一炮多响", "多位玩家可分别选择胡同一张牌", $draft.multiWinEnabled)
        SheetRule()
        toggle("鸡分", "结算普通鸡、冲鸡、责任鸡和包鸡", $draft.chickenEnabled, id: "settings.chicken")
        SheetRule()
        HStack {
            Text("癞子牌").font(.headline)
            Spacer()
            Picker("癞子牌", selection: $draft.guiCard) {
                Text("关闭").tag(0)
                ForEach(1...Card.count, id: \.self) { Text(Card.string($0)).tag($0) }
            }
            .labelsHidden().pickerStyle(.menu).frame(maxWidth: 132)
            .onChange(of: draft.guiCard) { _ in GameAudioFeedback.shared.play(.tap) }
        }
        SectionHeading(title: "本机记录").padding(.top, 6)
        Button { showReset = true } label: {
            Label("清零累计分数", systemImage: "arrow.counterclockwise")
                .font(.subheadline.weight(.semibold)).foregroundColor(Paper.seal)
                .padding(.vertical, 5)
        }.buttonStyle(.plain)
    }

    private func toggle(_ title: String, _ detail: String, _ value: Binding<Bool>, id: String? = nil) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundColor(Paper.quiet)
            }
            Spacer(minLength: 4)
            Toggle(title, isOn: value)
                .labelsHidden().toggleStyle(.switch).tint(Paper.positive)
                .accessibilityHint(detail)
                .accessibilityIdentifier(id ?? title)
                .onChange(of: value.wrappedValue) { _ in GameAudioFeedback.shared.play(.tap) }
        }
    }

    @ViewBuilder private var manual: some View {
        Group {
            SectionHeading(title: "行牌与通行证")
            PaperLine(title: "用牌与行牌", detail: "万、筒、条各一至九，共 108 张。可以碰、杠、自摸，也可抢杠胡。手里有三张同牌，别人打出第四张时，可选碰、明杠或过。")
            PaperLine(title: "点炮与报听", detail: "暗杠、明杠或补杠都算通行证。平胡默认须有通行证才能接普通点炮。报听玩家打出的牌，其他听牌玩家可以胡。")
            PaperLine(title: "素瓜豆", detail: "平胡自摸且没有鸡分、豆分时，每家按清一色付 25 分。")
            SectionHeading(title: "牌型分")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 20)], spacing: 9) {
                ForEach(BjPattern.allCases, id: \.self) { pattern in
                    HStack {
                        Text(pattern.rawValue)
                        Spacer()
                        Text("\(pattern.points)").monospacedDigit().foregroundColor(Paper.seal)
                    }
                    .font(.subheadline.weight(.medium)).accessibilityElement(children: .combine)
                }
            }
            Text("地龙以五对加一组碰，听该碰牌的第四张。").font(.footnote).foregroundColor(Paper.quiet)
            SectionHeading(title: "额外分")
            PaperLine(title: "天胡、原报或杀原报", detail: "各加 50 分。原报即报听，胡报听者打出的牌为杀原报。")
            PaperLine(title: "报听或杀报、热炮、杠开、抢杠", detail: "各加 25 分。")
        }
        Group {
            SectionHeading(title: "鸡与豆")
            PaperLine(title: "鸡牌", detail: "一条为幺鸡，八筒为乌骨鸡，各 2 分。听牌后，手牌、弃牌和副露中的鸡均计分。胡牌时翻开牌墙第一张为本鸡，同花色顺位加一为翻牌鸡，九回到一。")
            PaperLine(title: "冲锋鸡与责任鸡", detail: "幺鸡、乌骨鸡各自首只打出的牌，未被碰、杠时作冲锋鸡收 4 分。任一种首鸡被碰、杠后，按该牌的打出者和碰、杠者结算责任分，双方至少一人听牌才计分。双方都听时，首鸡打出者付给碰、杠者。金鸡使鸡分乘三。")
            PaperLine(title: "包鸡", detail: "未听牌者打出或副露的鸡，由每位听牌者收取对应鸡分。冲锋鸡和责任鸡按各自分值结算。")
            PaperLine(title: "明豆、转弯豆、闷豆", detail: "每份 5 分。明豆由打出者付，转弯豆和闷豆由其余三家各付一份。")
            PaperLine(title: "黄庄查叫", detail: "黄庄后鸡、豆均不计分。未听牌者向每位听牌者赔付其最高听牌牌型分；四家全听或全未听时均为零分。")
            SectionHeading(title: "碰杠鸡牌的付款")
            PaperLine(title: "幺鸡或乌骨鸡", detail: "普通杠鸡每家付 8 分，金鸡付 24 分。含首打责任鸡的杠组，责任方付 10 分、其余各付 8 分，金鸡分别付 30 分和 24 分。只碰未杠的责任鸡组，责任方付 8 分、其余各付 6 分，金鸡乘三。")
            PaperLine(title: "点豆、闷豆与爬坡豆", detail: "直杠首鸡按责任鸡计，另收明豆。暗杠鸡牌按普通鸡计，另收闷豆。碰走首鸡后再补杠按责任鸡计，另收转弯豆。")
            PaperLine(title: "补杠被抢", detail: "原碰的三张仍归碰牌者。被抢的第四张若是鸡，每位抢杠胡的玩家各按一张手牌鸡收分，金鸡照常乘三。此次补杠不收转弯豆。")
        }
        Text("贵州报牌与喊牌语音来自腾讯《欢乐麻将》。")
            .font(.footnote).foregroundColor(Paper.quiet)
    }
}

struct SettlementView: View {
    @Environment(\.dismiss) private var dismiss
    let settlement: Settlement
    let result: GameEvent?
    var guiCard: Int = 0
    let onNewGame: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                resultHeader
                VStack(alignment: .leading, spacing: 17) {
                    if !settlement.notes.isEmpty {
                        ForEach(Array(settlement.notes.enumerated()), id: \.offset) { _, note in
                            Text(note).font(.footnote).foregroundColor(Paper.quiet)
                        }
                    }
                    if !settlement.winners.isEmpty {
                        SectionHeading(title: "牌型与收款")
                        ForEach(settlement.winners, id: \.seat) { winner in winnerRow(winner) }
                    }
                    if !settlement.revealedPlayers.isEmpty {
                        SectionHeading(title: "四家明牌")
                        ForEach(settlement.revealedPlayers, id: \.seat) { reveal in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(seatName(reveal.seat)).font(.headline)
                                tiles("手牌", reveal.hand)
                                if !reveal.exposedMelds.isEmpty { tiles("副露", reveal.exposedMelds) }
                            }
                        }
                    }
                    details
                }
                .padding(22).frame(maxWidth: .infinity, alignment: .leading)
            }
            SheetRule()
            HStack {
                Button { dismiss() } label: {
                    Label("查看牌桌", systemImage: "eye")
                        .font(.headline)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                Button {
                    GameAudioFeedback.shared.play(.tap)
                    onNewGame()
                } label: { Label("再来一局", systemImage: "arrow.right") }
                .buttonStyle(PaperAction())
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
        .foregroundColor(Paper.ink).background(Paper.page)
        .preferredColorScheme(.light).modifier(SheetSize())
    }

    private var resultHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                if let result, result.kind == .hu, Card.suit(of: result.card) != nil {
                    MahjongTileView(card: result.card, wildcard: result.card == guiCard, tileWidth: 36)
                        .accessibilityLabel("胡牌张 " + Card.string(result.card)
                                            + (result.card == guiCard ? "，癞子" : ""))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("本局结算").font(.subheadline.weight(.medium))
                        .foregroundColor(MahjongPalette.secondaryText)
                    Text(resultTitle).font(MahjongPalette.title(29))
                        .foregroundColor(MahjongPalette.champagne)
                }.accessibilityAddTraits(.isHeader)
                Spacer()
                if result?.kind == .hu {
                    Text(seatNames(settlement.winners.map(\.seat)) + "胡牌")
                        .font(.subheadline).foregroundColor(MahjongPalette.ivory)
                }
            }
            Rectangle().fill(MahjongPalette.goldSoft.opacity(0.55)).frame(height: 0.75)
            scoreBoard
        }
        .padding(.horizontal, 22).padding(.vertical, 17)
        .background(LinearGradient(colors: [MahjongPalette.surface, MahjongPalette.background],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private var resultTitle: String {
        guard let result else { return "四家得分" }
        if result.kind == .drawGame { return "黄牌查叫" }
        return result.text == WinKind.discard.rawValue ? "点炮胡" : result.text
    }

    private var scoreBoard: some View {
        let changes = settlement.scoreChanges
        return HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { seat in
                let change = changes[seat, default: 0]
                let signedScore = change > 0 ? "+\(change)" : "\(change)"
                VStack(spacing: 3) {
                    Text(seatName(seat)).font(.subheadline.weight(.medium)).foregroundColor(MahjongPalette.secondaryText)
                    Text(signedScore)
                        .font(.system(size: 27, weight: .semibold, design: .serif)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.55)
                        .foregroundColor(change > 0 ? MahjongPalette.champagne : MahjongPalette.ivory)
                }
                .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                .accessibilityLabel(seatName(seat))
                .accessibilityValue(signedScore)
                .accessibilityIdentifier("score.net.\(seat)")
                if seat < 3 { Rectangle().fill(MahjongPalette.goldSoft.opacity(0.35)).frame(width: 1, height: 32) }
            }
        }
    }

    private func winnerRow(_ winner: SeatSettlement) -> some View {
        let payers = settlement.loserSeats.filter { $0 != winner.seat }.sorted()
        let payout = settlement.pointsPayout(for: winner)
        let extras = winner.extras.sorted { $0.key.rawValue < $1.key.rawValue }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(seatName(winner.seat)) · \(winner.pattern.rawValue)").font(.headline)
                Spacer()
                Text("收 \(payout + winner.douScore + winner.chickenScore) 分")
                    .font(.headline.monospacedDigit()).foregroundColor(Paper.positive)
            }
            Text("牌型每家 \(winner.patternPoints) 分 × \(payers.count) 家").font(.subheadline)
            if !extras.isEmpty {
                Text("每家加分  " + extras.map { "\($0.key.rawValue) +\($0.value)" }.joined(separator: "、"))
                    .font(.subheadline)
            }
            Text("牌型及额外 \(payout)  ·  豆 \(winner.douScore)  ·  鸡 \(winner.chickenScore)")
                .font(.footnote.monospacedDigit()).foregroundColor(Paper.quiet)
            Text("牌型付款  " + seatNames(payers)).font(.footnote).foregroundColor(Paper.quiet)
        }
        .padding(.bottom, 3)
    }

    private func tiles(_ title: String, _ cards: [Int]) -> some View {
        HStack(spacing: 7) {
            Text(title).font(.footnote).foregroundColor(Paper.quiet)
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(spacing: 3) {
                    ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                        MahjongTileView(card: card, small: true, wildcard: card == guiCard)
                    }
                }.padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder private var details: some View {
        if !settlement.douDetails.isEmpty || !settlement.chickenDetails.isEmpty {
            SectionHeading(title: "豆与鸡的往来")
            ForEach(Array(settlement.douDetails.enumerated()), id: \.offset) { _, record in
                transfer("\(record.kind.rawValue) · \(Card.string(record.card))",
                         owner: record.seat, payers: record.payerSeats, perPayer: record.kind.points)
            }
            ForEach(Array(settlement.chickenDetails.enumerated()), id: \.offset) { _, record in
                transfer("\(record.displayKind) · \(Card.string(record.card))",
                         owner: record.ownerSeat, payers: record.payerSeats, perPayer: record.points)
            }
        }
    }

    private func transfer(_ title: String, owner: Int, payers: [Int], perPayer: Int) -> some View {
        PaperLine(title: title, detail: "\(seatName(owner))收 \(payers.count * perPayer) 分，\(seatNames(payers.sorted()))各付 \(perPayer) 分")
    }

    private func seatName(_ seat: Int) -> String {
        switch seat {
        case 0: return "你"
        case 1: return "下家"
        case 2: return "对家"
        case 3: return "上家"
        default: return "座位 \(seat)"
        }
    }
    private func seatNames(_ seats: [Int]) -> String {
        seats.isEmpty ? "未记录" : seats.map(seatName).joined(separator: "、")
    }
}
