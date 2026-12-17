import Foundation
import BjMJCore

private struct TingCacheKey: Hashable {
    let hand: [Int]
    let guiCard: Int
}

/// 贵阳捉鸡规则策略：优先听牌，再比较有效进张与保留的牌型。
/// 这是确定性规则逻辑，不是机器学习模型。不依赖大表，纯 Swift，适合移动端。
public final class RuleBasedPolicy {
    public let config: RuleConfig

    public init(config: RuleConfig = RuleConfig()) {
        self.config = config
    }

    // MARK: - 出牌

    /// 选择要打出的牌索引。
    public func chooseDiscard(hand: [Int], guiCard: Int = 0, melds: [Int] = []) -> Int? {
        rankedDiscardCandidates(hand: hand, guiCard: guiCard, melds: melds).first?.card
    }

    /// 出牌候选列表（按评分降序），供 UI 展示或上层选择。
    public func discardCandidates(
        hand: [Int], guiCard: Int = 0, melds: [Int] = []
    ) -> [(card: Int, score: Double)] {
        rankedDiscardCandidates(hand: hand, guiCard: guiCard, melds: melds)
    }

    private func rankedDiscardCandidates(
        hand: [Int], guiCard: Int, melds: [Int]
    ) -> [(card: Int, score: Double)] {
        let candidates = Array(Set(hand))
            .filter { guiCard == 0 || $0 != guiCard }
            .sorted()
        let handCounts = HandCounts(hand)
        var tingCache: [TingCacheKey: [Int]] = [:]
        return candidates.compactMap { card in
            var remaining = hand
            guard let idx = remaining.firstIndex(of: card) else { return nil }
            remaining.remove(at: idx)
            let score = evaluate(remaining, guiCard: guiCard, melds: melds, tingCache: &tingCache)
            return (card, score)
        }.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            // Equal scores: discard isolated tiles before breaking pairs.
            if handCounts[$0.card] != handCounts[$1.card] {
                return handCounts[$0.card] < handCounts[$1.card]
            }
            return $0.card < $1.card
        }
    }

    // MARK: - 碰/杠/胡决策

    /// 是否碰。碰后能听牌，或显著改善牌效率则碰。
    public func shouldPeng(
        hand: [Int], pairCard: Int, guiCard: Int = 0, melds: [Int] = []
    ) -> Bool {
        guard HandCounts(hand)[pairCard] >= 2 else { return false }
        var after = hand
        for _ in 0..<2 {
            if let idx = after.firstIndex(of: pairCard) { after.remove(at: idx) }
        }
        let beforeScore = evaluate(hand, guiCard: guiCard, melds: melds)
        let afterScore = evaluate(after, guiCard: guiCard, melds: melds)
        return afterScore >= beforeScore + 1.0
    }

    /// 是否杠。杠不改变向听但带来豆分与通行证，默认积极杠。
    public func shouldGang(
        hand: [Int], gangCard: Int, guiCard: Int = 0, fromDiscard: Bool = false
    ) -> Bool {
        guard gangCard != guiCard, (1...Card.count).contains(gangCard) else { return false }
        // 明杠的第四张牌来自别人的弃牌，暗杠则需要手里有四张。
        guard HandCounts(hand)[gangCard] >= (fromDiscard ? 3 : 4) else { return false }
        return true
    }

    /// 是否胡。有通行证或牌型非平胡时胡，包牌状态下不胡。
    public func shouldHu(
        hand: [Int], winCard: Int, kind: WinKind,
        hasPassport: Bool, hasPassedThisRound: Bool,
        isYuanBaoDiscard: Bool = false, guiCard: Int = 0
    ) -> Bool {
        let all = hand + ([.discard, .hotCannon, .robGang].contains(kind) ? [winCard] : [])
        guard HuJudge.isHu(all, guiCard: guiCard)
                || SpecialHands.isSevenPairs(all, guiCard: guiCard)
                || SpecialHands.dragonPairGroups(all, guiCard: guiCard) > 0 else {
            return false
        }
        let pattern = FanCalculator.recognize(hand: all, winCard: winCard, guiCard: guiCard)
        return HuGate.canWin(
            pattern: pattern, kind: kind, hasPassport: hasPassport,
            hasPassedThisRound: hasPassedThisRound,
            isYuanBaoDiscard: isYuanBaoDiscard, config: config
        )
    }

    // MARK: - 评估

    /// 已听牌时优先级高于最大进张数，避免为了效率拆掉听牌。
    public func evaluate(_ hand: [Int], guiCard: Int = 0, melds: [Int] = []) -> Double {
        var tingCache: [TingCacheKey: [Int]] = [:]
        return evaluate(hand, guiCard: guiCard, melds: melds, tingCache: &tingCache)
    }

    private func evaluate(
        _ hand: [Int], guiCard: Int, melds: [Int] = [],
        tingCache: inout [TingCacheKey: [Int]]
    ) -> Double {
        let ting = ting(hand + melds, guiCard: guiCard, cache: &tingCache)
        if !ting.isEmpty {
            return 100 + Double(ting.count * 10)
        }
        return Double(effectiveTiles(hand, melds: melds, guiCard: guiCard, cache: &tingCache).count)
    }

    /// 有效进张：摸到哪些牌后能听牌（或已听）。
    public func effectiveTiles(_ hand: [Int], guiCard: Int = 0) -> [Int] {
        var tingCache: [TingCacheKey: [Int]] = [:]
        return effectiveTiles(hand, melds: [], guiCard: guiCard, cache: &tingCache)
    }

    private func effectiveTiles(
        _ hand: [Int], melds: [Int], guiCard: Int, cache: inout [TingCacheKey: [Int]]
    ) -> [Int] {
        var result: [Int] = []
        let counts = HandCounts(hand + melds)
        var drawCandidates = Set<Int>()
        for card in hand {
            guard let suit = Card.suit(of: card) else { continue }
            let rank = Card.rank(of: card)
            for nearbyRank in max(1, rank - 2)...min(9, rank + 2) {
                drawCandidates.insert(Card.index(suit: suit, rank: nearbyRank))
            }
        }

        for tile in drawCandidates.sorted() {
            if guiCard > 0 && tile == guiCard { continue }
            guard counts[tile] < 4 else { continue }
            let drawnHand = hand + [tile]
            for discard in Set(drawnHand).filter({ $0 != tile }).sorted() {
                var afterDiscard = drawnHand
                guard let index = afterDiscard.firstIndex(of: discard) else { continue }
                afterDiscard.remove(at: index)
                if !ting(afterDiscard + melds, guiCard: guiCard, cache: &cache).isEmpty {
                    result.append(tile)
                    break
                }
            }
        }
        return result
    }

    private func ting(
        _ hand: [Int], guiCard: Int, cache: inout [TingCacheKey: [Int]]
    ) -> [Int] {
        let key = TingCacheKey(hand: hand.sorted(), guiCard: guiCard)
        if let result = cache[key] { return result }
        let result = HuJudge.ting(hand, guiCard: guiCard)
        cache[key] = result
        return result
    }

    public func effectiveTileCount(_ hand: [Int], guiCard: Int = 0) -> Int {
        effectiveTiles(hand, guiCard: guiCard).count
    }
}
