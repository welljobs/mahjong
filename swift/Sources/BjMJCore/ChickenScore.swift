import Foundation

/// 鸡分：按微乐「贵阳捉鸡」规则页截图。
/// 实际听牌玩家结算自身鸡分；未听牌玩家已亮出的鸡牌另按包鸡规则赔付。
public enum ChickenScore {
    public static let yaoJi = 19      // 一条（幺鸡）
    public static let wuGuJi = 17     // 八筒（乌骨鸡）

    public static func isFixedChicken(_ card: Int) -> Bool {
        card == yaoJi || card == wuGuJi
    }

    /// 翻牌鸡/本鸡：翻牌顺位 +1，9 回到 1。
    public static func chickenCard(from flippedCard: Int) -> Int {
        guard let suit = Card.suit(of: flippedCard) else { return 0 }
        let rank = Card.rank(of: flippedCard)
        return Card.index(suit: suit, rank: rank == 9 ? 1 : rank + 1)
    }

    /// 翻出的捉鸡牌是幺鸡或乌骨鸡时，鸡分按金鸡计算。
    public static func isGoldChicken(_ flippedCard: Int) -> Bool {
        isFixedChicken(chickenCard(from: flippedCard))
    }

    /// 收集鸡分记录。
    /// - Parameters:
    ///   - listeningSeats: 实际听牌的座位集合，不要求主动报听
    ///   - hands: 各座位当前手牌
    ///   - discards: 各座位本局打出的牌
    ///   - exposedMelds: 各座位已亮出的碰/杠牌组
    ///   - flippedCard: 胡牌时翻开的第一张牌（定本鸡）
    ///   - firstChickenDiscarder: 本局第一个打出幺鸡或乌骨鸡的座位
    ///   - firstChickenCard: 本局第一个打出的幺鸡或乌骨鸡
    ///   - firstChickenClaimant: 碰/杠走首只鸡的座位
    ///   - baoEnabled: 是否启用包鸡（未听牌者已亮出的鸡牌赔给听牌者）
    public static func collect(
        listeningSeats: Set<Int>,
        hands: [[Int]],
        discards: [[Int]],
        exposedMelds: [[ChickenMeld]] = [],
        flippedCard: Int,
        firstChickenDiscarder: Int?,
        firstChickenCard: Int?,
        firstChickenClaimant: Int?,
        baoEnabled: Bool = true
    ) -> [ChickenRecord] {
        var records: [ChickenRecord] = []
        let fanPai = chickenCard(from: flippedCard)
        let gold = isGoldChicken(flippedCard)

        for seat in listeningSeats {
            var discardedTiles = discards[safe: seat] ?? []
            if firstChickenClaimant == nil,
               firstChickenDiscarder == seat,
               let firstChickenCard,
               let index = discardedTiles.firstIndex(of: firstChickenCard) {
                discardedTiles.remove(at: index)
            }
            let tiles = (hands[safe: seat] ?? []) + discardedTiles
            let counts = HandCounts(tiles)

            add(.yao, card: yaoJi, count: counts[yaoJi], seat: seat, gold: gold, to: &records)
            add(.wuGu, card: wuGuJi, count: counts[wuGuJi], seat: seat, gold: gold, to: &records)
            if !isFixedChicken(fanPai) {
                add(.fanPai, card: fanPai, count: counts[fanPai], seat: seat, gold: gold, to: &records)
            }
            if (1...Card.count).contains(flippedCard), !isFixedChicken(flippedCard) {
                add(.benJi, card: flippedCard, count: counts[flippedCard], seat: seat, gold: gold, to: &records)
            }

            for meld in exposedMelds[safe: seat] ?? [] {
                let meldCounts = HandCounts(meld.cards)
                add(.yao, card: yaoJi, count: meldCounts[yaoJi], seat: seat,
                    gold: gold, isGang: meld.isGang, to: &records)
                add(.wuGu, card: wuGuJi, count: meldCounts[wuGuJi], seat: seat,
                    gold: gold, isGang: meld.isGang, to: &records)
                if !isFixedChicken(fanPai) {
                    add(.fanPai, card: fanPai, count: meldCounts[fanPai], seat: seat,
                        gold: gold, isGang: meld.isGang, to: &records)
                }
                if (1...Card.count).contains(flippedCard), !isFixedChicken(flippedCard) {
                    add(.benJi, card: flippedCard, count: meldCounts[flippedCard], seat: seat,
                        gold: gold, isGang: meld.isGang, to: &records)
                }
            }
        }

        // 未听牌玩家亮出的鸡，由其向每个听牌玩家包赔。
        if baoEnabled {
            let receivers = listeningSeats.sorted()
            for seat in 0..<4 where !listeningSeats.contains(seat) {
                var discardedTiles = discards[safe: seat] ?? []
                if firstChickenClaimant == nil,
                   firstChickenDiscarder == seat,
                   let firstChickenCard,
                   let index = discardedTiles.firstIndex(of: firstChickenCard) {
                    discardedTiles.remove(at: index)
                }
                let out = HandCounts(discardedTiles)
                for receiver in receivers {
                    addBao(card: yaoJi, count: out[yaoJi],
                           from: seat, to: receiver, isGold: gold, to: &records)
                    addBao(card: wuGuJi, count: out[wuGuJi],
                           from: seat, to: receiver, isGold: gold, to: &records)
                    if !isFixedChicken(fanPai) {
                        addBao(card: fanPai, count: out[fanPai],
                               from: seat, to: receiver, isGold: gold, to: &records)
                    }
                    if (1...Card.count).contains(flippedCard), !isFixedChicken(flippedCard) {
                        addBao(card: flippedCard, count: out[flippedCard],
                               from: seat, to: receiver, isGold: gold, to: &records)
                    }
                }

                for meld in exposedMelds[safe: seat] ?? [] {
                    let meldCounts = HandCounts(meld.cards)
                    for receiver in receivers {
                        addBao(card: yaoJi, count: meldCounts[yaoJi],
                               from: seat, to: receiver, isGang: meld.isGang,
                               isGold: gold, to: &records)
                        addBao(card: wuGuJi, count: meldCounts[wuGuJi],
                               from: seat, to: receiver, isGang: meld.isGang,
                               isGold: gold, to: &records)
                        if !isFixedChicken(fanPai) {
                            addBao(card: fanPai, count: meldCounts[fanPai],
                                   from: seat, to: receiver, isGang: meld.isGang,
                                   isGold: gold, to: &records)
                        }
                        if (1...Card.count).contains(flippedCard), !isFixedChicken(flippedCard) {
                            addBao(card: flippedCard, count: meldCounts[flippedCard],
                                   from: seat, to: receiver, isGang: meld.isGang,
                                   isGold: gold, to: &records)
                        }
                    }
                }
            }
        }

        if firstChickenClaimant == nil,
           let seat = firstChickenDiscarder,
           let card = firstChickenCard {
            if listeningSeats.contains(seat) {
                records.append(ChickenRecord(
                    kind: .chongFeng, ownerSeat: seat,
                    payerSeats: others(seat), card: card, isGold: gold
                ))
            } else if baoEnabled {
                for receiver in listeningSeats.sorted() {
                    records.append(ChickenRecord(
                        kind: .chongFeng, ownerSeat: receiver,
                        payerSeats: [seat], card: card, isBao: true, isGold: gold
                    ))
                }
            }
        }

        if let discarder = firstChickenDiscarder,
           let card = firstChickenCard,
           let claimant = firstChickenClaimant,
           listeningSeats.contains(discarder) || listeningSeats.contains(claimant) {
            let recipient = listeningSeats.contains(claimant) ? claimant : discarder
            let payer = recipient == claimant ? discarder : claimant
            records.append(ChickenRecord(
                kind: .responsibility, ownerSeat: recipient,
                payerSeats: [payer], card: card, isBao: !listeningSeats.contains(payer),
                isGold: gold
            ))
        }
        return records
    }

    private static func add(
        _ kind: ChickenKind, card: Int, count: Int, seat: Int, gold: Bool,
        isGang: Bool = false,
        to records: inout [ChickenRecord]
    ) {
        guard count > 0 else { return }
        let recordKind: ChickenKind = (gold && (kind == .fanPai || kind == .benJi)) ? .gold : kind
        for _ in 0..<count {
            records.append(ChickenRecord(
                kind: recordKind, ownerSeat: seat,
                payerSeats: others(seat), card: card, isGang: isGang, isGold: gold
            ))
        }
    }

    /// 包鸡记录：ownerSeat = 收钱的听牌者，payerSeats = 未听牌的打出者。
    private static func addBao(
        card: Int, count: Int,
        from payer: Int, to receiver: Int,
        isGang: Bool = false,
        isGold: Bool = false,
        to records: inout [ChickenRecord]
    ) {
        guard count > 0 else { return }
        for _ in 0..<count {
            records.append(ChickenRecord(
                kind: .bao, ownerSeat: receiver,
                payerSeats: [payer], card: card, isBao: true, isGang: isGang,
                isGold: isGold
            ))
        }
    }

    private static func others(_ seat: Int) -> [Int] {
        (0..<4).filter { $0 != seat }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
