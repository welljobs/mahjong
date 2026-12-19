import XCTest
import BjMJCore
import BjMJGame

final class DouSettlementTests: XCTestCase {
    /// Rearrange only the initially dealt tiles. The remaining wall, the four copies
    /// of each tile, and all subsequent draws and claims are preserved.
    private func deal(seed: UInt64, hands: [[Int]], chicken: Bool = false) -> GameEngine {
        var config = RuleConfig()
        config.chickenEnabled = chicken
        let game = GameEngine(config: config, seed: seed)
        game.deal()
        XCTAssertEqual(hands.map(\.count), [14, 13, 13, 13])
        XCTAssertEqual(hands.joined().sorted(), game.players.flatMap(\.hand).sorted())
        XCTAssertTrue(game.lastDrawn.map { hands[$0.seat].contains($0.card) } == true)
        for (seat, hand) in hands.enumerated() {
            game.setHand(hand, seat: seat)
        }
        return game
    }

    private func claim(_ kind: ClaimKind, seat: Int, card: Int, in game: GameEngine,
                       file: StaticString = #filePath, line: UInt = #line) throws {
        let option = try XCTUnwrap(game.collectClaims().first {
            $0.seat == seat && $0.kind == kind && $0.card == card
        }, file: file, line: line)
        XCTAssertTrue(game.apply(claim: option), file: file, line: line)
    }

    private func passClaims(in game: GameEngine,
                            file: StaticString = #filePath, line: UInt = #line) {
        while game.phase == .claiming {
            guard game.passNextAvailableClaim() else {
                return XCTFail("Claim window did not advance", file: file, line: line)
            }
        }
    }

    private func settled(_ game: GameEngine, net: [Int],
                         file: StaticString = #filePath, line: UInt = #line) throws -> Settlement {
        XCTAssertEqual(game.phase, .gameOver, file: file, line: line)
        let result = try XCTUnwrap(game.settlement, file: file, line: line)
        XCTAssertEqual((0..<4).map { result.scoreChanges[$0, default: 0] }, net, file: file, line: line)
        XCTAssertEqual(game.players.map(\.score), net, file: file, line: line)
        return result
    }

    func testMingGangOnFirstChickenThenReplacementWinChargesEachPayerOnce() throws {
        let game = deal(seed: 5740, hands: [
            [1,2,3,4,4,8,9,12,16,18,19,21,22,25],
            [1,2,3,5,10,11,12,19,19,19,22,23,24],
            [1,5,6,6,7,8,16,17,18,23,25,25,27],
            [1,2,2,6,7,9,9,15,20,21,21,24,26],
        ], chicken: true)
        XCTAssertTrue(game.discard(19))
        try claim(.gang, seat: 1, card: 19, in: game)
        XCTAssertEqual(game.lastDrawn?.card, 5)
        XCTAssertTrue(game.selfDrawWin(seat: 1))

        // Each opponent pays 5 (平胡) + 25 (杠开) + 4 × 2 (幺鸡).
        // The discarder alone pays another 2 (责任鸡) + 5 (明豆).
        let result = try settled(game, net: [-45, 121, -38, -38])
        let winner = try XCTUnwrap(result.winners.first)
        XCTAssertEqual(winner.pattern, .pingHu)
        XCTAssertEqual(winner.extras, [.gangKai: 25])
        XCTAssertEqual(result.pointsPayout(for: winner), 90)
        XCTAssertEqual(winner.chickenScore, 26)
        XCTAssertEqual(winner.douScore, 5)
        XCTAssertEqual(result.douDetails.map(\.kind), [.ming])
        XCTAssertEqual(result.douDetails.first?.fromSeat, 0)
        XCTAssertEqual(result.chickenDetails.filter { $0.kind == .yao && $0.isGang }.count, 4)
        XCTAssertEqual(result.chickenDetails.first { $0.kind == .responsibility }?.payerSeats, [0])
    }

    func testConcealedGangAndEnabledChickensDoNotScoreAfterDrawCheck() throws {
        let game = deal(seed: 227, hands: [
            [2,2,2,2,3,4,5,6,10,11,12,22,23,24],
            [1,8,9,12,12,15,16,18,21,24,25,25,27],
            [1,5,8,9,13,14,18,19,19,20,21,26,27],
            [3,3,5,10,14,15,16,20,20,22,23,23,27],
        ], chicken: true)
        XCTAssertTrue(game.declareGang(seat: 0, card: 2))
        // Keep each resting hand intact by discarding every draw through exhaustion.
        while game.phase == .discarding {
            let drawn = try XCTUnwrap(game.lastDrawn?.card)
            XCTAssertTrue(game.discard(drawn))
            passClaims(in: game)
        }

        let result = try settled(game, net: [15, -5, -5, -5])
        XCTAssertEqual(result.winners.map(\.seat), [0])
        let winner = try XCTUnwrap(result.winners.first)
        XCTAssertEqual(winner.pattern, .pingHu)
        XCTAssertEqual(result.pointsPayout(for: winner), 15)
        XCTAssertEqual(winner.douScore, 0)
        XCTAssertEqual(winner.chickenScore, 0)
        XCTAssertEqual(game.douRecords.map(\.kind), [.men])
        XCTAssertTrue(result.douDetails.isEmpty)
        XCTAssertTrue(result.chickenDetails.isEmpty)
    }

    /// Seat one pungs four of characters and draws its fourth copy on its next turn.
    /// Seat two waits on 1/4 with 2-3 in hand and can legally rob that very tile.
    private func awaitingRobGang() throws -> GameEngine {
        let game = deal(seed: 142225, hands: [
            [2,4,6,7,7,8,8,17,19,19,21,25,27,27],
            [1,2,3,4,4,5,9,10,11,12,22,23,24],
            [2,3,10,11,12,13,14,15,22,23,24,26,26],
            [5,6,6,7,13,16,17,18,18,20,21,23,27],
        ])
        try openRobWindow(in: game, card: 4, discardAfterPung: 9)
        return game
    }

    private func openRobWindow(in game: GameEngine, card: Int, discardAfterPung: Int) throws {
        XCTAssertTrue(game.discard(card))
        try claim(.peng, seat: 1, card: card, in: game)
        XCTAssertTrue(game.discard(discardAfterPung))
        passClaims(in: game)
        for seat in [2, 3, 0] {
            XCTAssertEqual(game.currentSeat, seat)
            let drawn = try XCTUnwrap(game.lastDrawn?.card)
            XCTAssertTrue(game.discard(drawn))
            passClaims(in: game)
        }
        XCTAssertEqual(game.lastDrawn?.card, card)
        XCTAssertTrue(game.declareBuGang(seat: 1, card: card))
        XCTAssertTrue(game.isRobbingGang)
        XCTAssertTrue(game.douRecords.isEmpty)
    }

    func testPassedRobGangCompletesZhuanWanAndAllThreeOpponentsPay() throws {
        let game = try awaitingRobGang()
        XCTAssertTrue(game.passClaim(seat: 2))
        XCTAssertEqual(game.lastDrawn?.card, 5)
        XCTAssertTrue(game.selfDrawWin(seat: 1))

        // Each opponent pays 5 (平胡) + 25 (杠开) + 5 (转弯豆).
        let result = try settled(game, net: [-35, 105, -35, -35])
        XCTAssertEqual(result.douDetails.map(\.kind), [.zhuanWan])
        XCTAssertEqual(result.winners.first?.douScore, 15)
        XCTAssertEqual(result.winners.first?.extras, [.gangKai: 25])
    }

    func testRobbedUpgradeNeverPaysDouOrDrawsAReplacement() throws {
        let game = try awaitingRobGang()
        let remaining = game.wall.remaining
        try claim(.hu, seat: 2, card: 4, in: game)

        // Only the seat attempting the upgrade pays 5 (平胡) + 25 (抢杠).
        let result = try settled(game, net: [0, -30, 30, 0])
        XCTAssertEqual(game.wall.remaining, remaining)
        XCTAssertEqual(game.players[1].melds.map(\.kind), [.peng])
        XCTAssertTrue(result.douDetails.isEmpty)
        XCTAssertEqual(result.winners.first?.extras, [.robGang: 25])
    }

    private func checkChickenOwnership(in game: GameEngine, card: Int, kind: ChickenKind,
                                       share: Int, net: [Int]) throws {
        let remaining = game.wall.remaining
        try claim(.hu, seat: 2, card: card, in: game)
        let result = try settled(game, net: net)
        let winner = try XCTUnwrap(result.winners.first)
        XCTAssertEqual(result.loserSeats, [1])
        XCTAssertEqual(result.pointsPayout(for: winner), 30) // 平胡 5 + 抢杠 25, both paid by seat one.
        XCTAssertEqual(winner.chickenScore, share * 3)
        XCTAssertTrue(result.douDetails.isEmpty)
        XCTAssertFalse(game.isRobbingGang)
        XCTAssertEqual(game.wall.remaining, remaining)
        XCTAssertEqual(game.players[1].melds.map(\.kind), [.peng])
        XCTAssertEqual(game.players[1].melds.first?.cards, [card, card, card])

        let tiles = result.chickenDetails.filter { $0.kind == kind && $0.card == card }
        XCTAssertEqual(tiles.count, 4)
        XCTAssertEqual(tiles.filter { $0.ownerSeat == 1 }.count, 3)
        let robbed = tiles.filter { $0.ownerSeat == 2 }
        XCTAssertEqual(robbed.count, 1)
        let tile = try XCTUnwrap(robbed.first)
        XCTAssertEqual(tile.payerSeats.sorted(), [0, 1, 3])
        XCTAssertEqual(tile.points, share)
        XCTAssertFalse(tile.isGang)
        XCTAssertFalse(tile.isBao)
    }

    func testRobbedWuGuChickenBelongsToTheWinner() throws {
        let game = deal(seed: 206, hands: [
            [2,3,8,8,17,18,18,19,23,23,24,25,26,27],
            [4,5,10,11,12,12,13,14,17,17,20,21,22],
            [1,1,4,5,6,7,8,9,10,11,12,15,16],
            [2,5,8,13,18,19,20,23,24,25,26,26,27]
        ], chicken: true)
        try openRobWindow(in: game, card: 17, discardAfterPung: 5)
        // Seat one keeps 3 × 2 from each opponent and 2 responsibility points from seat zero.
        try checkChickenOwnership(in: game, card: 17, kind: .wuGu, share: 2, net: [-10, -12, 30, -8])
    }

    func testRobbedGoldWuGuChickenPaysTripleToTheWinner() throws {
        let game = deal(seed: 10065, hands: [
            [10,13,14,17,18,19,19,21,22,23,24,25,25,27],
            [7,8,8,8,9,13,14,15,17,17,20,21,22],
            [1,1,1,2,3,3,4,4,5,5,6,15,16],
            [10,14,14,18,19,20,21,23,24,24,25,26,27]
        ], chicken: true)
        try openRobWindow(in: game, card: 17, discardAfterPung: 8)
        XCTAssertEqual(game.wall.peekFirstUnwound(), 27)
        // Nine of bamboo makes the chicken payments triple, including responsibility.
        try checkChickenOwnership(in: game, card: 17, kind: .wuGu, share: 6, net: [-30, 24, 30, -24])
    }

    func testRobbedTileBecomesChickenThroughTheFlip() throws {
        let game = deal(seed: 37160, hands: [
            [3,4,5,7,11,12,15,17,18,19,22,23,24,26],
            [1,2,4,4,14,15,16,20,20,21,21,22,22],
            [2,2,5,6,7,8,9,10,10,11,11,12,12],
            [3,7,11,14,15,17,18,21,22,23,25,27,27]
        ], chicken: true)
        try openRobWindow(in: game, card: 4, discardAfterPung: 2)
        XCTAssertEqual(game.wall.peekFirstUnwound(), 3)
        // 4万 counts through the 3万 flip; the earlier pung has no first-chicken responsibility.
        try checkChickenOwnership(in: game, card: 4, kind: .fanPai, share: 2, net: [-8, -14, 30, -8])
    }

    func testHotCannonBurnsOwnMingDouButStillPaysEarlierConcealedGang() throws {
        let game = deal(seed: 42, hands: [
            [4,7,7,7,7,8,9,10,11,13,16,20,21,21],
            [1,4,4,4,5,8,11,13,15,16,17,26,27],
            [1,2,3,5,10,11,12,19,20,21,22,23,24],
            [3,8,9,14,16,18,18,19,22,23,24,24,27],
        ])
        XCTAssertTrue(game.declareGang(seat: 0, card: 7))
        XCTAssertTrue(game.discard(4))
        try claim(.gang, seat: 1, card: 4, in: game)
        XCTAssertEqual(game.douRecords.map(\.kind), [.men, .ming])
        XCTAssertTrue(game.discard(5))
        try claim(.hu, seat: 2, card: 5, in: game)

        // Everyone pays seat zero 5. Seat one forfeits its 明豆 and pays seat two 30.
        let result = try settled(game, net: [15, -35, 25, -5])
        XCTAssertEqual(result.douDetails.map(\.seat), [0])
        XCTAssertEqual(result.douDetails.map(\.kind), [.men])
        XCTAssertEqual(result.winners.first?.extras, [.hotCannon: 25])
    }
}
