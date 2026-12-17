import Foundation

/// 按微乐「贵阳捉鸡」截图结算。
public enum Settler {
    public static func settle(
        contexts: [WinContext],
        douRecords: [DouRecord],
        chickenRecords: [ChickenRecord],
        hotCannonDiscarder: Int? = nil,
        robbedGangSeat: Int? = nil,
        cannonSeat: Int? = nil,
        revealedPlayers: [SeatReveal] = [],
        config: RuleConfig = RuleConfig()
    ) -> Settlement {
        let enabledChickens = config.chickenEnabled ? chickenRecords : []
        var result = Settlement(
            chickenDetails: enabledChickens,
            revealedPlayers: revealedPlayers
        )
        guard !contexts.isEmpty else { return result }

        let effectiveDou: [DouRecord]
        let effectiveChicken: [ChickenRecord]
        let hotSeat = hotCannonDiscarder ?? (contexts.contains { $0.kind == .hotCannon } ? cannonSeat : nil)
        if let hot = hotSeat {
            effectiveDou = douRecords.filter { $0.seat != hot }
            // 作废热炮者自己的鸡分收入及其包鸡、责任鸡付款，不影响其他鸡分转账。
            effectiveChicken = enabledChickens.filter { record in
                guard record.ownerSeat != hot else { return false }
                if record.kind == .responsibility {
                    return !record.payerSeats.contains(hot)
                }
                return !(record.isBao && record.payerSeats.contains(hot))
            }
            result.notes.append("热炮全烧：\(hot) 号座位的鸡分和豆分作废")
        } else {
            effectiveDou = douRecords
            effectiveChicken = enabledChickens
        }
        result.douDetails = effectiveDou
        result.chickenDetails = effectiveChicken

        for ctx in contexts {
            var scoring = ctx
            scoring.pattern = FanCalculator.recognize(
                hand: ctx.hand, melds: ctx.melds,
                winCard: ctx.winCard, guiCard: ctx.guiCard
            )
            var extras = FanCalculator.extras(for: scoring)
            let dou = douScoreFor(seat: ctx.seat, records: effectiveDou)
            let chicken = ctx.isCalled ? chickenScoreFor(seat: ctx.seat, records: effectiveChicken) : 0
            if scoring.pattern == .pingHu,
               [.selfDraw, .heaven, .gangShang].contains(scoring.kind),
               config.suGuaDouBonus > 0,
               dou == 0,
               chicken == 0 {
                // 素瓜豆按配置的总牌型分计算，不是在平胡分上再加一份。
                let adjustment = max(0, config.suGuaDouBonus - scoring.pattern.points)
                if adjustment > 0 { extras[.suGuaDou] = adjustment }
            }
            result.winners.append(SeatSettlement(
                seat: ctx.seat,
                pattern: scoring.pattern,
                patternPoints: scoring.pattern.points,
                extras: extras,
                douScore: dou,
                chickenScore: chicken
            ))
        }

        if let robbed = robbedGangSeat {
            result.notes.append("抢杠：\(robbed) 号座位承包抢杠胡牌型分及抢杠加分")
        }
        let payer = cannonSeat ?? robbedGangSeat ?? hotCannonDiscarder
        if config.multiWinEnabled, contexts.count > 1, let cannon = payer {
            result.notes.append("一炮多响：\(cannon) 号座位支付每位赢家的牌型分和额外分")
        }
        if let cannon = payer {
            result.loserSeats = [cannon]
        } else {
            result.loserSeats = (0..<4).filter { seat in
                !result.winners.contains { $0.seat == seat }
            }
        }
        return result
    }

    /// 明豆 5×1、转弯豆 5×3、闷豆 5×3。
    public static func douScoreFor(seat: Int, records: [DouRecord]) -> Int {
        records.filter { $0.seat == seat }.reduce(0) { $0 + $1.kind.points * $1.payerSeats.count }
    }

    /// 座位作为鸡分收入方的得分（含包鸡中的听牌者收入）。
    public static func chickenScoreFor(seat: Int, records: [ChickenRecord]) -> Int {
        records.filter { $0.ownerSeat == seat }.reduce(0) {
            $0 + $1.points * $1.payerSeats.count
        }
    }

    /// 座位作为付款方的鸡分支出。
    public static func chickenPayFor(seat: Int, records: [ChickenRecord]) -> Int {
        records.filter { $0.payerSeats.contains(seat) }.reduce(0) { $0 + $1.points }
    }

    /// 包牌赔付：听牌者放过本轮首张胡牌后再点炮，按自身胡牌牌型分赔三家。
    public static func passWinPenalty(pattern: BjPattern, seat: Int) -> Settlement {
        var result = Settlement()
        let penalty = pattern.points
        result.loserSeats = [seat]
        result.notes.append("包牌：\(seat) 号座位按 \(pattern.rawValue) \(penalty) 分赔付三家")
        return result
    }

    /// 黄牌查叫：流局时未听牌者向每个听牌者赔付其牌型番数。
    /// 四人全听或全未听时只结算已经成立的豆分。
    public static func drawCheck(
        listeningSeats: Set<Int>,
        patterns: [Int: BjPattern],
        douRecords: [DouRecord] = [],
        revealedPlayers: [SeatReveal] = []
    ) -> Settlement {
        var result = Settlement(
            douDetails: douRecords,
            revealedPlayers: revealedPlayers
        )
        let listening = listeningSeats.filter { (0..<4).contains($0) }
        guard !listening.isEmpty, listening.count < 4 else {
            result.notes.append("黄牌查叫：全员同状态，无查叫分")
            return result
        }
        let notListening = (0..<4).filter { !listeningSeats.contains($0) }
        for seat in listening {
            let pattern = patterns[seat] ?? .pingHu
            result.winners.append(SeatSettlement(
                seat: seat, pattern: pattern, patternPoints: pattern.points,
                douScore: douScoreFor(seat: seat, records: douRecords)
            ))
        }
        result.loserSeats = notListening
        result.notes.append("黄牌查叫：未听牌者向每个听牌者各赔付牌型分")
        return result
    }
}
