import Foundation

/// 牌计数数组，下标 0..27（0 闲置，1..27 对应牌）。
public struct HandCounts {
    public var counts: [Int]

    public init() {
        counts = [Int](repeating: 0, count: Card.count + 1)
    }

    public init(_ cards: [Int]) {
        self.init()
        for c in cards where (1...Card.count).contains(c) {
            counts[c] += 1
        }
    }

    public subscript(_ index: Int) -> Int {
        get { counts[index] }
        set { counts[index] = newValue }
    }

    public var total: Int { counts.reduce(0, +) }

    /// 每个花色的计数串展开成十进制 key，例如 1万2万5万5万 -> 110020000。
    public func key(suit: Suit) -> Int {
        var key = 0
        for i in suit.from...suit.to {
            key = key * 10 + counts[i]
        }
        return key
    }

    public func cardCount(suit: Suit) -> Int {
        (suit.from...suit.to).reduce(0) { $0 + counts[$1] }
    }
}
