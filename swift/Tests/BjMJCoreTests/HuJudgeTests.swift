import XCTest
@testable import BjMJCore

final class HuJudgeTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        TableStore.shared.load()
    }

    /// 14 张标准胡牌：666万 + 444筒 + 234条 + 567条 + 55条(将)
    func testBasicWinNoGui() {
        let hand = [6,6,6, 13,13,13, 20,21,22, 23,24,25, 5,5]
        XCTAssertTrue(HuJudge.isHu(hand))
    }

    func testNotWin() {
        XCTAssertFalse(HuJudge.isHu([1,2,3, 10,11,12, 19,20,21, 4,5,6, 7]))
    }

    func testSevenPairsViaSpecial() {
        let hand = [1,1, 2,2, 3,3, 10,10, 11,11, 19,19, 20,20]
        XCTAssertTrue(SpecialHands.isSevenPairs(hand))
    }

    func testDragonSevenPairs() {
        // 1万×4, 2万×2, 3万×2, 4万×2, 5万×2, 6万×2 -> 龙七对
        let hand = [1,1,1,1, 2,2, 3,3, 4,4, 5,5, 6,6]
        XCTAssertEqual(SpecialHands.dragonPairGroups(hand), 1)
        XCTAssertTrue(SpecialHands.isSevenPairs(hand))
    }

    func testTing() {
        // 13 张：123万 + 456筒 + 789条 + 55万 + 68万，听 7万
        let hand = [1,2,3, 10,11,12, 19,20,21, 5,5, 6,8]
        XCTAssertEqual(HuJudge.ting(hand), [7])
    }

    func testGui() {
        // 1筒为癞子：123万 + 456万 + 789万 + 1筒×2
        let hand = [1,2,3, 4,5,6, 7,8,9, 10,10]
        XCTAssertTrue(HuJudge.isHu(hand, guiCard: 10))
    }

    func testGuiCanCompleteTheMissingPairButIsNotNaturalWhenDisabled() {
        let hand = [1,1,1,2,2,2,3,3,3,4,4,4,5,10]

        XCTAssertTrue(HuJudge.isHu(hand, guiCard: 10))
        XCTAssertFalse(HuJudge.isHu(hand))
    }

    func testInvalidGuiIndicesAreRejectedWithoutIndexingOutsideCounts() {
        let hand = [1,1,1,2,2,2,3,3,3,4,4,4,5,10]

        for guiCard in [-1, 28, Int.max] {
            XCTAssertFalse(HuJudge.isHu(hand, guiCard: guiCard))
        }
    }

    func testTableLoaded() {
        XCTAssertTrue(TableStore.shared.contains(key: 222000000, gui: 0, eye: false, isFeng: false))
    }
}
