import Foundation

/// 判胡内核，移植自 q_algorithm/mjlib_lua/gui_table/hulib.lua。
/// 只处理万/筒/条三门（毕节 108 张），癞子以"指定牌索引"方式传入。
public enum HuJudge {
    /// - Parameters:
    ///   - hand: 手牌索引数组（1..27），可含癞子
    ///   - guiCard: 癞子牌索引；0 表示无癞子
    public static func isHu(_ hand: [Int], guiCard: Int = 0) -> Bool {
        guard guiCard == 0 || (1...Card.count).contains(guiCard) else { return false }
        var counts = HandCounts(hand)
        let guiNum = guiCard > 0 ? counts[guiCard] : 0
        if guiCard > 0 { counts[guiCard] = 0 }
        return isHu(counts: counts, guiNum: guiNum)
    }

    /// 听牌列表：加任意一张牌后能胡的牌集合。
    public static func ting(_ hand: [Int], guiCard: Int = 0) -> [Int] {
        if guiCard == 0 { return naturalWaits(hand) }
        var result: [Int] = []
        for c in 1...Card.count {
            var next = hand
            next.append(c)
            if isHu(next, guiCard: guiCard) { result.append(c) }
        }
        return result
    }

    private static let rankWeights = [100_000_000, 10_000_000, 1_000_000, 100_000, 10_000, 1_000, 100, 10, 1]

    /// 普通听张只改变一门的计数键，另外两门的查表结果可由全部候选共用。
    private static func naturalWaits(_ hand: [Int]) -> [Int] {
        let counts = HandCounts(hand)
        guard counts.total % 3 == 1 else { return [] }
        let tables = TableStore.shared
        let suits = Suit.allCases.map { suit in
            let number = counts.cardCount(suit: suit)
            let key = counts.key(suit: suit)
            let remainder = number % 3
            let complete = number == 0 || (remainder != 1 && tables.contains(
                key: key, gui: 0, eye: remainder == 2, isFeng: false
            ))
            return (number: number, key: key, complete: complete)
        }
        var waits = [Int]()
        for suit in Suit.allCases {
            let index = suit.rawValue
            // 三门均能拆成面子或面子加将，且全手补牌后总数为 3n+2，即恰有一对将。
            guard suits[(index + 1) % 3].complete, suits[(index + 2) % 3].complete else { continue }
            let remainder = (suits[index].number + 1) % 3
            guard remainder != 1 else { continue }
            for (offset, weight) in rankWeights.enumerated() {
                if tables.contains(key: suits[index].key + weight, gui: 0, eye: remainder == 2, isFeng: false) {
                    waits.append(suit.from + offset)
                }
            }
        }
        return waits
    }

    /// counts 中已将癞子牌清零。
    public static func isHu(counts: HandCounts, guiNum: Int) -> Bool {
        TableStore.shared.load()
        var totalNeedGui = 0
        var eyeNum = 0

        for suit in Suit.allCases {
            guard let need = needGui(counts: counts, suit: suit, guiNum: guiNum) else { return false }
            totalNeedGui += need.used
            if need.eye { eyeNum += 1 }
        }

        if eyeNum == 0 { return totalNeedGui + 2 <= guiNum }
        if eyeNum == 1 { return totalNeedGui <= guiNum }
        return totalNeedGui + eyeNum - 1 <= guiNum
    }

    /// 对单个花色：找最小的鬼牌分配数 i，使 (牌数+i)%3 != 1 且查表命中。
    private static func needGui(counts: HandCounts, suit: Suit, guiNum: Int) -> (used: Int, eye: Bool)? {
        let num = counts.cardCount(suit: suit)
        if num == 0 { return (0, false) }

        let key = counts.key(suit: suit)
        for i in 0...guiNum {
            let yu = (num + i) % 3
            if yu == 1 { continue }
            let eye = (yu == 2)
            if TableStore.shared.contains(key: key, gui: i, eye: eye, isFeng: false) {
                return (i, eye)
            }
        }
        return nil
    }
}
