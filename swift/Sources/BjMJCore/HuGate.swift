import Foundation

/// 胡牌门槛。截图：有暗杠/明杠/补杠即有通行证，可点炮；否则平胡只能自摸。
/// 包牌：听牌者同一轮放过第一张点炮牌后，再有人打其胡牌张则不能胡（需赔付三家）。
public enum HuGate {
    public static func canWin(
        pattern: BjPattern,
        kind: WinKind,
        hasPassport: Bool,
        hasPassedThisRound: Bool = false,
        isYuanBaoDiscard: Bool = false,
        config: RuleConfig = RuleConfig()
    ) -> Bool {
        // 包牌优先级最高：放过本轮首张胡牌后，本轮不得再胡点炮
        if hasPassedThisRound && (kind == .discard || kind == .hotCannon) { return false }

        switch kind {
        case .selfDraw, .gangShang, .robGang, .hotCannon, .heaven, .earth:
            return true
        case .discard:
            break
        }
        if isYuanBaoDiscard { return true }
        if pattern != .pingHu { return true }
        return hasPassport || !config.pingHuNeedsSelfDraw
    }

    /// 三种豆都算通行证。
    public static func hasPassport(_ records: [DouRecord], seat: Int) -> Bool {
        records.contains { $0.seat == seat }
    }
}
