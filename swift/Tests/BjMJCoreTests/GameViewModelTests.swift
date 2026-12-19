import XCTest
import Foundation
@testable import BjMJApp
@testable import BjMJCore
@testable import BjMJGame

final class GameViewModelTests: XCTestCase {
    @MainActor
    private final class RecordedTableAudio: TableAudioPlaying {
        var events: [TableSoundEvent] = []
        var resetCount = 0

        func play(_ cue: GameSoundCue) { events.append(.effect(cue)) }
        func playEvents(_ events: [TableSoundEvent]) { self.events.append(contentsOf: events) }
        func resetEvents() { resetCount += 1 }
    }

    private func isolatedDefaults() -> (UserDefaults, String) {
        let suite = "MahjongGuizhou.Tests.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    private func winningGame() -> GameEngine {
        var config = RuleConfig()
        config.chickenEnabled = false
        let game = GameEngine(config: config, seed: 123)
        game.deal()
        game.setHand([1,2,3,4,5,6,7,8,9,10,11,12,14,14], seat: 0)
        return game
    }

    @MainActor
    func testKongIsHeardBeforeReplacementDrawAndOnlyOnce() throws {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let game = GameEngine(seed: 42)
        game.deal()
        game.setHand([1,1,1,1,2,3,4,5,6,7,8,9,10,11], seat: 0)
        let audio = RecordedTableAudio()
        let vm = GameViewModel(defaults: defaults, engine: game, tableAudio: audio)

        XCTAssertTrue(audio.events.isEmpty)
        vm.declareGang(try XCTUnwrap(vm.availableGangs.first { $0.card == 1 }))
        XCTAssertEqual(audio.events.map(\.cue), [.gang, .draw])
        XCTAssertEqual(audio.events.compactMap(\.voiceResource), ["voice-woman-gang"])
        vm.leaveTable()
        vm.returnToTable()
        XCTAssertEqual(audio.resetCount, 1)
        XCTAssertEqual(audio.events.map(\.cue), [.gang, .draw])
        XCTAssertEqual(audio.events.compactMap(\.voiceResource), ["voice-woman-gang"])
    }

    @MainActor
    func testOpponentConcealedKongDoesNotNameTheTileInTheLiveLog() {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let game = GameEngine(seed: 42, dealer: 1)
        game.deal()
        game.setHand([1,1,1,1,2,3,4,5,6,7,8,9,10,11], seat: 1)
        let vm = GameViewModel(defaults: defaults, engine: game, aiAdvanceStepLimit: 1,
                               tableAudio: RecordedTableAudio())
        defer { vm.leaveTable() }
        XCTAssertEqual(vm.melds[1].last?.kind, .anGang)
        XCTAssertTrue(vm.log.contains("下家 · 闷豆"))
        XCTAssertFalse(vm.log.contains { $0.contains("1万") })
    }

    @MainActor
    func testPungAnnouncesOnlyAfterTheClaimIsAccepted() throws {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let game = GameEngine(seed: 1871, dealer: 2)
        game.deal()
        XCTAssertTrue(game.discard(ChickenScore.wuGuJi))
        let audio = RecordedTableAudio()
        let vm = GameViewModel(defaults: defaults, engine: game, tableAudio: audio)
        XCTAssertTrue(audio.events.isEmpty)
        vm.claim(try XCTUnwrap(vm.availableClaims.first { $0.kind == .peng }))
        XCTAssertEqual(audio.events, [.call(.peng, seat: 0)])
    }

    @MainActor
    func testChargingChickenMarkerUsesThisHandSettingsAndClearsOnNewDeal() {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        for enabled in [true, false] {
            var config = RuleConfig()
            config.chickenEnabled = enabled
            let game = GameEngine(config: config, seed: 1871, dealer: 2)
            game.deal()
            XCTAssertTrue(game.discard(ChickenScore.wuGuJi))
            while game.phase == .claiming {
                guard game.passNextAvailableClaim() else {
                    return XCTFail("Could not advance the discard")
                }
            }
            XCTAssertEqual(game.currentSeat, 3)
            game.setHand([ChickenScore.yaoJi], seat: 3)
            XCTAssertTrue(game.discard(ChickenScore.yaoJi))
            let vm = GameViewModel(defaults: defaults, engine: game, computerStepDelay: 480_000_000,
                                   tableAudio: RecordedTableAudio())
            XCTAssertEqual(vm.isChargingChickenDiscard(seat: 2, index: 0), enabled)
            XCTAssertEqual(vm.isChargingChickenDiscard(seat: 3, index: 0), enabled)
            config.chickenEnabled.toggle()
            vm.saveRuleConfig(config)
            XCTAssertEqual(vm.isChargingChickenDiscard(seat: 2, index: 0), enabled)
            XCTAssertEqual(vm.isChargingChickenDiscard(seat: 3, index: 0), enabled)
            vm.newGame(seed: 777)
            XCTAssertFalse(vm.isChargingChickenDiscard(seat: 2, index: 0))
            XCTAssertFalse(vm.isChargingChickenDiscard(seat: 3, index: 0))
            vm.leaveTable()
        }
    }

    @MainActor
    func testWildcardMarkerUsesCurrentHandRulesUntilTheNextDeal() {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var config = RuleConfig()
        config.guiCard = 1
        let game = GameEngine(config: config, seed: 777)
        game.deal()
        let vm = GameViewModel(defaults: defaults, engine: game, tableAudio: RecordedTableAudio())
        defer { vm.leaveTable() }

        XCTAssertTrue(vm.isWildcard(1))
        XCTAssertFalse(vm.isWildcard(2))
        config.guiCard = ChickenScore.yaoJi
        vm.saveRuleConfig(config)
        XCTAssertTrue(vm.isWildcard(1), "Saving settings must not relabel the hand in progress")
        XCTAssertFalse(vm.isWildcard(ChickenScore.yaoJi))

        vm.newGame(seed: 777)
        XCTAssertFalse(vm.isWildcard(1))
        XCTAssertTrue(vm.isWildcard(ChickenScore.yaoJi))
        config.guiCard = 0
        vm.saveRuleConfig(config)
        XCTAssertTrue(vm.isWildcard(ChickenScore.yaoJi))
        vm.newGame(seed: 777)
        XCTAssertFalse((0...Card.count).contains { vm.isWildcard($0) })
    }

    @MainActor
    func testBaoTingAnnouncesOnceWithoutReadingTheDrawnTile() throws {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let game = GameEngine(seed: 99)
        game.deal()
        let drawn = try XCTUnwrap(game.lastDrawn?.card)
        game.setHand([1,2,3,10,11,12,19,20,21,5,5,6,8,drawn], seat: 0)
        let audio = RecordedTableAudio()
        let vm = GameViewModel(defaults: defaults, engine: game, tableAudio: audio)
        vm.declareBaoTing()
        vm.declareBaoTing()
        XCTAssertEqual(audio.events, [.call(.baoting, seat: 0)])
    }

    @MainActor
    func testDiscardThenNextPlayerDrawAndOnlyConfirmedActionsMakeSounds() {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let game = GameEngine(seed: 8)
        game.deal()
        game.setHand([8], seat: 0)
        for seat in 1..<4 {
            game.setHand([1,2,4,6,8,10,12,14,16,19,21,23,25], seat: seat)
        }
        let audio = RecordedTableAudio()
        let vm = GameViewModel(defaults: defaults, engine: game, aiAdvanceStepLimit: 1, tableAudio: audio)
        vm.play(9)
        XCTAssertTrue(audio.events.isEmpty)
        vm.select(8)
        XCTAssertEqual(audio.events, [.effect(.select)])
        vm.select(8)
        XCTAssertEqual(audio.events.map(\.cue), [.select, .discard, .draw])
        XCTAssertEqual(audio.events.compactMap(\.voiceResource), ["voice-woman-wan-8"])
        vm.leaveTable()
    }

    @MainActor
    func testComputerDiscardAnnouncesTheTileCommittedByItsSeat() {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let game = GameEngine(seed: 8, dealer: 1)
        game.deal()
        game.setHand([8], seat: 1)
        let audio = RecordedTableAudio()
        let vm = GameViewModel(defaults: defaults, engine: game, aiAdvanceStepLimit: 1, tableAudio: audio)
        defer { vm.leaveTable() }

        XCTAssertEqual(vm.discards[1], [8])
        XCTAssertEqual(audio.events.map(\.cue), [.discard])
        XCTAssertEqual(audio.events.compactMap(\.voiceResource), ["voice-man-wan-8"])
    }

    @MainActor
    func testDealAndWinningSoundsFollowRoundBoundaries() {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let audio = RecordedTableAudio()
        let vm = GameViewModel(defaults: defaults, engine: winningGame(), tableAudio: audio)
        vm.selfDrawWin()
        vm.selfDrawWin()
        XCTAssertEqual(audio.events.map(\.cue), [.win])
        XCTAssertEqual(audio.events.compactMap(\.voiceResource), ["voice-woman-zimo"])
        vm.newGame(seed: 10)
        XCTAssertEqual(audio.resetCount, 1)
        XCTAssertEqual(audio.events.prefix(2).map(\.cue), [.win, .deal])
        XCTAssertEqual(audio.events.filter { $0 == .effect(.deal) }.count, 1)
    }

    @MainActor
    func testEveryWinnerCallsHuInSeatOrderAfterADiscard() {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let game = GameEngine(seed: 2025)
        game.deal()
        game.setHand([20], seat: 0)
        let sevenPairsWait = [1,1,2,2,3,3,10,10,11,11,19,19,20]
        game.setHand(sevenPairsWait, seat: 1)
        game.setHand(sevenPairsWait, seat: 2)
        game.setHand([6], seat: 3)
        let audio = RecordedTableAudio()
        let vm = GameViewModel(defaults: defaults, engine: game, tableAudio: audio)
        vm.play(20)

        XCTAssertEqual(game.settlement?.winners.map(\.seat), [1, 2])
        XCTAssertEqual(audio.events.compactMap(\.voiceResource),
                       ["voice-woman-tiao-2", "voice-man-hu", "voice-woman-hu"])
    }

    func testDealerMovesAfterSettlementAndRemainsForRepeatedNewGames() async {
        await MainActor.run {
            let (defaults, suite) = isolatedDefaults()
            defer { defaults.removePersistentDomain(forName: suite) }
            let vm = GameViewModel(defaults: defaults, engine: winningGame())
            XCTAssertTrue(vm.canSelfDrawWin)
            vm.selfDrawWin()
            XCTAssertNotNil(vm.settlement)
            XCTAssertTrue(vm.showSettlement)
            XCTAssertEqual(vm.tableDealerSeat, 0)
            XCTAssertEqual(vm.dealerSeat, 1)
            XCTAssertEqual(defaults.integer(forKey: "MahjongGuizhou.nextDealer"), 1)

            let scores = vm.playerScores
            vm.showSettlement = false
            vm.leaveTable()
            vm.returnToTable()
            XCTAssertFalse(vm.showSettlement)
            XCTAssertNotNil(vm.settlement)
            XCTAssertEqual(vm.playerScores, scores)
            vm.showSettlement = true
            vm.newGame(seed: 10)
            XCTAssertFalse(vm.showSettlement)
            XCTAssertNil(vm.settlement)
            XCTAssertEqual(vm.tableDealerSeat, 1)
            XCTAssertEqual(vm.dealerSeat, 1)
            vm.newGame(seed: 11)
            XCTAssertEqual(vm.dealerSeat, 1)
        }
    }

    func testAutoPlayStopsAtSettlement() async {
        await MainActor.run {
            let (defaults, suite) = isolatedDefaults()
            defer { defaults.removePersistentDomain(forName: suite) }
            let vm = GameViewModel(defaults: defaults, engine: winningGame())
            vm.toggleAuto()
            XCTAssertNotNil(vm.settlement)
            XCTAssertEqual(vm.phase, .gameOver)
            XCTAssertFalse(vm.autoRun)
        }
    }

    func testSettingsAndScoresPersistAndCanBeResetInIsolatedDefaults() async {
        await MainActor.run {
            let (defaults, suite) = isolatedDefaults()
            defer { defaults.removePersistentDomain(forName: suite) }
            let first = GameViewModel(defaults: defaults, engine: winningGame())
            var rules = RuleConfig()
            rules.guiCard = 27
            rules.pingHuNeedsSelfDraw = false
            rules.chickenEnabled = false
            rules.multiWinEnabled = false
            rules.suGuaDouBonus = 13
            first.saveRuleConfig(rules)
            first.selfDrawWin()
            let scores = first.playerScores
            XCTAssertNotEqual(scores, [0, 0, 0, 0])

            let second = GameViewModel(defaults: defaults, engine: winningGame())
            XCTAssertEqual(second.ruleConfig.guiCard, 27)
            XCTAssertFalse(second.ruleConfig.pingHuNeedsSelfDraw)
            XCTAssertFalse(second.ruleConfig.chickenEnabled)
            XCTAssertFalse(second.ruleConfig.multiWinEnabled)
            XCTAssertEqual(second.ruleConfig.suGuaDouBonus, 13)
            XCTAssertEqual(second.playerScores, scores)
            second.resetMatchScores()
            let third = GameViewModel(defaults: defaults, engine: winningGame())
            XCTAssertEqual(third.playerScores, [0, 0, 0, 0])
        }
    }

    func testAIResumesWhenOneBatchEndsBeforeHumanTurn() async throws {
        let suite = "MahjongGuizhou.Tests.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let vm = await MainActor.run {
            let defaults = UserDefaults(suiteName: suite)!
            let game = GameEngine(seed: 7, dealer: 3)
            game.deal()
            game.setHand([9], seat: 3)
            let neutral = [1,2,4,6,8,10,12,14,16,19,21,23,25]
            for seat in 0..<3 { game.setHand(neutral, seat: seat) }
            XCTAssertTrue(game.discard(9))
            return GameViewModel(defaults: defaults, engine: game, aiAdvanceStepLimit: 1)
        }
        for _ in 0..<40 {
            if await MainActor.run(body: { vm.currentSeat == 0 && vm.phase == .discarding }) { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        await MainActor.run {
            XCTAssertEqual(vm.currentSeat, 0)
            XCTAssertEqual(vm.phase, .discarding)
        }
    }

    func testPausingAutoPlayResumesComputerTurn() async {
        await MainActor.run {
            let (defaults, suite) = isolatedDefaults()
            defer { defaults.removePersistentDomain(forName: suite) }
            let game = GameEngine(seed: 8)
            game.deal()
            game.setHand([9], seat: 0)
            let neutral = [1,2,4,6,8,10,12,14,16,19,21,23,25]
            for seat in 1..<4 { game.setHand(neutral, seat: seat) }
            let vm = GameViewModel(defaults: defaults, engine: game, aiAdvanceStepLimit: 1)

            vm.select(9)
            XCTAssertEqual(vm.selectedCard, 9)
            vm.toggleAuto()
            XCTAssertNil(vm.selectedCard)
            XCTAssertTrue(vm.autoRun)
            XCTAssertEqual(vm.phase, .claiming)
            vm.toggleAuto()
            XCTAssertFalse(vm.autoRun)
            XCTAssertEqual(vm.currentSeat, 1)
            XCTAssertEqual(vm.phase, .discarding)
        }
    }

    @MainActor
    func testPacedDiscardRemainsVisibleAndHomeCancelsThePendingTurn() async throws {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let game = GameEngine(seed: 8)
        game.deal()
        game.setHand([8], seat: 0)
        for seat in 1..<4 {
            game.setHand([1,2,4,6,8,10,12,14,16,19,21,23,25], seat: seat)
        }
        let audio = RecordedTableAudio()
        let vm = GameViewModel(defaults: defaults, engine: game, aiAdvanceStepLimit: 1,
                               computerStepDelay: 50_000_000, tableAudio: audio)

        vm.play(8)
        XCTAssertEqual(vm.discards[0], [8])
        XCTAssertEqual(audio.events, [.discard(tile: 8, seat: 0)])
        vm.leaveTable()
        try await Task.sleep(nanoseconds: 120_000_000)
        XCTAssertEqual(vm.phase, .claiming)
        XCTAssertEqual(audio.events.count, 1)

        vm.returnToTable()
        for _ in 0..<30 where audio.events.count == 1 {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(Array(audio.events.prefix(2)), [.discard(tile: 8, seat: 0), .effect(.draw)])
        vm.leaveTable()
    }

    @MainActor
    func testHomeSuspendsPendingComputerPlayUntilReentry() async throws {
        let (defaults, suite) = isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let game = GameEngine(seed: 7, dealer: 2)
        game.deal()
        game.setHand([9], seat: 2)
        for seat in [0, 1, 3] {
            game.setHand([1,2,4,6,8,10,12,14,16,19,21,23,25], seat: seat)
        }
        XCTAssertTrue(game.discard(9))
        let vm = GameViewModel(defaults: defaults, engine: game, aiAdvanceStepLimit: 1)
        XCTAssertFalse(vm.isHumanTurn)
        vm.leaveTable()
        let eventsAtExit = game.events.count
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(game.events.count, eventsAtExit)
        vm.returnToTable()
        XCTAssertGreaterThan(game.events.count, eventsAtExit)
    }
}
