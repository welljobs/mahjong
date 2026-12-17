import XCTest
@testable import BjMJCore

final class WildcardsAndPassTests: XCTestCase {
    func testGuiCompletesTripletForMixedAllTriplets() {
        let hand = [1,1,1,10,10,10,19,19,19,2,2,27,5,5]
        XCTAssertTrue(HuJudge.isHu(hand, guiCard: 27))
        XCTAssertEqual(FanCalculator.recognize(hand: hand, winCard: 27, guiCard: 27), .daDuiZi)
    }

    func testGuiCanCompletePairAndTripletWithExposedGang() {
        let hand = [1,1,1,2,2,27,4,4,27,5,5]
        XCTAssertEqual(FanCalculator.recognize(hand: hand, melds: [10,10,10,10], winCard: 27, guiCard: 27), .daDuiZi)
        XCTAssertTrue(SpecialHands.isAllTriplets([1,1,1,2,2,2,3,3,3,4,4,4,5,27], guiCard: 27))
    }

    func testGuiCannotTurnASequenceIntoAllTripletsWithoutEnoughWildcards() {
        let hand = [1,1,1,10,10,10,19,19,19,2,3,4,5,27]
        XCTAssertTrue(HuJudge.isHu(hand, guiCard: 27))
        XCTAssertFalse(SpecialHands.isAllTriplets(hand, guiCard: 27))
        XCTAssertEqual(FanCalculator.recognize(hand: hand, winCard: 27, guiCard: 27), .pingHu)
    }

    func testPassLockBlocksHotCannonUntilNextDrawButNotRobGang() {
        XCTAssertFalse(HuGate.canWin(pattern: .pingHu, kind: .hotCannon, hasPassport: false, hasPassedThisRound: true))
        XCTAssertTrue(HuGate.canWin(pattern: .pingHu, kind: .hotCannon, hasPassport: false, hasPassedThisRound: false))
        XCTAssertTrue(HuGate.canWin(pattern: .pingHu, kind: .robGang, hasPassport: false, hasPassedThisRound: true))
    }
}
