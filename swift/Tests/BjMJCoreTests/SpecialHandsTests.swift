import XCTest
@testable import BjMJCore

final class SpecialHandsTests: XCTestCase {
    func testSevenPairsAcceptsSevenPairsAndAQuadAsTwoPairs() {
        let sevenPairs = [1,1,2,2,3,3,4,4,5,5,6,6,7,7]
        let oneQuad = [1,1,1,1,2,2,3,3,4,4,5,5,6,6]

        XCTAssertTrue(SpecialHands.isSevenPairs(sevenPairs))
        XCTAssertTrue(SpecialHands.isSevenPairs(oneQuad))
    }

    func testSevenPairsRejectsWrongLengthAndOddUnmatchedTile() {
        XCTAssertFalse(SpecialHands.isSevenPairs([1,1,2,2,3,3,4,4,5,5,6,6,7]))
        XCTAssertFalse(SpecialHands.isSevenPairs([1,1,2,2,3,3,4,4,5,5,6,6,7,8]))
    }

    func testSevenPairsUsesOnlyEnoughGuiTilesToPairOddCounts() {
        let oneGuiCompletesPair = [1,2,2,3,3,4,4,5,5,6,6,7,7,27]
        let oneGuiCannotPairTwoSingles = [1,2,3,3,4,4,5,5,6,6,7,7,8,27]

        XCTAssertTrue(SpecialHands.isSevenPairs(oneGuiCompletesPair, guiCard: 27))
        XCTAssertFalse(SpecialHands.isSevenPairs(oneGuiCannotPairTwoSingles, guiCard: 27))
    }

    func testSpecialHandsRejectInvalidGuiIndices() {
        let validPairs = [1,1,1,1,2,2,3,3,4,4,5,5,6,6]
        for guiCard in [-1, 28, Int.max] {
            XCTAssertFalse(SpecialHands.isSevenPairs(validPairs, guiCard: guiCard))
            XCTAssertEqual(SpecialHands.dragonPairGroups(validPairs, guiCard: guiCard), 0)
        }
    }

    func testDragonPairGroupsCountsOneAndMultipleQuads() {
        let oneQuad = [1,1,1,1,2,2,3,3,4,4,5,5,6,6]
        let twoQuads = [1,1,1,1,2,2,2,2,3,3,4,4,5,5]
        let noQuad = [1,1,2,2,3,3,4,4,5,5,6,6,7,7]

        XCTAssertEqual(SpecialHands.dragonPairGroups(oneQuad), 1)
        XCTAssertEqual(SpecialHands.dragonPairGroups(twoQuads), 2)
        XCTAssertEqual(SpecialHands.dragonPairGroups(noQuad), 0)
    }

    func testAllTripletsAcceptsTripletsAndOnePairButRejectsSequences() {
        XCTAssertTrue(SpecialHands.isAllTriplets([1,1,1,10,10,10,19,19,19,27,27]))
        XCTAssertFalse(SpecialHands.isAllTriplets([1,2,3,10,10,10,19,19,19,27,27]))
        XCTAssertFalse(SpecialHands.isAllTriplets([1,1,1,10,10,10,19,19,20,27,27]))
    }

    func testPureOneSuitRequiresAtLeastOneValidTileAndRejectsMixedSuits() {
        XCTAssertTrue(SpecialHands.isPureOneSuit([1,2,3,8,9]))
        XCTAssertFalse(SpecialHands.isPureOneSuit([1,2,10]))
        XCTAssertFalse(SpecialHands.isPureOneSuit([]))
    }
}
