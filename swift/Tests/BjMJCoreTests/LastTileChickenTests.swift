import XCTest
@testable import BjMJCore
@testable import BjMJGame

final class LastTileChickenTests: XCTestCase {
    func testLastTileSelfDrawDoesNotInventFlippedChickenOrGold() throws {
        // 找到牌墙最后一张为九条的确定性洗牌：如果错误地拿胡张翻牌，
        // 它会产生幺鸡金鸡，因而能同时发现伪造本鸡和错误乘三。
        let seed = try XCTUnwrap((UInt64(0)..<200).first { candidate in
            var wall = Wall(seed: candidate)
            var last = 0
            while let tile = wall.draw() { last = tile }
            return last == 27
        })
        let game = GameEngine(seed: seed)
        game.deal()
        for seat in 0..<4 { game.setHand([1], seat: seat) }

        // 依照引擎正常出牌、过牌和摸牌循环耗尽牌墙。
        while game.wall.remaining > 0 {
            XCTAssertEqual(game.phase, .discarding)
            game.setHand([2], seat: game.currentSeat)
            XCTAssertTrue(game.discard(2))
            XCTAssertTrue(game.passAllClaims())
        }
        let winner = game.currentSeat
        XCTAssertEqual(game.lastDrawn?.card, 27)
        game.setHand([1,1,4,4,7,7,10,10,13,13,19,19,27,27], seat: winner)
        XCTAssertTrue(game.selfDrawWin(seat: winner))

        let records = try XCTUnwrap(game.settlement?.chickenDetails)
        XCTAssertEqual(records.count, 2)
        XCTAssertTrue(records.allSatisfy { $0.kind == .yao && $0.card == 19 })
        XCTAssertTrue(records.allSatisfy { !$0.isGold && $0.points == 2 })
    }
}
