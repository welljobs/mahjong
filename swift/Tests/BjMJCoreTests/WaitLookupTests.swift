import XCTest
import BjMJCore

final class WaitLookupTests: XCTestCase {
    func testNaturalWaitsMatchAddingEveryTile() {
        var hands: [[Int]] = [[], [1], [0, 28, 10], [1, 1, 1, 1],
                              Array(repeating: 10, count: 10) + [19, 20, 21],
                              [Int.min, 0, 1, 1, 1, 10, 11, 12, 19, 19, 19, 27, 27, 27, 4, Int.max]]
        // Include every removal from legitimate shapes of all concealed sizes after melds.
        for pair in [1, 9, 10, 17, 19, 27] {
            var completed = [pair, pair]
            for meld in [[], [2, 3, 4], [21, 21, 21], [13, 14, 15], [25, 26, 27]] {
                completed += meld
                for index in completed.indices {
                    var wait = completed
                    wait.remove(at: index)
                    hands.append(wait)
                }
            }
        }
        var state: UInt64 = 0x72a0
        for i in 0..<180 {
            let hand = (0..<(i % 17)).map { _ -> Int in
                state = state &* 6364136223846793005 &+ 1
                return Int((state >> 32) % 30)
            }
            hands.append(hand)
        }
        for hand in hands {
            let reference = (1...Card.count).filter { HuJudge.isHu(hand + [$0]) }
            XCTAssertEqual(HuJudge.ting(hand), reference, "hand = \(hand)")
        }
    }
}
