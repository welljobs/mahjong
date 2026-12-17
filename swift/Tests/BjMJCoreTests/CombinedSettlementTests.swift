import Foundation
import XCTest
@testable import BjMJApp
@testable import BjMJCore
@testable import BjMJGame

final class CombinedSettlementTests: XCTestCase {
    // An unmodified 108-tile wall. Seat 2 calls a kong on seat 0's 2万,
    // then wins on seat 1's 8筒. Seat 1 has also discarded the first chicken.
    private func playMixedRound(chickenEnabled: Bool) throws -> GameEngine {
        var config = RuleConfig()
        config.chickenEnabled = chickenEnabled
        let game = GameEngine(config: config, seed: 2719)
        game.deal()
        XCTAssertTrue(game.discard(2))
        let kong = try XCTUnwrap(game.collectClaims().first { $0.seat == 2 && $0.kind == .gang })
        XCTAssertTrue(game.apply(claim: kong))
        for card in [20, 13, 5, 8, 6, 16, 10] {
            XCTAssertTrue(game.discard(card))
            XCTAssertTrue(game.passAllClaims())
        }
        XCTAssertEqual(game.currentSeat, 1)
        XCTAssertTrue(game.discard(17))
        let win = try XCTUnwrap(game.collectClaims().first { $0.seat == 2 && $0.kind == .hu })
        XCTAssertTrue(game.apply(claim: win))
        XCTAssertEqual(game.phase, .gameOver)
        return game
    }

    @MainActor
    func testMixedPaymentsReachTheScoreboardAndSavedMatchScores() throws {
        let game = try playMixedRound(chickenEnabled: true)
        let settlement = try XCTUnwrap(game.settlement)
        let winner = try XCTUnwrap(settlement.winners.first)
        XCTAssertEqual(winner.pattern, .pingHu)
        XCTAssertEqual(settlement.pointsPayout(for: winner), 5) // Seat 1 pays.
        XCTAssertEqual(winner.douScore, 5)                     // Seat 0 pays.
        XCTAssertEqual(winner.chickenScore, 16)                // Two 8筒: 2 × 2 × 3; 包冲鸡: 4 from seat 1.
        let net = [-9, -13, 26, -4]
        XCTAssertEqual((0..<4).map { settlement.scoreChanges[$0, default: 0] }, net)
        XCTAssertEqual(game.players.map(\.score), net)

        let suite = "CombinedSettlementTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set([5, 15, 0, -20], forKey: "MahjongGuizhou.matchScores")
        let vm = GameViewModel(defaults: defaults, engine: game)
        XCTAssertEqual(vm.playerScores, [-4, 2, 26, -24])
        XCTAssertEqual(defaults.array(forKey: "MahjongGuizhou.matchScores") as? [Int], vm.playerScores)
    }

    func testSameWallWithChickenOffStillPaysThePatternAndExposedKong() throws {
        let game = try playMixedRound(chickenEnabled: false)
        let result = try XCTUnwrap(game.settlement)
        XCTAssertTrue(result.chickenDetails.isEmpty)
        XCTAssertEqual(result.winners.first?.chickenScore, 0)
        XCTAssertEqual(game.players.map(\.score), [-5, -5, 10, 0])
    }

    func testTwoWinnersShareOneDiscardButReceiveTheirOwnChickenAndKongPayments() throws {
        // Seat 3 discards 5筒. The two winners complete different hands on that one tile.
        let hands = [
            [1,1,4,4,7,7,10,10,12,12,20,20,14],
            [2,2,2,6,6,6,11,11,11,14],
            [3,5,8,9,13,15,18,22,24,26],
            [1,2,4,5,7,8,9,10,12,16,18,23,25]
        ]
        let kong = [21,21,21,21]
        let chickens = ChickenScore.collect(
            listeningSeats: [0, 1], hands: hands, discards: [[19], [], [], [14]],
            exposedMelds: [[], [ChickenMeld(cards: kong, isGang: true)],
                           [ChickenMeld(cards: [17,17,17], isGang: false)], []],
            flippedCard: 26, firstChickenDiscarder: 0, firstChickenCard: 19, firstChickenClaimant: nil
        )
        let result = Settler.settle(
            contexts: [
                WinContext(seat: 0, hand: hands[0] + [14], winCard: 14, kind: .discard),
                WinContext(seat: 1, hand: hands[1] + [14], melds: kong, winCard: 14, kind: .discard)
            ],
            douRecords: [DouRecord(kind: .men, seat: 1, card: 21)],
            chickenRecords: chickens, cannonSeat: 3
        )
        let pairs = try XCTUnwrap(result.winners.first { $0.seat == 0 })
        let triplets = try XCTUnwrap(result.winners.first { $0.seat == 1 })
        XCTAssertEqual(pairs.pattern, .xiaoQiDui)
        XCTAssertEqual(triplets.pattern, .daDuiZi)
        XCTAssertEqual(result.pointsPayout(for: pairs), 25)
        XCTAssertEqual(result.pointsPayout(for: triplets), 15)
        // Seat 0 gets 12 for the first chicken. Seat 2 pays each winner 6 for its pung.
        XCTAssertEqual(pairs.chickenScore, 18)
        XCTAssertEqual(triplets.chickenScore, 6)
        XCTAssertEqual(pairs.douScore, 0)
        XCTAssertEqual(triplets.douScore, 15)
        XCTAssertEqual(result.scoreChanges, [0: 38, 1: 32, 2: -21, 3: -49])
        XCTAssertEqual(result.scoreChanges.values.reduce(0, +), 0)
    }

    func testDisabledChickenDoesNotSuppressSuGuaDouWithPrecomputedRecords() {
        var config = RuleConfig()
        config.chickenEnabled = false
        let winner = WinContext(seat: 0, hand: [1,2,3,4,5,6,10,11,12,20,21,22,7,7],
                                winCard: 7, kind: .selfDraw)
        let result = Settler.settle(contexts: [winner], douRecords: [],
                                    chickenRecords: [ChickenRecord(kind: .chongFeng, ownerSeat: 0,
                                                                   payerSeats: [1,2,3], card: 19)],
                                    config: config)
        XCTAssertTrue(result.chickenDetails.isEmpty)
        XCTAssertEqual(result.winners.first?.chickenScore, 0)
        XCTAssertEqual(result.winners.first?.extras, [.suGuaDou: 20])
        XCTAssertEqual(result.scoreChanges, [0: 75, 1: -25, 2: -25, 3: -25])
    }

    func testSpecialDiscardChargesOnlyTheIdentifiedPayer() {
        let hand = [1,2,3,4,5,6,10,11,12,20,21,22,7,7]
        for kind: WinKind in [.robGang, .hotCannon] {
            let result = Settler.settle(
                contexts: [WinContext(seat: 2, hand: hand, winCard: 7, kind: kind)],
                douRecords: [], chickenRecords: [],
                hotCannonDiscarder: kind == .hotCannon ? 1 : nil,
                robbedGangSeat: kind == .robGang ? 1 : nil
            )
            XCTAssertEqual(result.loserSeats, [1], kind.rawValue)
            XCTAssertEqual(result.scoreChanges, [1: -30, 2: 30], kind.rawValue)
        }
    }

    func testCannonSeatIdentifiesWhoseChickenAndKongIncomeBurns() {
        let result = Settler.settle(
            contexts: [WinContext(seat: 2, hand: [1,2,3,4,5,6,10,11,12,20,21,22,7,7],
                                  winCard: 7, kind: .hotCannon)],
            douRecords: [DouRecord(kind: .men, seat: 1, card: 9)],
            chickenRecords: [ChickenRecord(kind: .yao, ownerSeat: 1, payerSeats: [0,2,3], card: 19)],
            cannonSeat: 1
        )
        XCTAssertTrue(result.douDetails.isEmpty)
        XCTAssertTrue(result.chickenDetails.isEmpty)
        XCTAssertEqual(result.scoreChanges, [1: -30, 2: 30])
    }

    func testExposedKongWithoutAnIdentifiedPayerDoesNotCreateIncome() {
        let missingPayer = DouRecord(kind: .ming, seat: 0, card: 3)
        let complete = DouRecord(kind: .ming, seat: 0, card: 9, fromSeat: 2)
        let both = [missingPayer, complete]
        XCTAssertEqual(Settler.douScoreFor(seat: 0, records: both), 5)
        XCTAssertEqual(Settlement(douDetails: both).scoreChanges, [0: 5, 2: -5])
    }
}
