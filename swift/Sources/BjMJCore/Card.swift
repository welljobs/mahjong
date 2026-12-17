import Foundation

/// 贵阳麻将只用万/筒/条三门，共 108 张。
/// 牌索引沿用 q_algorithm：1..9 万，10..18 筒，19..27 条。
public enum Suit: Int, Sendable, CaseIterable, CustomStringConvertible {
    case wan = 0
    case tong = 1
    case tiao = 2

    public var from: Int { rawValue * 9 + 1 }
    public var to: Int { from + 8 }

    public var description: String {
        switch self {
        case .wan: return "万"
        case .tong: return "筒"
        case .tiao: return "条"
        }
    }
}

public enum Card {
    public static let count = 27

    public static func suit(of index: Int) -> Suit? {
        guard (1...27).contains(index) else { return nil }
        return Suit(rawValue: (index - 1) / 9)
    }

    public static func rank(of index: Int) -> Int {
        ((index - 1) % 9) + 1
    }

    public static func index(suit: Suit, rank: Int) -> Int {
        suit.from + rank - 1
    }

    public static func string(_ index: Int) -> String {
        guard let s = suit(of: index) else { return "?" }
        return "\(rank(of: index))\(s.description)"
    }
}
