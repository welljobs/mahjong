import XCTest
@testable import BjMJCore

final class PatternRegressionTests: XCTestCase {
    func testSevenPairsOnlyWaitIsFound() {
        let hand = [1,1,4,4,7,7,10,10,13,13,16,16,27]
        XCTAssertEqual(SpecialHands.sevenPairsWaits(hand: hand), [27])
        XCTAssertFalse(HuJudge.ting(hand).contains(27))
    }

    func testSevenPairsWaitRejectsFifthCopyAndInvalidHands() {
        let hand = [1,1,1,1,2,2,3,3,4,4,5,5,6]
        XCTAssertEqual(SpecialHands.sevenPairsWaits(hand: hand), [6])
        XCTAssertEqual(SpecialHands.sevenPairsWaits(hand: Array(hand.dropLast())), [])
        XCTAssertEqual(SpecialHands.sevenPairsWaits(hand: hand, guiCard: 28), [])
        XCTAssertFalse(SpecialHands.isSevenPairs([1,1,1,1,1,2,2,3,3,4,4,5,5,27], guiCard: 27))
    }

    func testSevenPairsWaitWithGui() {
        let hand = [1,1,4,4,7,7,10,10,13,13,16,16,27]
        let waits = SpecialHands.sevenPairsWaits(hand: hand, guiCard: 27)
        XCTAssertTrue(waits.contains(2))
        XCTAssertTrue(waits.contains(27))
    }

    func testQuadInOrdinaryHandIsNotDragonSevenPairs() {
        let hand = [1,1,1,1,2,3,4,5,6,7,8,9,10,10]
        XCTAssertTrue(HuJudge.isHu(hand))
        XCTAssertFalse(SpecialHands.isSevenPairs(hand))
        XCTAssertEqual(FanCalculator.recognize(hand: hand, winCard: 9), .pingHu)
    }

    func testDragonPairsWithMultipleQuadsAreNotDiLong() {
        let mixed = [1,1,1,1,10,10,10,10,2,2,3,3,4,4]
        let pure = [1,1,1,1,2,2,2,2,3,3,4,4,5,5]
        XCTAssertEqual(FanCalculator.recognize(hand: mixed, winCard: 4), .longQiDui)
        XCTAssertEqual(FanCalculator.recognize(hand: pure, winCard: 5), .qingLongQi)
    }

    func testPureDiLongIsRecognizedAsPure() {
        let hand = [1,1,2,2,3,3,4,4,5,5,6]
        XCTAssertEqual(FanCalculator.recognize(hand: hand, melds: [6,6,6], winCard: 6), .qingDiLong)
    }

    func testPureSingleWaitTakesPriorityOverPureTriplets() {
        let hand = [1,1,1,2,2,2,3,3,3,4,4,4,5,5]
        XCTAssertEqual(FanCalculator.recognize(hand: hand, winCard: 5), .danDiao)
        XCTAssertEqual(FanCalculator.recognize(hand: hand, winCard: 4), .qingDaDui)
    }
}
