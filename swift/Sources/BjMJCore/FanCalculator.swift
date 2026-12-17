import Foundation

/// 贵阳捉鸡牌型识别与额外分。分值严格按微乐规则页截图。
public enum FanCalculator {
    /// 识别 14 张胡牌的牌型。
    public static func recognize(
        hand: [Int],
        melds: [Int] = [],
        winCard: Int,
        guiCard: Int = 0
    ) -> BjPattern {
        let all = hand + melds
        let pure = isPureOneSuit(all, guiCard: guiCard)
        if SpecialHands.isDiLong(
            hand: hand, melds: melds, winCard: winCard, guiCard: guiCard
        ) {
            return pure ? .qingDiLong : .diLong
        }

        let isPairs = melds.isEmpty && SpecialHands.isSevenPairs(hand, guiCard: guiCard)
        if isPairs {
            let quadruples = quadrupleGroups(hand, guiCard: guiCard)
            if pure {
                return quadruples > 0 ? .qingLongQi : .qingQiDui
            }
            if quadruples > 0 { return .longQiDui }
            return .xiaoQiDui
        }

        // 副露已固定为碰或杠，不能把同牌面的暗牌并入副露后再拆牌。
        let isTriplets = guiCard > 0
            ? SpecialHands.isAllTriplets(hand, guiCard: guiCard)
            : SpecialHands.isAllTriplets(hand)
        if isTriplets {
            if pure {
                let winsOnPair = guiCard > 0
                    ? SpecialHands.isAllTriplets(hand, guiCard: guiCard, pairIncluding: winCard)
                    : hand.filter { $0 == winCard }.count == 2
                return winsOnPair ? .danDiao : .qingDaDui
            }
            return .daDuiZi
        }
        return pure ? .qingYiSe : .pingHu
    }

    /// 额外分（不含鸡分/豆分）。
    public static func extras(for ctx: WinContext) -> [ExtraScore: Int] {
        var extras: [ExtraScore: Int] = [:]
        if ctx.kind == .heaven { extras[.tianHu] = ExtraScore.tianHu.points }
        if ctx.kind == .gangShang { extras[.gangKai] = ExtraScore.gangKai.points }
        if ctx.kind == .robGang { extras[.robGang] = ExtraScore.robGang.points }
        if ctx.kind == .hotCannon { extras[.hotCannon] = ExtraScore.hotCannon.points }
        if ctx.isYuanBao { extras[.yuanBao] = ExtraScore.yuanBao.points }
        else if ctx.isBaoTing || ctx.isShaBao { extras[.baoTing] = ExtraScore.baoTing.points }
        return extras
    }

    private static func quadrupleGroups(_ hand: [Int], guiCard: Int) -> Int {
        let counts = HandCounts(hand)
        return (1...Card.count).filter { $0 != guiCard && counts[$0] == 4 }.count
    }

    private static func isPureOneSuit(_ cards: [Int], guiCard: Int) -> Bool {
        let filtered = guiCard > 0 ? cards.filter { $0 != guiCard } : cards
        return SpecialHands.isPureOneSuit(filtered)
    }

}
