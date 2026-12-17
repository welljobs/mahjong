import Foundation
import BjMJCore

public enum GamePhase: Sendable, Equatable {
    case dealing
    case drawing
    case discarding
    case claiming
    case settling
    case gameOver
}

public enum MeldKind: String, Sendable {
    case peng = "碰"
    case mingGang = "明杠"
    case anGang = "暗杠"
    case buGang = "补杠"
}

public struct Meld: Sendable {
    public let kind: MeldKind
    public let cards: [Int]
    public let fromSeat: Int?

    public init(kind: MeldKind, cards: [Int], fromSeat: Int? = nil) {
        self.kind = kind
        self.cards = cards
        self.fromSeat = fromSeat
    }

    public var douKind: DouKind? {
        switch kind {
        case .mingGang: return .ming
        case .anGang: return .men
        case .buGang: return .zhuanWan
        case .peng: return nil
        }
    }
}

public struct GangOption: Identifiable, Sendable {
    public let card: Int
    public let kind: MeldKind

    public var id: String { "\(kind.rawValue)-\(card)" }
    public var title: String {
        switch kind {
        case .anGang: return "暗杠 \(Card.string(card))"
        case .buGang: return "补杠 \(Card.string(card))"
        case .peng, .mingGang: return "杠 \(Card.string(card))"
        }
    }

    public init(card: Int, kind: MeldKind) {
        self.card = card
        self.kind = kind
    }
}

public struct PlayerState: Sendable {
    public var seat: Int
    public var hand: [Int]
    public var melds: [Meld]
    public var discards: [Int]
    public var isCalled: Bool
    public var passedWinThisRound: Bool
    public var score: Int

    public init(seat: Int) {
        self.seat = seat
        self.hand = []
        self.melds = []
        self.discards = []
        self.isCalled = false
        self.passedWinThisRound = false
        self.score = 0
    }

    public var allTiles: [Int] {
        hand + melds.flatMap { $0.cards }
    }
}

public enum ClaimKind: String, Sendable {
    case hu = "胡"
    case peng = "碰"
    case gang = "杠"
    case pass = "过"
}

public struct ClaimOption: Identifiable, Sendable {
    public let seat: Int
    public let kind: ClaimKind
    public let card: Int

    public var id: String { "\(seat)-\(kind.rawValue)-\(card)" }

    public init(seat: Int, kind: ClaimKind, card: Int) {
        self.seat = seat
        self.kind = kind
        self.card = card
    }
}

public struct GameEvent: Sendable {
    public let kind: EventKind
    public let seat: Int
    public let card: Int
    public let text: String

    public init(kind: EventKind, seat: Int, card: Int = 0, text: String = "") {
        self.kind = kind
        self.seat = seat
        self.card = card
        self.text = text
    }
}

public enum EventKind: String, Sendable {
    case deal = "发牌"
    case draw = "摸牌"
    case discard = "出牌"
    case peng = "碰"
    case gang = "杠"
    case hu = "胡牌"
    case passWin = "包牌"
    case baoTing = "报听"
    case settle = "结算"
    case drawGame = "流局"
}
