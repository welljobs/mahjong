import Foundation
import SwiftUI
import BjMJCore
import BjMJGame

@MainActor
protocol TableAudioPlaying: AnyObject {
    func play(_ cue: GameSoundCue)
    func playEvents(_ events: [TableSoundEvent])
    func resetEvents()
}

extension GameAudioFeedback: TableAudioPlaying {}

/// SwiftUI 单一状态源：包装 GameEngine，驱动 UI 刷新。
@MainActor
final class GameViewModel: ObservableObject {
    @Published var phase: GamePhase = .dealing
    @Published var currentSeat = 0
    @Published var dealerSeat = 0
    @Published var playerScores: [Int] = [0, 0, 0, 0]
    @Published var remainingTiles = 0
    @Published var playerHands: [[Int]] = [[], [], [], []]
    @Published var melds: [[Meld]] = [[], [], [], []]
    @Published var discards: [[Int]] = [[], [], [], []]
    @Published var lastDiscard: (seat: Int, card: Int)?
    @Published var lastDrawn: (seat: Int, card: Int)?
    @Published var calledSeats: Set<Int> = []
    @Published var availableClaims: [ClaimOption] = []
    @Published var availableGangs: [GangOption] = []
    @Published var isRobbingGang = false
    @Published var settlement: Settlement?
    @Published var showSettlement = false
    @Published var ruleConfig = RuleConfig()
    @Published var showRuleSettings = false
    @Published var log: [String] = []
    @Published var selectedCard: Int?
    @Published var showLog = false
    @Published var autoRun = false
    @Published var recommendedCard: Int? = nil
    @Published var hintText: String = ""

    private var engine: GameEngine!
    private var policy = RuleBasedPolicy()
    private var autoTimer: Timer?
    private var pendingComputerStep: Task<Void, Never>?
    private var tableSuspended = false
    private var feedbackEventCount = 0
    private let tableAudio: TableAudioPlaying
    private var matchScores = [0, 0, 0, 0]
    private var appliedSettlement = false
    private let defaults: UserDefaults
    private let scoresKey = "MahjongGuizhou.matchScores"
    private let rulesKey = "MahjongGuizhou.ruleConfig"
    private let dealerKey = "MahjongGuizhou.nextDealer"
    private let aiAdvanceStepLimit: Int
    private let computerStepDelay: UInt64
    private let newGameSeed: UInt64?

    let humanSeat = 0

    #if DEBUG
    private static func prepareFourWanRivers(_ engine: GameEngine) {
        // Keep each starting hand intact by discarding the latest draw for ten full rounds.
        for _ in 0..<40 {
            guard let drawn = engine.lastDrawn?.card, engine.discard(drawn) else {
                preconditionFailure("Expected a playable draw in the four-wan fixture")
            }
            while engine.phase == .claiming {
                precondition(engine.passNextAvailableClaim())
            }
            engine.drawTile()
        }
    }
    #endif

    static func forAppLaunch() -> GameViewModel {
        var defaults = UserDefaults.standard
        var opening: GameEngine?
        var nextSeed: UInt64?
        #if DEBUG
        if let scenario = ProcessInfo.processInfo.environment["QIANSHAN_UI_TEST_SCENARIO"],
           ["deal", "selfDraw", "claimEightDots", "opponentKongsFourWan", "opponentWinsKongFourWan",
            "wildcardOneWan", "wildcardChicken"].contains(scenario) {
            let suite = "com.qianshan.mahjong.ui-tests"
            defaults = UserDefaults(suiteName: suite)!
            defaults.removePersistentDomain(forName: suite)
            let engine: GameEngine
            var config = RuleConfig()
            if scenario == "wildcardOneWan" { config.guiCard = 1 }
            if scenario == "wildcardChicken" { config.guiCard = ChickenScore.yaoJi }
            switch scenario {
            case "claimEightDots": engine = GameEngine(seed: 1871, dealer: 2)
            case "opponentKongsFourWan": engine = GameEngine(seed: 212)
            case "opponentWinsKongFourWan": engine = GameEngine(seed: 197627)
            case "wildcardChicken": engine = GameEngine(config: config, seed: 212)
            default: engine = GameEngine(config: config, seed: 777)
            }
            engine.deal()
            if scenario == "wildcardOneWan" {
                // Three opponents expose a wildcard; the human retains one for a winning hand.
                for seat in 0..<4 {
                    let card = seat == 0 ? 2 : 1
                    var hand = engine.players[seat].hand
                    hand[0] = card
                    engine.setHand(hand, seat: seat)
                    precondition(engine.discard(card))
                    while engine.phase == .claiming { precondition(engine.passNextAvailableClaim()) }
                    engine.drawTile()
                }
            }
            if (scenario == "selfDraw" || scenario == "wildcardOneWan"), let drawn = engine.lastDrawn?.card {
                engine.setHand([1,2,3, 4,5,6, 10,11,12, 19,20,21, drawn,drawn], seat: 0)
            } else if scenario == "claimEightDots" {
                _ = engine.discard(ChickenScore.wuGuJi)
            } else if scenario == "opponentKongsFourWan" || scenario == "opponentWinsKongFourWan"
                        || scenario == "wildcardChicken" {
                prepareFourWanRivers(engine)
            }
            // Keep the hand after settlement reproducible as well as the opening deal.
            opening = engine
            nextSeed = 777
        }
        #endif
        return GameViewModel(defaults: defaults, engine: opening, aiAdvanceStepLimit: 1,
                             computerStepDelay: 480_000_000, newGameSeed: nextSeed)
    }

    init(defaults: UserDefaults = .standard, engine: GameEngine? = nil,
         aiAdvanceStepLimit: Int = 12, computerStepDelay: UInt64 = 0, newGameSeed: UInt64? = nil,
         tableAudio: TableAudioPlaying? = nil) {
        self.defaults = defaults
        self.computerStepDelay = computerStepDelay
        self.aiAdvanceStepLimit = max(1, aiAdvanceStepLimit)
        self.newGameSeed = newGameSeed
        self.tableAudio = tableAudio ?? GameAudioFeedback()
        if let scores = defaults.array(forKey: scoresKey) as? [Int], scores.count == 4 {
            matchScores = scores
        }
        if let saved = defaults.dictionary(forKey: rulesKey) {
            var config = RuleConfig()
            if let value = saved["pingHuNeedsSelfDraw"] as? Bool { config.pingHuNeedsSelfDraw = value }
            if let value = saved["guiCard"] as? Int, (0...Card.count).contains(value) { config.guiCard = value }
            if let value = saved["suGuaDouBonus"] as? Int, value >= 0 { config.suGuaDouBonus = value }
            if let value = saved["chickenEnabled"] as? Bool { config.chickenEnabled = value }
            if let value = saved["multiWinEnabled"] as? Bool { config.multiWinEnabled = value }
            ruleConfig = config
        }
        if let engine {
            self.engine = engine
            feedbackEventCount = engine.events.count
            if engine.phase == .dealing { engine.deal() }
            advanceAI()
        } else {
            newGame()
        }
    }

    func newGame(seed: UInt64? = nil) {
        pendingComputerStep?.cancel()
        stopAutoTimer()
        tableAudio.resetEvents()
        let savedDealer = defaults.integer(forKey: dealerKey)
        let nextDealer = engine?.dealerSeat ?? ((0..<4).contains(savedDealer) ? savedDealer : 0)
        engine = GameEngine(config: ruleConfig, seed: seed ?? newGameSeed, dealer: nextDealer)
        policy = RuleBasedPolicy(config: ruleConfig)
        appliedSettlement = false
        engine.deal()
        feedbackEventCount = 0
        showSettlement = false
        settlement = nil
        selectedCard = nil
        availableClaims = []
        autoRun = false
        advanceAI()
    }

    func saveRuleConfig(_ config: RuleConfig) {
        ruleConfig = config
        defaults.set([
            "pingHuNeedsSelfDraw": config.pingHuNeedsSelfDraw,
            "guiCard": config.guiCard,
            "suGuaDouBonus": config.suGuaDouBonus,
            "chickenEnabled": config.chickenEnabled,
            "multiWinEnabled": config.multiWinEnabled
        ], forKey: rulesKey)
    }

    func resetMatchScores() {
        matchScores = [0, 0, 0, 0]
        playerScores = matchScores
        defaults.set(matchScores, forKey: scoresKey)
    }

    // MARK: - 玩家操作

    func play(_ card: Int) {
        guard engine.phase == .discarding, engine.currentSeat == humanSeat else { return }
        if engine.discard(card) {
            #if os(iOS)
            TileTouchFeedback.released()
            #endif
            selectedCard = nil
            sync()
            advanceAI()
        }
    }

    func claim(_ option: ClaimOption) {
        guard engine.phase == .claiming else { return }
        if engine.apply(claim: option) {
            sync()
            advanceAI()
        }
    }

    func declareGang(_ option: GangOption) {
        guard engine.phase == .discarding, engine.currentSeat == humanSeat else { return }
        let succeeded = option.kind == .buGang
            ? engine.declareBuGang(seat: humanSeat, card: option.card)
            : engine.declareGang(seat: humanSeat, card: option.card)
        guard succeeded else { return }
        selectedCard = nil
        sync()
        advanceAI()
    }

    func passClaim() {
        guard engine.phase == .claiming else { return }
        guard engine.passClaim(seat: humanSeat) else { return }
        tableAudio.playEvents([.effect(.pass)])
        sync()
        advanceAI()
    }

    var canDeclareBaoTing: Bool {
        engine.canDeclareBaoTing(seat: humanSeat)
    }

    var canSelfDrawWin: Bool {
        engine.canWin(seat: humanSeat, kind: .selfDraw)
    }

    func selfDrawWin() {
        guard engine.selfDrawWin(seat: humanSeat) else { return }
        sync()
    }

    func declareBaoTing() {
        guard engine.declareBaoTing(seat: humanSeat) else { return }
        sync()
    }

    func toggleAuto() {
        pendingComputerStep?.cancel()
        autoRun.toggle()
        if autoRun {
            selectedCard = nil
            autoPlayStep()
            if autoRun {
                autoTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
                    Task { @MainActor in self?.autoPlayStep() }
                }
            }
        } else {
            stopAutoTimer()
            // 暂停托管后仍需推进电脑回合，直到再次轮到玩家操作。
            advanceAI()
        }
    }

    func leaveTable() {
        pendingComputerStep?.cancel()
        tableSuspended = true
        autoRun = false
        stopAutoTimer()
        tableAudio.resetEvents()
    }

    func returnToTable() {
        guard tableSuspended else { return }
        tableSuspended = false
        if !isHumanTurn && availableClaims.isEmpty && phase != .gameOver {
            advanceAI()
        }
    }

    // MARK: - 推进

    private func advanceAI() {
        // Give the player a frame to see the previous discard or meld before the next seat acts.
        advanceComputer(upTo: computerStepDelay == 0 ? aiAdvanceStepLimit : 0)
    }

    private var needsComputerAction: Bool {
        switch engine.phase {
        case .drawing: return true
        case .discarding: return engine.currentSeat != humanSeat
        case .claiming: return !engine.collectClaims().contains { $0.seat == humanSeat }
        default: return false
        }
    }

    private func advanceComputer(upTo limit: Int) {
        guard !tableSuspended, !autoRun else { return }
        for _ in 0..<limit {
            guard needsComputerAction else { break }
            switch engine.phase {
            case .claiming: stepClaim()
            case .drawing: engine.drawTile()
            case .discarding: stepDiscard()
            default: break
            }
        }

        sync()
        guard needsComputerAction else { return }
        let delay = computerStepDelay
        pendingComputerStep?.cancel()
        pendingComputerStep = Task { @MainActor [weak self] in
            if delay > 0 {
                do { try await Task.sleep(nanoseconds: delay) } catch { return }
            }
            guard !Task.isCancelled, let self else { return }
            self.pendingComputerStep = nil
            self.advanceComputer(upTo: self.aiAdvanceStepLimit)
        }
    }

    private func stepDiscard() {
        let seat = engine.currentSeat
        let hand = engine.players[seat].hand
        if engine.canWin(seat: seat, kind: .selfDraw),
           engine.selfDrawWin(seat: seat) { return }
        if seat != humanSeat, let gang = engine.gangOptions(seat: seat).first {
            if gang.kind == .buGang {
                _ = engine.declareBuGang(seat: seat, card: gang.card)
            } else {
                _ = engine.declareGang(seat: seat, card: gang.card)
            }
            return
        }
        if engine.canDeclareBaoTing(seat: seat) {
            _ = engine.declareBaoTing(seat: seat)
        }
        let discardCard = engine.players[seat].isCalled
            ? engine.lastDrawn?.card
            : policy.chooseDiscard(
                hand: hand, guiCard: engine.config.guiCard, melds: strategyMelds(for: seat)
            )
        if let card = discardCard {
            if !engine.discard(card), !engine.players[seat].isCalled,
               let fallback = hand.last {
                _ = engine.discard(fallback)
            }
        } else if !engine.players[seat].isCalled, let fallback = hand.last {
            _ = engine.discard(fallback)
        }
    }

    private func stepClaim() {
        let claims = engine.collectClaims()
        if let hu = claims.first(where: { $0.kind == .hu }) {
            _ = engine.apply(claim: hu)
        } else if let gang = claims.first(where: { $0.kind == .gang }),
                  policy.shouldGang(hand: engine.players[gang.seat].hand, gangCard: gang.card,
                                    guiCard: engine.config.guiCard, fromDiscard: true) {
            _ = engine.apply(claim: gang)
        } else if let peng = claims.first(where: { $0.kind == .peng }),
                  policy.shouldPeng(
                    hand: engine.players[peng.seat].hand,
                    pairCard: peng.card,
                    guiCard: engine.config.guiCard,
                    melds: strategyMelds(for: peng.seat)
                  ) {
            _ = engine.apply(claim: peng)
        } else {
            _ = engine.passNextAvailableClaim()
        }
    }

    private func autoPlayStep() {
        guard autoRun, !tableSuspended else { return }
        guard engine.phase != .gameOver else {
            autoRun = false
            stopAutoTimer()
            return
        }
        switch engine.phase {
        case .discarding: stepDiscard()
        case .claiming: stepClaim()
        case .drawing: engine.drawTile()
        default: break
        }
        sync()
    }

    private func stopAutoTimer() {
        autoTimer?.invalidate()
        autoTimer = nil
    }

    private func strategyMelds(for seat: Int) -> [Int] {
        engine.players[seat].melds.flatMap { Array($0.cards.prefix(3)) }
    }

    private func sync() {
        phase = engine.phase
        currentSeat = engine.currentSeat
        dealerSeat = engine.dealerSeat
        remainingTiles = engine.wall.remaining
        playerHands = engine.players.map { $0.hand }
        melds = engine.players.map { $0.melds }
        discards = engine.players.map { $0.discards }
        // A claimed tile moves to a meld. An earlier copy in the river must not take its highlight.
        if let index = engine.events.lastIndex(where: { $0.kind == .discard }),
           let next = engine.events.dropFirst(index + 1).first,
           next.kind == .peng || next.kind == .gang {
            lastDiscard = nil
        } else {
            lastDiscard = engine.lastDiscard
        }
        lastDrawn = engine.lastDrawn
        calledSeats = Set(engine.players.filter { $0.isCalled }.map { $0.seat })
        settlement = engine.settlement
        if engine.phase == .gameOver, !appliedSettlement, let settlement {
            for (seat, change) in settlement.scoreChanges where matchScores.indices.contains(seat) {
                matchScores[seat] += change
            }
            defaults.set(matchScores, forKey: scoresKey)
            defaults.set(engine.dealerSeat, forKey: dealerKey)
            appliedSettlement = true
            showSettlement = true
        }
        if engine.phase == .gameOver, autoRun {
            autoRun = false
            stopAutoTimer()
        }
        playerScores = matchScores
        availableClaims = engine.phase == .claiming
            ? engine.collectClaims().filter { $0.seat == humanSeat } : []
        availableGangs = engine.phase == .discarding && engine.currentSeat == humanSeat
            ? engine.gangOptions(seat: humanSeat) : []
        isRobbingGang = engine.isRobbingGang
        log = engine.events.suffix(30).map { event in
            let seat = ["你", "下家", "对家", "上家"][event.seat]
            switch event.kind {
            case .deal: return "开局 · \(seat)坐庄"
            case .discard: return "\(seat)打出 \(Card.string(event.card))"
            case .peng: return "\(seat)碰 \(Card.string(event.card))"
            case .gang:
                if event.seat != humanSeat, phase != .gameOver,
                   melds[event.seat].contains(where: { $0.kind == .anGang && $0.cards.first == event.card }) {
                    return "\(seat) · 闷豆"
                }
                return event.text.isEmpty ? "\(seat)明杠 \(Card.string(event.card))" : "\(seat) · \(event.text)"
            case .draw: return "\(seat)\(event.text.isEmpty ? "摸牌" : event.text)"
            case .baoTing: return "\(seat)报听"
            case .hu: return "\(seat) · \(event.text)"
            default: return event.text.isEmpty ? event.kind.rawValue : event.text
            }
        }
        playFeedbackForNewEvents()

        // 每帧只算一次，避免在 ForEach 里对每张牌重复跑 27×27 查表
        if isHumanTurn, let hand = playerHands[safe: humanSeat] {
            if calledSeats.contains(humanSeat) {
                recommendedCard = lastDrawn?.seat == humanSeat ? lastDrawn?.card : nil
            } else {
                recommendedCard = policy.chooseDiscard(
                    hand: hand, guiCard: engine.config.guiCard,
                    melds: strategyMelds(for: humanSeat)
                )
            }
        } else {
            recommendedCard = nil
        }
        updateHint()
    }

    private func playFeedbackForNewEvents() {
        let newEvents = engine.events.dropFirst(feedbackEventCount)
        feedbackEventCount = engine.events.count
        var sounds: [TableSoundEvent] = []
        for event in newEvents {
            switch event.kind {
            case .deal: sounds.append(.effect(.deal))
            case .draw: sounds.append(.effect(.draw))
            case .discard: sounds.append(.discard(tile: event.card, seat: event.seat))
            case .peng: sounds.append(.call(.peng, seat: event.seat))
            case .gang: sounds.append(.call(.gang, seat: event.seat))
            case .hu:
                let call: TableVoiceCall
                switch WinKind(rawValue: event.text) {
                case .selfDraw, .gangShang, .heaven: call = .zimo
                default: call = .hu
                }
                sounds.append(.call(call, seat: event.seat))
            case .passWin: sounds.append(.effect(.pass))
            case .baoTing: sounds.append(.call(.baoting, seat: event.seat))
            case .drawGame: sounds.append(.effect(.drawGame))
            case .settle: continue
            }
        }
        if !sounds.isEmpty { tableAudio.playEvents(sounds) }
    }

    // MARK: - 查询

    var isHumanTurn: Bool {
        engine.phase == .discarding && engine.currentSeat == humanSeat
    }

    var roundResult: GameEvent? {
        engine.events.last { $0.kind == .hu || $0.kind == .drawGame }
    }

    // The engine has already advanced its dealer for the next deal at this point.
    var tableDealerSeat: Int {
        if phase == .gameOver, let deal = engine.events.first(where: { $0.kind == .deal }) {
            return deal.seat
        }
        return dealerSeat
    }

    var chickenEnabledForCurrentGame: Bool {
        engine.config.chickenEnabled
    }

    var guiCardForCurrentGame: Int {
        engine.config.guiCard
    }

    func isWildcard(_ card: Int) -> Bool {
        (1...Card.count).contains(card) && card == guiCardForCurrentGame
    }

    func isChargingChickenDiscard(seat: Int, index: Int) -> Bool {
        engine.isChargingChickenDiscard(seat: seat, index: index)
    }

    func select(_ card: Int) {
        if calledSeats.contains(humanSeat), lastDrawn?.card != card {
            hintText = "已报听，只能打出刚摸入的牌"
            tableAudio.play(.warning)
            return
        }
        if selectedCard == card {
            play(card)
        } else {
            selectedCard = card
            #if os(iOS)
            TileTouchFeedback.pickedUp()
            #endif
            tableAudio.play(.select)
            updateHint()
        }
    }

    private func updateHint() {
        if calledSeats.contains(humanSeat) {
            if let drawn = lastDrawn, drawn.seat == humanSeat {
                hintText = "已报听 · 本回合只能打出 \(Card.string(drawn.card))"
            } else {
                hintText = "已报听 · 只能打出刚摸入的牌"
            }
            return
        }
        guard isHumanTurn, let card = selectedCard,
              var hand = playerHands[safe: humanSeat],
              let idx = hand.firstIndex(of: card) else {
            hintText = "点选手牌，再点或上推打出"
            return
        }
        hand.remove(at: idx)
        let ting = engine.waitingTiles(for: hand, seat: humanSeat)
        hintText = ting.isEmpty
            ? "打出 \(Card.string(card)) 后不听"
            : "打出 \(Card.string(card)) 后听：\(ting.map(Card.string).joined(separator: " "))"
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
