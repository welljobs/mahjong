import Foundation
import BjMJCore

/// 108 张牌墙：万/筒/条各 1-9 各 4 张。
public struct Wall {
    private(set) var tiles: [Int] = []
    private var index = 0

    public init(seed: UInt64? = nil) {
        var deck: [Int] = []
        for suit in Suit.allCases {
            for rank in 1...9 {
                deck.append(contentsOf: Array(repeating: Card.index(suit: suit, rank: rank), count: 4))
            }
        }
        if let seed = seed {
            var rng = SplitMix64(seed: seed)
            deck.shuffle(using: &rng)
        } else {
            deck.shuffle()
        }
        tiles = deck
    }

    public var remaining: Int { tiles.count - index }

    public mutating func draw() -> Int? {
        guard index < tiles.count else { return nil }
        let tile = tiles[index]
        index += 1
        return tile
    }

    public mutating func drawFromTail() -> Int? {
        guard index < tiles.count else { return nil }
        return tiles.removeLast()
    }

    /// 胡牌时翻开牌墙第一张未摸的牌，定翻牌鸡/本鸡。
    public func peekFirstUnwound() -> Int? {
        guard index < tiles.count else { return nil }
        return tiles[index]
    }
}

private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
