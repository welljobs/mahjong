import Foundation

/// 贵阳捉鸡规则配置。默认值对齐微乐 App「贵阳捉鸡」规则页截图。
public struct RuleConfig: Sendable {
    /// 平胡是否必须自摸（有通行证可点炮）
    public var pingHuNeedsSelfDraw: Bool = true
    /// 癞子：0 关闭；传牌索引（10 = 一筒）启用（截图所在玩法无癞子）
    public var guiCard: Int = 0
    /// 素瓜豆的总牌型分；0 关闭，默认按清一色计分。
    public var suGuaDouBonus: Int = 25
    public var chickenEnabled: Bool = true
    public var multiWinEnabled: Bool = true

    public init() {}
}

/// 豆（杠）类型：三种豆每次均为 5 分，按豆型确定付款人数。
public enum DouKind: String, Sendable {
    case ming = "明豆"           // 明杠/点杠，一家付
    case zhuanWan = "转弯豆"     // 补杠，三家付
    case men = "闷豆"            // 暗杠，三家付

    public var payers: Int {
        switch self {
        case .ming: return 1
        case .zhuanWan, .men: return 3
        }
    }
    public var points: Int {
        5
    }
}

public struct DouRecord: Sendable {
    public let kind: DouKind
    public let seat: Int
    public let card: Int
    public let fromSeat: Int?

    public var payerSeats: [Int] {
        guard (0..<4).contains(seat) else { return [] }
        switch kind {
        case .ming:
            guard let fromSeat, (0..<4).contains(fromSeat), fromSeat != seat else { return [] }
            return [fromSeat]
        case .zhuanWan, .men:
            return (0..<4).filter { $0 != seat }
        }
    }

    public init(kind: DouKind, seat: Int, card: Int, fromSeat: Int? = nil) {
        self.kind = kind
        self.seat = seat
        self.card = card
        self.fromSeat = fromSeat
    }
}

public enum WinKind: String, Sendable {
    case selfDraw = "自摸"
    case discard = "点炮"
    case gangShang = "杠开"
    case robGang = "抢杠胡"
    case hotCannon = "热炮"
    case heaven = "天胡"
    case earth = "地和"
}

/// 鸡分的结算类别。
public enum ChickenKind: String, Sendable {
    case yao = "幺鸡"
    case wuGu = "乌骨鸡"
    case fanPai = "翻牌鸡"
    case benJi = "本鸡"
    case chongFeng = "冲鸡"
    case responsibility = "责任鸡"
    case gold = "金鸡"
    case bao = "普通包鸡"

    public func points(for _: Int) -> Int {
        switch self {
        case .chongFeng:
            return 4
        case .responsibility:
            return 2
        case .yao, .wuGu, .fanPai, .benJi, .gold, .bao:
            return 2
        }
    }
}

/// 幺鸡、乌骨鸡分别记录本局首张弃牌及其碰杠归属。
public struct FirstChickenDiscard: Sendable {
    public let card: Int
    public let seat: Int
    public var claimantSeat: Int?

    public init(card: Int, seat: Int, claimantSeat: Int? = nil) {
        self.card = card
        self.seat = seat
        self.claimantSeat = claimantSeat
    }
}

public struct ChickenMeld: Sendable {
    public let cards: [Int]
    public let isGang: Bool

    public init(cards: [Int], isGang: Bool) {
        self.cards = cards
        self.isGang = isGang
    }
}

public struct ChickenRecord: Sendable {
    public let kind: ChickenKind
    public let ownerSeat: Int
    public let payerSeats: [Int]
    public let card: Int
    public let isBao: Bool
    public let isGang: Bool
    public let isGold: Bool

    public var points: Int { kind.points(for: card) * (isGold ? 3 : 1) }
    public var displayKind: String {
        let category: String
        if kind == .responsibility {
            category = "责任鸡"
        } else if kind == .chongFeng {
            category = isBao ? "包冲鸡" : "冲鸡"
        } else if kind == .bao {
            category = isGang ? "杠鸡包赔" : "普通包鸡"
        } else if isGang {
            category = isBao ? "杠鸡包赔" : "杠鸡·\(kind.rawValue)"
        } else if isBao {
            category = "包\(kind.rawValue)"
        } else {
            category = kind.rawValue
        }
        return isGold && kind != .gold ? "金\(category)" : category
    }

    public init(
        kind: ChickenKind,
        ownerSeat: Int,
        payerSeats: [Int],
        card: Int,
        isBao: Bool = false,
        isGang: Bool = false,
        isGold: Bool = false
    ) {
        self.kind = kind
        self.ownerSeat = ownerSeat
        self.payerSeats = payerSeats
        self.card = card
        self.isBao = isBao
        self.isGang = isGang
        self.isGold = isGold
    }
}

/// 截图中全部牌型分。
public enum BjPattern: String, Sendable, CaseIterable {
    case pingHu = "平胡"
    case daDuiZi = "大对子"
    case xiaoQiDui = "小七对"
    case qingYiSe = "清一色"
    case qingDaDui = "清大对"
    case diLong = "地龙"
    case longQiDui = "龙七对"
    case qingQiDui = "清七对"
    case danDiao = "清单吊"
    case qingLongQi = "清龙七"
    case qingDiLong = "清地龙"

    public var points: Int {
        switch self {
        case .pingHu: return 5
        case .daDuiZi: return 15
        case .xiaoQiDui: return 25
        case .qingYiSe: return 25
        case .qingDaDui: return 40
        case .diLong: return 50
        case .longQiDui: return 50
        case .qingQiDui: return 50
        case .danDiao: return 50
        case .qingLongQi: return 75
        case .qingDiLong: return 75
        }
    }

    public var isSevenPairsFamily: Bool {
        switch self {
        case .xiaoQiDui, .longQiDui, .qingQiDui, .qingLongQi, .diLong, .qingDiLong: return true
        default: return false
        }
    }
}

/// 额外分（截图）。
public enum ExtraScore: String, Sendable {
    case tianHu = "天胡"                 // 50
    case yuanBao = "原报/杀原报"         // 50
    case baoTing = "报听/杀报"           // 25
    case hotCannon = "热炮"              // 25
    case gangKai = "杠开"                // 25
    case robGang = "抢杠"                // 25
    case suGuaDou = "素瓜豆"             // 平胡自摸且无鸡无豆，按清一色计分

    public var points: Int {
        switch self {
        case .tianHu: return 50
        case .yuanBao: return 50
        case .baoTing: return 25
        case .hotCannon: return 25
        case .gangKai: return 25
        case .robGang: return 25
        case .suGuaDou: return BjPattern.qingYiSe.points
        }
    }
}

public struct WinContext: Sendable {
    public let seat: Int
    public var pattern: BjPattern
    public let hand: [Int]
    public let melds: [Int]
    public let winCard: Int
    public let kind: WinKind
    public let guiCard: Int
    public let isBaoTing: Bool
    public let isShaBao: Bool
    public let isYuanBao: Bool
    public let isCalled: Bool            // 是否叫牌（听牌），决定鸡分是否结算
    public let douRecords: [DouRecord]
    public let chickenRecords: [ChickenRecord]
    public let consecutiveWins: Int
    public let isDealer: Bool

    public init(seat: Int, hand: [Int], melds: [Int] = [], winCard: Int, kind: WinKind,
                guiCard: Int = 0, isBaoTing: Bool = false, isShaBao: Bool = false,
                isYuanBao: Bool = false, isCalled: Bool = true,
                douRecords: [DouRecord] = [], chickenRecords: [ChickenRecord] = [],
                consecutiveWins: Int = 0, isDealer: Bool = false) {
        self.seat = seat
        self.pattern = .pingHu
        self.hand = hand
        self.melds = melds
        self.winCard = winCard
        self.kind = kind
        self.guiCard = guiCard
        self.isBaoTing = isBaoTing
        self.isShaBao = isShaBao
        self.isYuanBao = isYuanBao
        self.isCalled = isCalled
        self.douRecords = douRecords
        self.chickenRecords = chickenRecords
        self.consecutiveWins = consecutiveWins
        self.isDealer = isDealer
    }
}

public struct SeatSettlement: Sendable {
    public var seat: Int
    public var pattern: BjPattern
    public var patternPoints: Int
    public var extras: [ExtraScore: Int]
    public var douScore: Int
    public var chickenScore: Int

    public var total: Int {
        patternPoints + extras.values.reduce(0, +) + douScore + chickenScore
    }

    public init(seat: Int, pattern: BjPattern, patternPoints: Int,
                extras: [ExtraScore: Int] = [:], douScore: Int = 0, chickenScore: Int = 0) {
        self.seat = seat
        self.pattern = pattern
        self.patternPoints = patternPoints
        self.extras = extras
        self.douScore = douScore
        self.chickenScore = chickenScore
    }
}

/// 胡牌结算时公开的一家手牌及副露。
public struct SeatReveal: Sendable {
    public let seat: Int
    public let hand: [Int]
    public let exposedMelds: [Int]

    public init(seat: Int, hand: [Int], exposedMelds: [Int] = []) {
        self.seat = seat
        self.hand = hand
        self.exposedMelds = exposedMelds
    }
}

public struct Settlement: Sendable {
    public var winners: [SeatSettlement]
    public var loserSeats: [Int]
    public var douDetails: [DouRecord]
    public var chickenDetails: [ChickenRecord]
    public var notes: [String]
    public var revealedPlayers: [SeatReveal]

    public var scoreChanges: [Int: Int] {
        var changes: [Int: Int] = [:]
        for winner in winners {
            let pointsPerPayer = winner.patternPoints + winner.extras.values.reduce(0, +)
            // Each listed payer pays one full share; a discard win lists only its cannon seat.
            for payer in loserSeats where payer != winner.seat {
                changes[winner.seat, default: 0] += pointsPerPayer
                changes[payer, default: 0] -= pointsPerPayer
            }
        }

        for record in douDetails {
            for payer in record.payerSeats {
                changes[payer, default: 0] -= record.kind.points
                changes[record.seat, default: 0] += record.kind.points
            }
        }

        for record in chickenDetails {
            for payer in record.payerSeats {
                changes[payer, default: 0] -= record.points
                changes[record.ownerSeat, default: 0] += record.points
            }
        }
        return changes
    }

    public func pointsPayout(for winner: SeatSettlement) -> Int {
        let pointsPerPayer = winner.patternPoints + winner.extras.values.reduce(0, +)
        let payerCount = loserSeats.filter { $0 != winner.seat }.count
        return pointsPerPayer * payerCount
    }

    public init(winners: [SeatSettlement] = [], loserSeats: [Int] = [],
                douDetails: [DouRecord] = [], chickenDetails: [ChickenRecord] = [],
                notes: [String] = [], revealedPlayers: [SeatReveal] = []) {
        self.winners = winners
        self.loserSeats = loserSeats
        self.douDetails = douDetails
        self.chickenDetails = chickenDetails
        self.notes = notes
        self.revealedPlayers = revealedPlayers
    }
}
