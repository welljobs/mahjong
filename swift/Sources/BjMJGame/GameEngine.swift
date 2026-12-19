import Foundation
import BjMJCore

/// 贵阳捉鸡四人单机对局引擎（AI 由调用方注入动作策略）。
public final class GameEngine {
    private struct PendingBuGang {
        let seat: Int
        let card: Int
        let meldIndex: Int
        let fromSeat: Int?
    }

    public let config: RuleConfig
    public private(set) var players: [PlayerState]
    public private(set) var wall: Wall
    public private(set) var phase: GamePhase = .dealing
    public private(set) var dealerSeat: Int
    public private(set) var currentSeat: Int
    public private(set) var events: [GameEvent] = []
    public private(set) var douRecords: [DouRecord] = []
    public private(set) var lastDiscard: (seat: Int, card: Int)?
    public private(set) var lastDrawn: (seat: Int, card: Int)?
    public private(set) var settlement: Settlement?

    private var lastDiscardIsHotCannon = false
    // 杠牌者获得资格，杠后第一次弃牌即触发热炮，不要求打出补牌。
    private var hotCannonEligibleSeat: Int?
    private var firstChickenDiscards: [Int: FirstChickenDiscard] = [:]
    private var currentDiscardIsFirstChicken = false
    private var currentRound = 0
    private var baoTingWindowSeats: Set<Int> = []
    private var closedBaoTingWindowSeats: Set<Int> = []
    private var pendingClaims: [ClaimOption] = []
    private var passedClaimSeats: Set<Int> = []
    private var passedHuSeats: Set<Int> = []
    private var acceptedHuSeats: Set<Int> = []
    private var pendingBuGang: PendingBuGang?

    public var isRobbingGang: Bool { pendingBuGang != nil }

    public func isChargingChickenDiscard(seat: Int, index: Int) -> Bool {
        guard config.chickenEnabled, players.indices.contains(seat),
              players[seat].discards.indices.contains(index) else { return false }
        let card = players[seat].discards[index]
        guard let first = firstChickenDiscards[card], first.claimantSeat == nil,
              first.seat == seat else { return false }
        // Each kind's first chicken stays in its river slot unless it is claimed.
        // Later discards of the same tile still score as ordinary chickens.
        return players[seat].discards.firstIndex(of: card) == index
    }

    public init(config: RuleConfig = RuleConfig(), seed: UInt64? = nil, dealer: Int = 0) {
        self.config = config
        self.players = (0..<4).map { PlayerState(seat: $0) }
        self.wall = Wall(seed: seed)
        self.dealerSeat = dealer
        self.currentSeat = dealer
    }

    // MARK: - 发牌

    public func deal() {
        for _ in 0..<13 {
            for seat in 0..<4 {
                if let tile = wall.draw() { players[seat].hand.append(tile) }
            }
        }
        if let tile = wall.draw() {
            players[dealerSeat].hand.append(tile)
            lastDrawn = (dealerSeat, tile)
            baoTingWindowSeats.insert(dealerSeat)
        }
        sortHands()
        // 庄家已拿到第 14 张，直接进入出牌阶段
        phase = .discarding
        emit(.deal, seat: dealerSeat, text: "发牌完成，庄家 \(dealerSeat)")
    }

    // MARK: - 摸打循环

    /// 当前座位摸牌。报听后自动摸打（由引擎代打）。
    public func drawTile() {
        drawTile(fromTail: false)
    }

    private func drawReplacementTile() {
        drawTile(fromTail: true)
    }

    private func drawTile(fromTail: Bool) {
        guard phase == .drawing else { return }
        let tile = fromTail ? wall.drawFromTail() : wall.draw()
        guard let tile else {
            finishByDraw()
            return
        }
        hotCannonEligibleSeat = fromTail ? currentSeat : nil
        players[currentSeat].passedWinThisRound = false
        players[currentSeat].hand.append(tile)
        sortHands()
        lastDrawn = (currentSeat, tile)
        if !closedBaoTingWindowSeats.contains(currentSeat) {
            baoTingWindowSeats.insert(currentSeat)
        }
        emit(.draw, seat: currentSeat, card: tile, text: fromTail ? "杠后补牌" : "")
        phase = .discarding
    }

    /// 当前座位出牌。报听后不可换牌，只能打出刚摸的牌。
    public func discard(_ card: Int) -> Bool {
        guard phase == .discarding else { return false }
        guard let idx = players[currentSeat].hand.firstIndex(of: card) else { return false }
        if players[currentSeat].isCalled {
            guard lastDrawn?.seat == currentSeat, lastDrawn?.card == card else { return false }
        }

        if baoTingWindowSeats.remove(currentSeat) != nil {
            closedBaoTingWindowSeats.insert(currentSeat)
        }
        passedClaimSeats.removeAll()
        passedHuSeats.removeAll()
        acceptedHuSeats.removeAll()
        currentDiscardIsFirstChicken = false
        players[currentSeat].hand.remove(at: idx)
        players[currentSeat].discards.append(card)
        recordChickenDiscard(card, seat: currentSeat)
        lastDiscard = (currentSeat, card)
        lastDiscardIsHotCannon = hotCannonEligibleSeat == currentSeat
        // 热炮资格只对杠后的这次弃牌有效。
        hotCannonEligibleSeat = nil
        emit(.discard, seat: currentSeat, card: card)
        phase = .claiming
        return true
    }

    // MARK: - 动作裁决

    /// 收集对当前弃牌或补杠可执行的声明动作。
    public func collectClaims() -> [ClaimOption] {
        guard phase == .claiming else { return [] }
        if let pendingBuGang {
            let options = (0..<4).filter {
                $0 != pendingBuGang.seat && !passedClaimSeats.contains($0)
                    && !passedHuSeats.contains($0) && !acceptedHuSeats.contains($0)
                    && canWin(seat: $0, kind: .robGang, winCard: pendingBuGang.card)
            }.sorted {
                ($0 - pendingBuGang.seat + 4) % 4 < ($1 - pendingBuGang.seat + 4) % 4
            }.map {
                ClaimOption(seat: $0, kind: .hu, card: pendingBuGang.card)
            }
            pendingClaims = config.multiWinEnabled ? options : Array(options.prefix(1))
            return pendingClaims
        }
        guard let discard = lastDiscard else { return [] }
        let discardWinKind: WinKind = lastDiscardIsHotCannon ? .hotCannon : .discard
        var options: [ClaimOption] = []
        for seat in 0..<4 where seat != discard.seat && !passedClaimSeats.contains(seat) {
            if !passedHuSeats.contains(seat), !acceptedHuSeats.contains(seat),
               canWin(seat: seat, kind: discardWinKind, winCard: discard.card) {
                options.append(ClaimOption(seat: seat, kind: .hu, card: discard.card))
            }

            guard !players[seat].isCalled else { continue }
            let counts = HandCounts(players[seat].hand)
            if counts[discard.card] >= 3 {
                options.append(ClaimOption(seat: seat, kind: .gang, card: discard.card))
            }
            if counts[discard.card] >= 2 {
                options.append(ClaimOption(seat: seat, kind: .peng, card: discard.card))
            }
        }
        let byPriorityAndDistance = options.sorted {
            let leftPriority = priority($0.kind)
            let rightPriority = priority($1.kind)
            if leftPriority != rightPriority { return leftPriority > rightPriority }
            return ($0.seat - discard.seat + 4) % 4 < ($1.seat - discard.seat + 4) % 4
        }
        let huClaims = byPriorityAndDistance.filter { $0.kind == .hu }
        if !huClaims.isEmpty {
            pendingClaims = config.multiWinEnabled ? huClaims : Array(huClaims.prefix(1))
        } else if !acceptedHuSeats.isEmpty {
            pendingClaims = []
        } else if let first = byPriorityAndDistance.first {
            // 优先级决定谁先应牌，同一玩家可以在碰和明杠之间选择。
            pendingClaims = byPriorityAndDistance.filter { $0.seat == first.seat }
        } else {
            pendingClaims = []
        }
        return pendingClaims
    }

    /// 执行一个声明动作；pass 则推进到下一家摸牌。
    public func apply(claim: ClaimOption, pass: Bool = false) -> Bool {
        guard phase == .claiming else { return false }
        if pass {
            let claims = collectClaims()
            if claims.contains(where: { $0.seat == claim.seat }) {
                return passClaim(seat: claim.seat)
            }
            return passAllClaims()
        }

        let claims = collectClaims()
        guard claims.contains(where: {
            $0.seat == claim.seat && $0.kind == claim.kind
                && $0.card == claim.card
        }) else { return false }

        if pendingBuGang != nil {
            guard claim.kind == .hu else { return false }
            return acceptHu(seat: claim.seat)
        }

        guard let discard = lastDiscard else { return false }
        switch claim.kind {
        case .hu:
            return acceptHu(seat: claim.seat)
        case .peng:
            recordPassedWinIfNeeded(seat: claim.seat, claims: claims)
            return applyMeld(seat: claim.seat, card: discard.card, kind: .peng)
        case .gang:
            recordPassedWinIfNeeded(seat: claim.seat, claims: claims)
            return applyMeld(seat: claim.seat, card: discard.card, kind: .mingGang)
        case .pass:
            return passClaim(seat: claim.seat)
        }
    }

    /// 放弃一个座位本次弃牌上的所有声明；若放弃胡牌，本轮不能再次点炮胡。
    public func passClaim(seat: Int) -> Bool {
        guard phase == .claiming, players.indices.contains(seat) else { return false }
        let claims = collectClaims().filter { $0.seat == seat }
        guard !claims.isEmpty else { return false }
        if claims.contains(where: { $0.kind == .hu }) {
            if pendingBuGang == nil {
                recordPassedWinIfNeeded(seat: seat, claims: claims)
            }
            passedHuSeats.insert(seat)
        } else {
            passedClaimSeats.insert(seat)
        }
        pendingClaims.removeAll { $0.seat == seat }
        resolveClaimWindowIfReady()
        return true
    }

    /// 无可执行声明时，结束本次弃牌的声明阶段。
    public func passAllClaims() -> Bool {
        guard phase == .claiming else { return false }
        let claims = collectClaims()
        guard claims.isEmpty else { return false }
        pendingClaims.removeAll()
        resolveClaimWindowIfReady()
        return true
    }

    private func acceptHu(seat: Int) -> Bool {
        acceptedHuSeats.insert(seat)
        resolveClaimWindowIfReady()
        return true
    }

    private func resolveClaimWindowIfReady() {
        if !config.multiWinEnabled, !acceptedHuSeats.isEmpty {
            finishAcceptedHu()
            return
        }
        guard collectClaims().isEmpty else { return }
        if !acceptedHuSeats.isEmpty {
            finishAcceptedHu()
        } else if pendingBuGang != nil {
            completeBuGang()
        } else {
            advanceAfterClaim()
        }
    }

    private func finishAcceptedHu() {
        let winners = acceptedHuSeats.sorted()
        if let pending = pendingBuGang {
            _ = win(seats: winners, kind: .robGang, winCard: pending.card)
        } else if let discard = lastDiscard {
            _ = win(seats: winners, kind: lastDiscardIsHotCannon ? .hotCannon : .discard,
                    winCard: discard.card)
        }
    }

    /// 放弃当前待处理列表中的下一项；无声明时关闭声明阶段。
    public func passNextAvailableClaim() -> Bool {
        guard phase == .claiming else { return false }
        guard let claim = collectClaims().first else { return passAllClaims() }
        return passClaim(seat: claim.seat)
    }

    /// 自摸胡。
    public func selfDrawWin(seat: Int) -> Bool {
        guard phase == .discarding, seat == currentSeat,
              canWin(seat: seat, kind: .selfDraw) else { return false }
        let kind: WinKind
        if hotCannonEligibleSeat == seat {
            kind = .gangShang
        } else if seat == dealerSeat && events.allSatisfy({ $0.kind == .deal || $0.kind == .baoTing }) {
            kind = .heaven
        } else {
            kind = .selfDraw
        }
        let card = lastDrawn?.seat == seat ? lastDrawn?.card ?? 0 : 0
        return win(seats: [seat], kind: kind, winCard: card)
    }

    /// 检查当前座位是否有合法胡牌，供界面展示动作入口。
    public func canWin(seat: Int, kind: WinKind, winCard: Int = 0) -> Bool {
        guard players.indices.contains(seat) else { return false }
        if kind == .hotCannon && !lastDiscardIsHotCannon { return false }
        if kind == .discard && lastDiscardIsHotCannon { return false }
        let player = players[seat]
        let isDiscardWin = kind == .discard || kind == .hotCannon || kind == .robGang
        if kind == .robGang {
            guard phase == .claiming, let pendingBuGang, pendingBuGang.seat != seat,
                  pendingBuGang.card == winCard else { return false }
        } else if isDiscardWin {
            guard phase == .claiming, let discard = lastDiscard,
                  discard.seat != seat, discard.card == winCard else {
                return false
            }
        } else if seat != currentSeat || phase != .discarding || lastDrawn?.seat != seat {
            return false
        }

        let winningCard = isDiscardWin ? winCard : (lastDrawn?.seat == seat ? lastDrawn?.card ?? 0 : 0)
        let hand = player.hand + (isDiscardWin ? [winCard] : [])
        let expectedCount = 14 - player.melds.count * 3
        guard hand.count == expectedCount else { return false }

        let exposedMelds = player.melds.flatMap(\.cards)
        let isStandardWin = HuJudge.isHu(hand, guiCard: config.guiCard)
        let isSpecialWin = player.melds.isEmpty && (
            SpecialHands.isSevenPairs(hand, guiCard: config.guiCard)
                || SpecialHands.dragonPairGroups(hand, guiCard: config.guiCard) > 0
        )
        let isDiLong = SpecialHands.isDiLong(
            hand: hand, melds: exposedMelds, winCard: winningCard, guiCard: config.guiCard
        )
        guard isStandardWin || isSpecialWin || isDiLong else { return false }

        let pattern = FanCalculator.recognize(
            hand: hand, melds: exposedMelds,
            winCard: winningCard, guiCard: config.guiCard
        )
        let isYuanBaoDiscard = kind == .discard
            && lastDiscard.map { players[$0.seat].isCalled } == true
        return HuGate.canWin(
            pattern: pattern, kind: kind,
            hasPassport: HuGate.hasPassport(douRecords, seat: seat),
            hasPassedThisRound: player.passedWinThisRound,
            isYuanBaoDiscard: isYuanBaoDiscard,
            config: config
        )
    }

    /// 当前座位可执行的暗杠和补杠动作。
    public func gangOptions(seat: Int) -> [GangOption] {
        guard players.indices.contains(seat), seat == currentSeat,
              phase == .discarding, !players[seat].isCalled else { return [] }

        let counts = HandCounts(players[seat].hand)
        var options: [GangOption] = []
        for card in 1...Card.count where counts[card] == 4 && card != config.guiCard {
            options.append(GangOption(card: card, kind: .anGang))
        }
        for meld in players[seat].melds where meld.kind == .peng {
            guard let card = meld.cards.first, counts[card] > 0 else { continue }
            options.append(GangOption(card: card, kind: .buGang))
        }
        return options.sorted {
            if $0.card != $1.card { return $0.card < $1.card }
            return $0.kind.rawValue < $1.kind.rawValue
        }
    }

    /// 暗杠。
    public func declareGang(seat: Int, card: Int) -> Bool {
        guard gangOptions(seat: seat).contains(where: {
            $0.card == card && $0.kind == .anGang
        }) else { return false }
        let counts = HandCounts(players[seat].hand)
        guard counts[card] >= 4 else { return false }

        for _ in 0..<4 {
            if let idx = players[seat].hand.firstIndex(of: card) {
                players[seat].hand.remove(at: idx)
            }
        }
        players[seat].melds.append(Meld(kind: .anGang, cards: Array(repeating: card, count: 4)))
        douRecords.append(DouRecord(kind: .men, seat: seat, card: card))
        emit(.gang, seat: seat, card: card, text: "闷豆 \(Card.string(card))")
        phase = .drawing
        drawReplacementTile()
        return true
    }

    /// 将已有碰牌补为杠；其他座位可在补杠完成前抢杠胡。
    public func declareBuGang(seat: Int, card: Int) -> Bool {
        guard gangOptions(seat: seat).contains(where: {
            $0.card == card && $0.kind == .buGang
        }),
        let meldIndex = players[seat].melds.firstIndex(where: {
            $0.kind == .peng && $0.cards.first == card
        }),
        let handIndex = players[seat].hand.firstIndex(of: card) else { return false }

        let meld = players[seat].melds[meldIndex]
        passedClaimSeats.removeAll()
        passedHuSeats.removeAll()
        acceptedHuSeats.removeAll()
        players[seat].hand.remove(at: handIndex)
        pendingBuGang = PendingBuGang(
            seat: seat, card: card, meldIndex: meldIndex, fromSeat: meld.fromSeat
        )
        phase = .claiming
        if collectClaims().isEmpty {
            completeBuGang()
        }
        return true
    }

    /// 设置指定座位手牌（供测试与摆牌使用）。
    public func setHand(_ hand: [Int], seat: Int) {
        guard players.indices.contains(seat) else { return }
        players[seat].hand = hand.sorted()
    }

    /// 报听：庄家起手 / 闲家第一张补牌时听牌，冻结手牌。
    public func canDeclareBaoTing(seat: Int) -> Bool {
        guard players.indices.contains(seat) else { return false }
        let player = players[seat]
        guard seat == currentSeat,
              phase == .discarding, !players[seat].isCalled,
              baoTingWindowSeats.contains(seat),
              player.hand.count == 14 - player.melds.count * 3,
              let drawn = lastDrawn, drawn.seat == seat,
              let index = player.hand.firstIndex(of: drawn.card) else { return false }
        var afterDiscard = player.hand
        afterDiscard.remove(at: index)
        return !waitingTiles(for: afterDiscard, seat: seat).isEmpty
    }

    /// 计算弃牌后的普通、七对和地龙听张。
    public func waitingTiles(for hand: [Int], seat: Int) -> [Int] {
        guard players.indices.contains(seat) else { return [] }
        let melds = players[seat].melds.flatMap(\.cards)
        let standardWaits = HuJudge.ting(hand, guiCard: config.guiCard)
        let diLongWaits = SpecialHands.diLongWaits(
            hand: hand, melds: melds, guiCard: config.guiCard
        )
        let sevenPairsWaits = melds.isEmpty
            ? SpecialHands.sevenPairsWaits(hand: hand, guiCard: config.guiCard) : []
        let owned = HandCounts(hand + melds)
        return Array(Set(standardWaits + diLongWaits + sevenPairsWaits))
            .filter { owned[$0] < 4 }.sorted()
    }

    public func declareBaoTing(seat: Int) -> Bool {
        guard canDeclareBaoTing(seat: seat) else { return false }
        players[seat].isCalled = true
        emit(.baoTing, seat: seat, text: "报听")
        return true
    }

    // MARK: - 内部

    private func applyMeld(seat: Int, card: Int, kind: MeldKind) -> Bool {
        var player = players[seat]
        guard !player.isCalled else { return false }
        let need = kind == .peng ? 2 : 3
        let counts = HandCounts(player.hand)
        guard counts[card] >= need else { return false }
        for _ in 0..<need {
            if let idx = player.hand.firstIndex(of: card) { player.hand.remove(at: idx) }
        }
        let discarder = lastDiscard?.seat
        player.melds.append(Meld(kind: kind, cards: Array(repeating: card, count: need + 1), fromSeat: discarder))
        players[seat] = player

        if let discarder, discarder != seat {
            if currentDiscardIsFirstChicken, firstChickenDiscards[card]?.seat == discarder {
                firstChickenDiscards[card]?.claimantSeat = seat
            }
            removeClaimedDiscard(card, from: discarder)
        }

        if let dou = Meld(kind: kind, cards: []).douKind {
            douRecords.append(DouRecord(kind: dou, seat: seat, card: card, fromSeat: lastDiscard?.seat))
            emit(.gang, seat: seat, card: card)
        } else {
            emit(.peng, seat: seat, card: card)
        }
        currentSeat = seat
        // A pung is followed by a discard, not a draw; stale draws cannot authorize self-draw.
        lastDrawn = nil
        phase = kind == .mingGang ? .drawing : .discarding
        if kind == .mingGang {
            drawReplacementTile()
        }
        return true
    }

    private func win(seats: [Int], kind: WinKind, winCard: Int) -> Bool {
        guard !seats.isEmpty, seats.allSatisfy(players.indices.contains) else { return false }
        let robbedGangSeat: Int?
        let cannonSeat: Int?
        switch kind {
        case .discard, .hotCannon:
            guard let discard = lastDiscard else { return false }
            cannonSeat = discard.seat
            robbedGangSeat = nil
        case .robGang:
            guard let pendingBuGang else { return false }
            cannonSeat = pendingBuGang.seat
            robbedGangSeat = pendingBuGang.seat
            self.pendingBuGang = nil
        default:
            cannonSeat = nil
            robbedGangSeat = nil
        }
        let flipped = wall.peekFirstUnwound() ?? 0
        let winnerSeats = Set(seats)
        let concealedHands = players.map(\.hand)
        var completedHands = concealedHands
        if cannonSeat != nil {
            for seat in winnerSeats { completedHands[seat].append(winCard) }
        }
        let listeningSeats = Set(players.indices.filter { isListening(seat: $0) })
            .union(winnerSeats)
        let chickens = config.chickenEnabled
            ? ChickenScore.collect(
                listeningSeats: listeningSeats,
                // 抢杠张是每位抢胡者的手牌鸡；普通点炮张已在打出者的牌河中。
                hands: kind == .robGang ? completedHands : concealedHands,
                discards: players.map { $0.discards },
                exposedMelds: players.map { player in
                    player.melds.map {
                        ChickenMeld(
                            cards: $0.cards,
                            isGang: $0.kind == .mingGang || $0.kind == .anGang || $0.kind == .buGang
                        )
                    }
                },
                flippedCard: flipped,
                firstChickenDiscards: [ChickenScore.yaoJi, ChickenScore.wuGuJi].compactMap {
                    firstChickenDiscards[$0]
                },
                baoEnabled: true
            )
            : []
        let contexts = seats.map { seat -> WinContext in
            let killsOriginalReport = (kind == .discard || kind == .hotCannon)
                && cannonSeat.map { players[$0].isCalled } == true
            var context = WinContext(
                seat: seat, hand: completedHands[seat],
                melds: players[seat].melds.flatMap { $0.cards },
                winCard: winCard, kind: kind, guiCard: config.guiCard,
                isBaoTing: players[seat].isCalled,
                isShaBao: killsOriginalReport,
                isYuanBao: players[seat].isCalled || killsOriginalReport,
                isCalled: true, douRecords: douRecords, chickenRecords: chickens
            )
            context.pattern = FanCalculator.recognize(
                hand: context.hand, melds: context.melds,
                winCard: winCard, guiCard: config.guiCard
            )
            return context
        }
        let revealedPlayers = players.map { player in
            SeatReveal(
                seat: player.seat,
                hand: completedHands[player.seat],
                exposedMelds: player.melds.flatMap(\.cards)
            )
        }
        settlement = Settler.settle(
            contexts: contexts, douRecords: douRecords, chickenRecords: chickens,
            hotCannonDiscarder: kind == .hotCannon ? cannonSeat : nil,
            robbedGangSeat: robbedGangSeat, cannonSeat: cannonSeat,
            revealedPlayers: revealedPlayers, config: config
        )
        for seat in seats {
            emit(.hu, seat: seat, card: winCard, text: "\(kind.rawValue)")
        }
        phase = .settling
        finishGame()
        return true
    }

    private func finishByDraw() {
        let listening = Set(players.indices.filter { isListening(seat: $0) })
        var patterns: [Int: BjPattern] = [:]
        for seat in listening {
            let player = players[seat]
            let melds = player.melds.flatMap(\.cards)
            patterns[seat] = waitingTiles(for: player.hand, seat: seat).map { card in
                FanCalculator.recognize(hand: player.hand + [card], melds: melds,
                                        winCard: card, guiCard: config.guiCard)
            }.max { $0.points < $1.points }
        }
        let revealedPlayers = players.map { player in
            SeatReveal(
                seat: player.seat,
                hand: player.hand,
                exposedMelds: player.melds.flatMap(\.cards)
            )
        }
        settlement = Settler.drawCheck(
            listeningSeats: listening, patterns: patterns, douRecords: douRecords,
            revealedPlayers: revealedPlayers
        )
        emit(.drawGame, seat: dealerSeat, text: "牌墙摸完，黄牌查叫")
        phase = .settling
        finishGame()
    }

    private func finishGame() {
        if let settlement = settlement {
            for (seat, change) in settlement.scoreChanges where players.indices.contains(seat) {
                players[seat].score += change
            }
        }
        dealerSeat = (dealerSeat + 1) % 4
        phase = .gameOver
    }

    private func isListening(seat: Int) -> Bool {
        let player = players[seat]
        let readyHandCount = 13 - player.melds.count * 3
        var hand = player.hand
        if hand.count == readyHandCount + 1 {
            guard let drawn = lastDrawn, drawn.seat == seat,
                  let index = hand.firstIndex(of: drawn.card) else { return false }
            hand.remove(at: index)
        }
        guard hand.count == readyHandCount else { return false }
        return !waitingTiles(for: hand, seat: seat).isEmpty
    }

    private func advanceAfterClaim() {
        currentRound += 1
        currentSeat = (lastDiscard!.seat + 1) % 4
        phase = .drawing
        drawTile()
    }

    private func completeBuGang() {
        guard let pending = pendingBuGang,
              players.indices.contains(pending.seat),
              players[pending.seat].melds.indices.contains(pending.meldIndex) else { return }
        let meld = players[pending.seat].melds[pending.meldIndex]
        guard meld.kind == .peng else { return }

        players[pending.seat].melds[pending.meldIndex] = Meld(
            kind: .buGang, cards: meld.cards + [pending.card], fromSeat: pending.fromSeat
        )
        douRecords.append(DouRecord(
            kind: .zhuanWan, seat: pending.seat, card: pending.card, fromSeat: pending.fromSeat
        ))
        emit(.gang, seat: pending.seat, card: pending.card, text: "转弯豆 \(Card.string(pending.card))")
        pendingBuGang = nil
        passedClaimSeats.removeAll()
        currentSeat = pending.seat
        phase = .drawing
        drawReplacementTile()
    }

    private func recordPassedWinIfNeeded(seat: Int, claims: [ClaimOption]) {
        if claims.contains(where: { $0.seat == seat && $0.kind == .hu }) {
            players[seat].passedWinThisRound = true
        }
    }

    private func recordChickenDiscard(_ card: Int, seat: Int) {
        if ChickenScore.isFixedChicken(card), firstChickenDiscards[card] == nil {
            firstChickenDiscards[card] = FirstChickenDiscard(card: card, seat: seat)
            currentDiscardIsFirstChicken = true
        }
    }

    private func removeClaimedDiscard(_ card: Int, from seat: Int) {
        guard players.indices.contains(seat),
              let index = players[seat].discards.lastIndex(of: card) else { return }
        players[seat].discards.remove(at: index)
    }

    private func sortHands() {
        for i in players.indices { players[i].hand.sort() }
    }

    private func emit(_ kind: EventKind, seat: Int, card: Int = 0, text: String = "") {
        events.append(GameEvent(kind: kind, seat: seat, card: card, text: text))
    }

    private func priority(_ kind: ClaimKind) -> Int {
        switch kind {
        case .hu: return 3
        case .gang: return 2
        case .peng: return 1
        case .pass: return -1
        }
    }
}
