import Foundation
import BjMJCore

public extension GameEngine {
    /// 用规则策略推进一整局，直到 gameOver。返回推进的回合数。
    @discardableResult
    func autoPlay(maxSteps: Int = 10000) -> Int {
        if phase == .dealing { deal() }
        let policy = RuleBasedPolicy(config: config)
        var steps = 0

        while phase != .gameOver && steps < maxSteps {
            steps += 1
            switch phase {
            case .discarding:
                let seat = currentSeat
                let hand = players[seat].hand
                let gui = config.guiCard

                // 自摸判定
                if canWin(seat: seat, kind: .selfDraw) {
                    _ = selfDrawWin(seat: seat)
                    continue
                }
                // 报听
                if canDeclareBaoTing(seat: seat) {
                    _ = declareBaoTing(seat: seat)
                }
                // 暗杠和补杠
                if let gang = gangOptions(seat: seat).first,
                   gang.kind == .buGang || policy.shouldGang(hand: hand, gangCard: gang.card, guiCard: gui) {
                    if gang.kind == .buGang {
                        _ = declareBuGang(seat: seat, card: gang.card)
                    } else {
                        _ = declareGang(seat: seat, card: gang.card)
                    }
                    continue
                }
                // 出牌（报听后只能打刚摸的牌）
                let card: Int?
                if players[seat].isCalled, let drawn = lastDrawn, drawn.seat == seat {
                    card = drawn.card
                } else {
                    card = policy.chooseDiscard(
                        hand: hand, guiCard: gui, melds: policyMelds(for: seat)
                    )
                }
                if let card = card {
                    if !discard(card), !players[seat].isCalled,
                       let fallback = players[seat].hand.last {
                        _ = discard(fallback)
                    }
                } else if !players[seat].isCalled, let fallback = hand.last {
                    _ = discard(fallback)
                }

            case .claiming:
                let claims = collectClaims()
                if let hu = claims.first(where: { $0.kind == .hu }) {
                    _ = apply(claim: hu)
                } else if let gang = claims.first(where: { $0.kind == .gang }),
                          policy.shouldGang(hand: players[gang.seat].hand, gangCard: gang.card,
                                            guiCard: config.guiCard, fromDiscard: true) {
                    _ = apply(claim: gang)
                } else if let peng = claims.first(where: { $0.kind == .peng }),
                          policy.shouldPeng(
                            hand: players[peng.seat].hand, pairCard: peng.card,
                            guiCard: config.guiCard, melds: policyMelds(for: peng.seat)
                          ) {
                    _ = apply(claim: peng)
                } else {
                    _ = passNextAvailableClaim()
                }

            case .drawing:
                drawTile()

            default:
                break
            }
        }
        return steps
    }

    private func policyMelds(for seat: Int) -> [Int] {
        players[seat].melds.flatMap { Array($0.cards.prefix(3)) }
    }
}
