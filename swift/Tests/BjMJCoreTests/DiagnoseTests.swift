import XCTest
@testable import BjMJCore

final class DiagnoseTests: XCTestCase {
    func testDiagnose() {
        TableStore.shared.load()
        let hand = [6,6,6, 13,13,13, 20,21,22, 23,24,25, 5,5]
        let c = HandCounts(hand)
        for s in Suit.allCases {
            let key = c.key(suit: s)
            let num = c.cardCount(suit: s)
            let yu = num % 3
            print("suit=\(s.description) key=\(key) num=\(num) yu=\(yu)")
            for g in 0...2 {
                let y = (num + g) % 3
                if y == 1 { continue }
                print("  g=\(g) eye=\(y == 2) contains=\(TableStore.shared.contains(key: key, gui: g, eye: (y == 2), isFeng: false))")
            }
        }
        print("isHu=\(HuJudge.isHu(hand))")
    }
}
