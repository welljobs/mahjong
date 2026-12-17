import Foundation

/// 毕节特殊牌型判定。移植/修正自 q_algorithm/mjlib_lua/special.lua 与 hutype.lua。
public enum SpecialHands {
    /// 地龙听张：暗手五对，另有一组碰牌，等待该碰牌的第四张。
    public static func diLongWaits(
        hand: [Int], melds: [Int], guiCard: Int = 0
    ) -> [Int] {
        guard guiCard == 0, hand.count == 10, melds.count == 3,
              let meldCard = melds.first,
              (1...Card.count).contains(meldCard),
              melds.allSatisfy({ $0 == meldCard }) else { return [] }

        let counts = HandCounts(hand)
        guard counts[meldCard] == 0,
              (1...Card.count).allSatisfy({ counts[$0] == 0 || counts[$0] == 2 }) else {
            return []
        }
        return [meldCard]
    }

    /// 地龙胡牌：将胡牌张从暗手移除后，剩余牌必须符合地龙听张结构。
    public static func isDiLong(
        hand: [Int], melds: [Int], winCard: Int, guiCard: Int = 0
    ) -> Bool {
        guard let meldCard = melds.first,
              winCard == 0 || winCard == meldCard else { return false }
        var waitingHand = hand
        guard let index = waitingHand.firstIndex(of: meldCard) else { return false }
        waitingHand.remove(at: index)
        return diLongWaits(hand: waitingHand, melds: melds, guiCard: guiCard)
            .contains(meldCard)
    }

    /// 七对：7 个对子，无癞子。
    public static func isSevenPairs(_ hand: [Int]) -> Bool {
        let counts = HandCounts(hand)
        guard hand.count == 14, counts.total == 14 else { return false }
        var sum = 0
        for i in 1...Card.count {
            let c = counts[i]
            if c != 0 && c != 2 && c != 4 { return false }
            sum += c
        }
        return sum == 14
    }

    /// 七对（带癞子）：奇数张的非癞子牌数量 <= 癞子张数。
    public static func isSevenPairs(_ hand: [Int], guiCard: Int) -> Bool {
        guard guiCard == 0 || (1...Card.count).contains(guiCard) else { return false }
        guard guiCard > 0 else { return isSevenPairs(hand) }
        let counts = HandCounts(hand)
        guard hand.count == 14, counts.total == 14,
              (1...Card.count).allSatisfy({ counts[$0] <= 4 }) else { return false }
        let guiNum = counts[guiCard]
        var remain = 0
        var needGui = 0
        for i in 1...Card.count where i != guiCard {
            let c = counts[i]
            remain += c
            if c == 1 || c == 3 { needGui += 1 }
        }
        return remain + guiNum == 14 && guiNum >= needGui
    }

    /// 七对独有的听张；无副露时调用，已有四张的牌不能再摸到。
    public static func sevenPairsWaits(hand: [Int], guiCard: Int = 0) -> [Int] {
        guard hand.count == 13 else { return [] }
        let counts = HandCounts(hand)
        guard counts.total == hand.count,
              (1...Card.count).allSatisfy({ counts[$0] <= 4 }) else { return [] }
        return (1...Card.count).filter { card in
            counts[card] < 4 && isSevenPairs(hand + [card], guiCard: guiCard)
        }
    }

    /// 龙七对：七对中有四张相同的牌（1/2/3 组四张均可）。
    /// - Returns: 四张牌的组数（0 表示不是龙七对）
    public static func dragonPairGroups(_ hand: [Int], guiCard: Int = 0) -> Int {
        guard guiCard == 0 || (1...Card.count).contains(guiCard) else { return 0 }
        guard isSevenPairs(hand, guiCard: guiCard) else { return 0 }
        let counts = HandCounts(hand)
        var quadruples = 0
        var singles = 0
        for i in 1...Card.count {
            let c = counts[i]
            if i == guiCard { continue }
            if c == 4 { quadruples += 1 }
            if c == 1 || c == 3 { singles += 1 }
        }
        let guiNum = guiCard > 0 ? counts[guiCard] : 0
        // 需要一个"将"由四张组承担时，四张组可视为两对
        guard quadruples >= 1 else { return 0 }
        guard singles <= guiNum else { return 0 }
        let total = counts.total
        guard total == 14 else { return 0 }
        return quadruples
    }

    /// 碰碰胡：所有面子均为刻子/杠，且只有一个对子（无顺子）。
    /// 已碰、杠的面子独立成立；判断暗手时只传剩余手牌。
    public static func isAllTriplets(_ hand: [Int]) -> Bool {
        let counts = HandCounts(hand)
        var pairCount = 0
        for i in 1...Card.count {
            let c = counts[i]
            if c == 0 || c == 3 || c == 4 { continue }
            if c == 2 {
                pairCount += 1
                continue
            }
            return false
        }
        return pairCount == 1
    }

    /// 有癞子的暗手大对子。已有碰／杠是完整刻子，不需要传入。
    public static func isAllTriplets(_ hand: [Int], guiCard: Int) -> Bool {
        isAllTriplets(hand, guiCard: guiCard, pairIncluding: nil)
    }

    /// 指定胡牌张时，将牌必须实际使用该张牌，供清单吊判定。
    static func isAllTriplets(_ hand: [Int], guiCard: Int, pairIncluding winningCard: Int?) -> Bool {
        guard (1...Card.count).contains(guiCard), hand.count >= 2,
              hand.count % 3 == 2 else { return false }
        if let winningCard, !hand.contains(winningCard) { return false }
        let counts = HandCounts(hand)
        guard counts.total == hand.count,
              (1...Card.count).allSatisfy({ counts[$0] <= 4 }) else { return false }
        let guiCount = counts[guiCard]
        // 枚举将牌的自然牌数量，余下自然牌由癞子补成刻子。
        for pairCard in 1...Card.count where pairCard != guiCard {
            let pairCount = counts[pairCard]
            for naturalPairCount in 0...min(2, pairCount) {
                if let winningCard {
                    let pairUsesWin = winningCard == guiCard
                        ? naturalPairCount < 2
                        : winningCard == pairCard && naturalPairCount > 0
                    if !pairUsesWin { continue }
                }
                var needed = 2 - naturalPairCount
                for card in 1...Card.count where card != guiCard {
                    let remainder = counts[card] - (card == pairCard ? naturalPairCount : 0)
                    needed += (3 - remainder % 3) % 3
                }
                if needed <= guiCount && (guiCount - needed) % 3 == 0 { return true }
            }
        }
        return false
    }

    /// 清一色：所有牌属于同一花色。
    public static func isPureOneSuit(_ hand: [Int]) -> Bool {
        let counts = HandCounts(hand)
        var suit: Suit?
        for s in Suit.allCases {
            if counts.cardCount(suit: s) > 0 {
                if suit != nil { return false }
                suit = s
            }
        }
        return suit != nil
    }
}
