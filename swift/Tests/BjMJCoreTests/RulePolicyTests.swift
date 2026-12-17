import XCTest
@testable import BjMJCore
@testable import BjMJGame

final class RulePolicyTests: XCTestCase {
    func testChooseDiscard() {
        let policy = RuleBasedPolicy()
        // 123万 456筒 789条 5万5万 + 2条 -> 应打出孤立牌
        let hand = [1,2,3, 10,11,12, 19,20,21, 5,5, 20]
        XCTAssertNotNil(policy.chooseDiscard(hand: hand))
    }

    func testDiscardPrefersKeepingTing() {
        let policy = RuleBasedPolicy()
        // 123万+456筒+789条+55万+68万(听7万)，若打7万则不听；打其他保留听牌
        let hand = [1,2,3, 10,11,12, 19,20,21, 5,5, 6,7,8]
        let candidates = policy.discardCandidates(hand: hand)
        XCTAssertFalse(candidates.isEmpty)
        XCTAssertNotEqual(candidates.first?.card, 7)
    }

    func testDiscardRecommendationAccountsForExposedMelds() {
        let policy = RuleBasedPolicy()
        let hand = [14, 16, 16, 17, 18, 24, 24, 24, 25, 25, 26]
        let melds = [27, 27, 27]
        var afterDiscard = hand
        guard let eightTiao = afterDiscard.firstIndex(of: 26) else {
            XCTFail("Expected 8条 in the hand")
            return
        }
        afterDiscard.remove(at: eightTiao)

        XCTAssertTrue(HuJudge.ting(afterDiscard + melds).contains(15), "Discarding 8条 should leave 6筒 as a wait")
        let candidates = policy.discardCandidates(hand: hand, melds: melds)
        XCTAssertEqual(
            candidates.first?.card,
            26,
            "The recommendation should preserve the existing 6筒 wait"
        )
        XCTAssertGreaterThan(
            candidates.first?.score ?? 0,
            candidates.first(where: { $0.card == 14 })?.score ?? .infinity
        )
    }

    func testDiscardCandidatesNeverOfferTheConfiguredGui() {
        let policy = RuleBasedPolicy()
        let hand = [1,1,2,2,3,3,10,10,11,11,19,19,20,27]

        XCTAssertTrue(policy.discardCandidates(hand: hand, guiCard: 27).allSatisfy { $0.card != 27 })
        XCTAssertNotEqual(policy.chooseDiscard(hand: hand, guiCard: 27), 27)
    }

    func testDiscardHasNoCandidateWhenEveryTileIsProtectedGui() {
        let policy = RuleBasedPolicy()

        XCTAssertTrue(policy.discardCandidates(hand: [10,10], guiCard: 10).isEmpty)
        XCTAssertNil(policy.chooseDiscard(hand: [10,10], guiCard: 10))
    }

    func testEffectiveTilesExcludeCopiesAlreadyExhaustedInTheHand() {
        let policy = RuleBasedPolicy()
        let hand = [1,1,1,1,10,11,12,19,20,21,5,5,6]

        XCTAssertFalse(policy.effectiveTiles(hand).contains(1))
    }

    func testScreenshotHandDoesNotDiscardPairForNoReason() {
        let policy = RuleBasedPolicy()
        let hand = [2,2, 12,12,16,17,18, 19,20,21,22,25,25,26]
        let candidates = policy.discardCandidates(hand: hand)
        XCTAssertFalse(candidates.isEmpty)
        XCTAssertNotEqual(candidates.first?.card, 2)
        if let pairCandidate = candidates.first(where: { $0.card == 2 }),
           let recommended = candidates.first {
            XCTAssertGreaterThan(recommended.score, pairCandidate.score)
        } else {
            XCTFail("Expected both the pair and recommended discard in candidate list")
        }
    }

    func testShouldPeng() {
        let policy = RuleBasedPolicy()
        XCTAssertFalse(policy.shouldPeng(hand: [1,2,3], pairCard: 1))
        let result = policy.shouldPeng(hand: [5,5, 1,2,3, 10,11,12, 19,20,21], pairCard: 5)
        XCTAssertFalse(result)
    }

    func testShouldGang() {
        let policy = RuleBasedPolicy()
        XCTAssertFalse(policy.shouldGang(hand: [1,2,3], gangCard: 1))
        XCTAssertTrue(policy.shouldGang(hand: [1,1,1,1,2,3], gangCard: 1))
        XCTAssertFalse(policy.shouldGang(hand: [1,1,1,2,3], gangCard: 1))
        XCTAssertTrue(policy.shouldGang(hand: [1,1,1,2,3], gangCard: 1, fromDiscard: true))
        XCTAssertFalse(policy.shouldGang(hand: [1,1,2,3], gangCard: 1, fromDiscard: true))
        XCTAssertFalse(policy.shouldGang(hand: [1,1,1], gangCard: 1, guiCard: 1, fromDiscard: true))
    }

    func testAutoPlayClaimsExposedGangFromDiscard() {
        let game = GameEngine(seed: 5)
        game.deal()
        game.setHand([5], seat: 0)
        game.setHand([5,5,5,1,2,4,7,9,10,13,15,20,23], seat: 1)
        let neutral = [1,2,4,6,8,10,12,14,16,19,21,23,25]
        game.setHand(neutral, seat: 2)
        game.setHand(neutral, seat: 3)

        XCTAssertTrue(game.discard(5))
        XCTAssertTrue(game.collectClaims().contains { $0.seat == 1 && $0.kind == .gang })
        XCTAssertEqual(game.autoPlay(maxSteps: 1), 1)
        XCTAssertEqual(game.players[1].melds.first?.kind, .mingGang)
        XCTAssertEqual(game.douRecords.first?.kind, .ming)
        XCTAssertEqual(game.douRecords.first?.fromSeat, 0)
    }

    func testShouldHuBlockedByPassWin() {
        let policy = RuleBasedPolicy()
        let hand = [1,1,2,2,3,3,10,10,11,11,19,19,20]
        XCTAssertFalse(policy.shouldHu(hand: hand, winCard: 20, kind: .discard,
                                       hasPassport: true, hasPassedThisRound: true))
    }

    func testShouldHuRecognizesRobGangAndIgnoresDiscardPassLock() {
        let policy = RuleBasedPolicy()
        let hand = [1,1,2,2,3,3,10,10,11,11,19,19,4]
        XCTAssertTrue(policy.shouldHu(hand: hand, winCard: 4, kind: .robGang,
                                      hasPassport: false, hasPassedThisRound: true))
    }

    func testAutoPlayCompletes() {
        for seed: UInt64 in [1, 42, 2024, 88888] {
            let game = GameEngine(seed: seed)
            let steps = game.autoPlay()
            XCTAssertEqual(game.phase, .gameOver, "seed \(seed)")
            XCTAssertLessThan(steps, 10000)
            XCTAssertNotNil(game.settlement)
        }
    }
}
