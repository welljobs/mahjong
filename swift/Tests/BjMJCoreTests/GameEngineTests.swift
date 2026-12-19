import XCTest
@testable import BjMJCore
@testable import BjMJGame

final class GameEngineTests: XCTestCase {
    func testDeal() {
        let game = GameEngine(seed: 42)
        game.deal()
        XCTAssertEqual(game.players.count, 4)
        XCTAssertEqual(game.players[0].hand.count, 14)
        XCTAssertEqual(game.players[1].hand.count, 13)
        XCTAssertEqual(game.phase, .discarding)
        XCTAssertFalse(game.events.isEmpty)
    }

    func testDeterministicWall() {
        let a = GameEngine(seed: 123)
        let b = GameEngine(seed: 123)
        a.deal()
        b.deal()
        XCTAssertEqual(a.players[0].hand, b.players[0].hand)
    }

    func testDealsAcrossManySeedsNeverExceedFourCopiesOfATile() {
        for seed in UInt64(0)..<32 {
            let game = GameEngine(seed: seed)
            game.deal()
            let dealt = game.players.flatMap(\.hand)
            let counts = HandCounts(dealt)

            XCTAssertEqual(dealt.count, 53, "seed \(seed)")
            XCTAssertEqual(game.wall.remaining, 55, "seed \(seed)")
            XCTAssertEqual(game.players.map(\.hand.count), [14, 13, 13, 13], "seed \(seed)")
            XCTAssertTrue((1...Card.count).allSatisfy { counts[$0] <= 4 }, "seed \(seed)")
        }
    }

    func testDiscardAdvances() {
        let game = GameEngine(seed: 7)
        game.deal()
        let card = game.players[0].hand[0]
        XCTAssertTrue(game.discard(card))
        XCTAssertEqual(game.lastDiscard?.card, card)
        XCTAssertEqual(game.phase, .claiming)
        _ = game.collectClaims()
        XCTAssertTrue(game.apply(claim: ClaimOption(seat: 1, kind: .pass, card: card), pass: true))
        XCTAssertEqual(game.currentSeat, 1)
    }

    func testEachChickenKindMarksOnlyItsOriginalDiscardAcrossTurns() {
        let chickens = [ChickenScore.yaoJi, ChickenScore.wuGuJi]
        for first in chickens {
            let other = first == ChickenScore.yaoJi ? ChickenScore.wuGuJi : ChickenScore.yaoJi
            let game = GameEngine(seed: 42)
            game.deal()
            for card in [1, 2, 3, 5, first, other, 6, 8, first, other] {
                game.setHand([card], seat: game.currentSeat)
                XCTAssertTrue(game.discard(card))
                while game.phase == .claiming {
                    guard game.passNextAvailableClaim() else { return XCTFail("Could not advance the discard") }
                }
            }
            XCTAssertEqual(game.players[0].discards, [1, first, first])
            XCTAssertEqual(game.players[1].discards, [2, other, other])
            for player in game.players {
                for index in player.discards.indices {
                    XCTAssertEqual(game.isChargingChickenDiscard(seat: player.seat, index: index),
                                   (player.seat == 0 || player.seat == 1) && index == 1)
                }
            }
            XCTAssertFalse(game.isChargingChickenDiscard(seat: -1, index: 0))
            XCTAssertFalse(game.isChargingChickenDiscard(seat: 4, index: 0))
            XCTAssertFalse(game.isChargingChickenDiscard(seat: 0, index: -1))
            XCTAssertFalse(game.isChargingChickenDiscard(seat: 0, index: 3))
            guard let drawn = game.lastDrawn else { return XCTFail("Expected the next player's draw") }
            game.setHand([1,2,3,10,11,12,19,20,21,22,23,24,drawn.card,drawn.card], seat: drawn.seat)
            XCTAssertTrue(game.selfDrawWin(seat: drawn.seat))
            let charges = game.settlement?.chickenDetails.filter { $0.kind == .chongFeng } ?? []
            XCTAssertEqual(charges.map(\.card).sorted(), chickens.sorted())
            XCTAssertTrue(charges.contains { $0.card == first && $0.payerSeats == [0] })
            XCTAssertTrue(charges.contains { $0.card == other && $0.payerSeats == [1] })
        }
    }

    func testClaimedFirstChickenDoesNotMarkLaterCopiesButAllowsTheOtherKind() throws {
        for kind in [ClaimKind.peng, .gang] {
            let game = GameEngine(seed: 1871, dealer: 2)
            game.deal()
            let chicken = ChickenScore.wuGuJi
            XCTAssertTrue(game.discard(chicken))
            XCTAssertTrue(game.isChargingChickenDiscard(seat: 2, index: 0))
            let claim = try XCTUnwrap(game.collectClaims().first { $0.seat == 0 && $0.kind == kind })
            XCTAssertTrue(game.apply(claim: claim))
            XCTAssertTrue(game.players[2].discards.isEmpty)
            XCTAssertFalse(game.isChargingChickenDiscard(seat: 2, index: 0))
            let next = kind == .peng ? chicken : ChickenScore.yaoJi
            XCTAssertTrue(game.discard(next))
            XCTAssertEqual(game.isChargingChickenDiscard(seat: 0, index: 0), next == ChickenScore.yaoJi)
        }
    }

    func testClaimingOneFirstChickenPreservesTheOtherKindsMarker() throws {
        for chicken in [ChickenScore.yaoJi, ChickenScore.wuGuJi] {
            let other = chicken == ChickenScore.yaoJi ? ChickenScore.wuGuJi : ChickenScore.yaoJi
            for kind in [ClaimKind.peng, .gang] {
                let game = GameEngine(seed: 42)
                game.deal()
                game.setHand([other], seat: 0)
                game.setHand([chicken], seat: 1)
                game.setHand([chicken, chicken, chicken], seat: 2)
                game.setHand([1], seat: 3)
                XCTAssertTrue(game.discard(other))
                XCTAssertTrue(game.passAllClaims())
                XCTAssertEqual(game.currentSeat, 1)
                XCTAssertTrue(game.discard(chicken))
                let claim = try XCTUnwrap(game.collectClaims().first { $0.seat == 2 && $0.kind == kind })
                XCTAssertTrue(game.apply(claim: claim))

                XCTAssertTrue(game.isChargingChickenDiscard(seat: 0, index: 0))
                XCTAssertTrue(game.players[1].discards.isEmpty)
                XCTAssertFalse(game.isChargingChickenDiscard(seat: 1, index: 0))
                game.setHand([chicken], seat: 2)
                XCTAssertTrue(game.discard(chicken))
                XCTAssertFalse(game.isChargingChickenDiscard(seat: 2, index: 0))
                XCTAssertTrue(game.isChargingChickenDiscard(seat: 0, index: 0))
            }
        }
    }

    func testInvalidDiscardAndDrawDoNotChangeState() {
        let game = GameEngine(seed: 8)
        game.deal()
        game.setHand([1], seat: 0)
        game.setHand([2], seat: 1)
        let handBefore = game.players[0].hand
        let wallBefore = game.wall.remaining

        XCTAssertFalse(game.discard(3))
        XCTAssertFalse(game.discard(game.players[1].hand[0]))
        game.drawTile()

        XCTAssertEqual(game.players[0].hand, handBefore)
        XCTAssertEqual(game.wall.remaining, wallBefore)
        XCTAssertEqual(game.phase, .discarding)
    }

    func testBaoTingRequiresReadyAfterDiscardAndLocksToDrawnTile() {
        let game = GameEngine(seed: 99)
        game.deal()
        let readyHand = [1,2,3, 10,11,12, 19,20,21, 5,5, 6,8]
        guard let drawn = game.lastDrawn?.card else {
            return XCTFail("Dealer's initial draw should be tracked")
        }
        game.setHand(readyHand + [drawn], seat: 0)

        XCTAssertTrue(game.canDeclareBaoTing(seat: 0))
        XCTAssertFalse(game.canDeclareBaoTing(seat: 1))
        XCTAssertTrue(game.declareBaoTing(seat: 0))
        XCTAssertTrue(game.players[0].isCalled)
        XCTAssertFalse(game.discard(readyHand[0]))
        XCTAssertTrue(game.discard(drawn))
    }

    func testListenerCanWinFromOriginalReportWithoutPassportAndGetsFiftyPoints() {
        let game = (0..<200).compactMap { seed -> GameEngine? in
            let candidate = GameEngine(seed: UInt64(seed))
            candidate.deal()
            return candidate.lastDrawn?.card == 5 ? candidate : nil
        }.first
        guard let game else {
            return XCTFail("Could not find a deterministic deal with a 5 draw")
        }

        let readyHand = [1,2,3, 10,11,12, 19,20,21, 22,23,24, 5]
        let reporter = game.dealerSeat
        let listener = (reporter + 1) % 4
        game.setHand(readyHand + [5], seat: reporter)
        game.setHand(readyHand, seat: listener)

        XCTAssertTrue(game.declareBaoTing(seat: reporter))
        XCTAssertTrue(game.discard(5))
        XCTAssertFalse(HuGate.hasPassport(game.douRecords, seat: listener))

        guard let hu = game.collectClaims().first(where: {
            $0.seat == listener && $0.kind == .hu
        }) else {
            return XCTFail("A listening player should be able to claim the reported discard")
        }
        XCTAssertTrue(game.apply(claim: hu))
        XCTAssertEqual(
            game.settlement?.winners.first(where: { $0.seat == listener })?.extras[.yuanBao],
            50
        )
    }

    func testHotCannonAllowsNoPassportPingHuAndAddsHotCannonPoints() {
        let game = GameEngine(seed: 913)
        game.deal()
        let readyHand = [1,2,3, 10,11,12, 19,20,21, 22,23,24, 5]
        let reporter = game.dealerSeat
        let listener = (reporter + 1) % 4
        let neutralHand = [1,2,3, 10,11,12, 19,20,21, 22,23,24, 7]
        game.setHand([4,4,4,4,1,2,3,7,8,9,10,11,12,5], seat: reporter)
        game.setHand(readyHand, seat: listener)
        for seat in 0..<4 where seat != reporter && seat != listener {
            game.setHand(neutralHand, seat: seat)
        }

        XCTAssertTrue(game.declareGang(seat: reporter, card: 4))
        XCTAssertTrue(game.discard(5))
        XCTAssertFalse(HuGate.hasPassport(game.douRecords, seat: listener))
        let claims = game.collectClaims()
        XCTAssertEqual(claims.map(\.seat), [listener])
        XCTAssertTrue(game.apply(claim: claims[0]))

        let winner = game.settlement?.winners.first
        XCTAssertEqual(winner?.pattern, .pingHu)
        XCTAssertEqual(winner?.extras[.hotCannon], ExtraScore.hotCannon.points)
        XCTAssertEqual(game.settlement?.revealedPlayers.map(\.seat), [0, 1, 2, 3])
        XCTAssertEqual(
            game.settlement?.revealedPlayers.first(where: { $0.seat == listener })?.hand.count,
            14
        )
        XCTAssertTrue(game.settlement?.notes.contains { $0.contains("全烧") } == true)
    }

    func testDiscardWithoutKongCannotBecomeHotCannon() {
        let game = (0..<200).compactMap { seed -> GameEngine? in
            let candidate = GameEngine(seed: UInt64(seed))
            candidate.deal()
            return candidate.lastDrawn?.card == 5 ? candidate : nil
        }.first
        guard let game else {
            return XCTFail("Could not find a deterministic deal with a 5 draw")
        }

        let readyHand = [1,2,3, 10,11,12, 19,20,21, 22,23,24, 5]
        let reporter = game.dealerSeat
        let listener = (reporter + 1) % 4
        let neutralHand = [1,2,3, 10,11,12, 19,20,21, 22,23,24, 7]
        game.setHand(readyHand + [5], seat: reporter)
        game.setHand(readyHand, seat: listener)
        for seat in 0..<4 where seat != reporter && seat != listener {
            game.setHand(neutralHand, seat: seat)
        }

        XCTAssertTrue(game.discard(5))
        XCTAssertFalse(game.canWin(seat: listener, kind: .hotCannon, winCard: 5))
        XCTAssertTrue(game.collectClaims().isEmpty)
    }

    func testBaoTingWorksWithAnExposedMeld() {
        let game = makeGameWithPengOnFour()
        let readyHand = [4,5,13,13,13,22,22,24,25,26]
        game.setHand(readyHand + [27], seat: 1)
        let nonReadyHand = [1,2,4,6,8,10,12,14,16,19,21,23,25]
        game.setHand(nonReadyHand, seat: 0)
        game.setHand(nonReadyHand, seat: 2)
        game.setHand(nonReadyHand, seat: 3)

        XCTAssertTrue(game.discard(27))
        XCTAssertTrue(game.passAllClaims())
        XCTAssertTrue(game.discard(1))
        XCTAssertTrue(game.passAllClaims())
        XCTAssertTrue(game.discard(2))
        XCTAssertTrue(game.passAllClaims())
        XCTAssertTrue(game.discard(1))
        XCTAssertTrue(game.passAllClaims())

        XCTAssertEqual(game.currentSeat, 1)
        XCTAssertEqual(game.players[1].hand.count, 11)
        XCTAssertFalse(HuJudge.ting(readyHand).isEmpty)
        XCTAssertTrue(game.canDeclareBaoTing(seat: 1))
        XCTAssertTrue(game.declareBaoTing(seat: 1))
        XCTAssertTrue(game.players[1].isCalled)
    }

    func testBaoTingWindowClosesAfterFirstDrawOpportunity() {
        let game = GameEngine(seed: 940)
        game.deal()
        let readyHand = [1,2,3,10,11,12,19,20,21,22,23,24,5]
        guard let dealerDraw = game.lastDrawn?.card else {
            return XCTFail("Dealer's initial draw should be tracked")
        }
        game.setHand(readyHand + [dealerDraw], seat: 0)
        let nonReadyHand = [1,2,4,6,8,10,12,14,16,19,21,23,25]
        game.setHand(nonReadyHand, seat: 1)
        game.setHand(nonReadyHand, seat: 2)
        game.setHand(nonReadyHand, seat: 3)

        XCTAssertTrue(game.canDeclareBaoTing(seat: 0))
        XCTAssertTrue(game.discard(dealerDraw))
        XCTAssertTrue(game.passAllClaims())
        XCTAssertTrue(game.discard(4))
        XCTAssertTrue(game.passAllClaims())
        XCTAssertTrue(game.discard(6))
        XCTAssertTrue(game.passAllClaims())
        XCTAssertTrue(game.discard(8))
        XCTAssertTrue(game.passAllClaims())

        XCTAssertEqual(game.currentSeat, 0)
        XCTAssertFalse(game.canDeclareBaoTing(seat: 0))
    }

    func testChickenEligibilityUsesNaturalTenpaiWithoutBaoTing() {
        let game = GameEngine(seed: 941)
        game.deal()
        let readyHand = [1,2,3,10,11,12,19,20,21,22,23,24,17]
        let winnerWait = [1,1,2,2,3,3,10,10,11,11,19,19,20]
        game.setHand(readyHand + [20], seat: 0)
        game.setHand(winnerWait, seat: 1)
        game.setHand([1,2,4,6,8,10,12,14,16,19,21,23,25], seat: 2)
        game.setHand([1,2,4,6,8,10,12,14,16,19,21,23,25], seat: 3)

        XCTAssertFalse(game.players[0].isCalled)
        XCTAssertFalse(HuJudge.ting(readyHand).isEmpty)
        XCTAssertTrue(game.discard(20))
        guard let hu = game.collectClaims().first(where: {
            $0.seat == 1 && $0.kind == .hu
        }) else {
            return XCTFail("Expected the waiting player to win")
        }
        XCTAssertTrue(game.apply(claim: hu))

        XCTAssertTrue(game.settlement?.chickenDetails.contains {
            $0.ownerSeat == 0 && $0.kind == .wuGu
        } == true)
        XCTAssertFalse(game.settlement?.chickenDetails.contains {
            $0.ownerSeat == 1 && $0.kind == .bao && $0.card == 17
        } == true)
    }

    func testClaimedFirstChickenChargesEightToTheDiscarderAndSixToOthers() {
        let game = GameEngine(seed: 942)
        game.deal()
        game.setHand([19], seat: 0)
        game.setHand([19, 19], seat: 1)
        game.setHand([1, 2, 4, 6, 8, 10, 12, 14, 16, 19, 21, 23, 25], seat: 3)

        XCTAssertTrue(game.discard(19))
        let peng = game.collectClaims().first { $0.seat == 1 && $0.kind == .peng }
        XCTAssertNotNil(peng)
        XCTAssertTrue(game.apply(claim: peng!))
        XCTAssertFalse(game.players[0].discards.contains(19))

        game.setHand([1, 2, 3, 10, 11, 12, 22, 23, 24, 5, 8], seat: 1)
        let winningWait = [1, 1, 2, 2, 3, 3, 10, 10, 11, 11, 19, 19, 8]
        game.setHand(winningWait, seat: 2)
        XCTAssertTrue(game.discard(8))
        let hu = game.collectClaims().first { $0.seat == 2 && $0.kind == .hu }
        XCTAssertNotNil(hu)
        XCTAssertTrue(game.apply(claim: hu!))

        let chickenDetails = game.settlement?.chickenDetails ?? []
        let responsibility = chickenDetails.first { $0.kind == .responsibility }
        XCTAssertEqual(chickenDetails.filter {
            $0.kind == .yao && $0.ownerSeat == 1 && $0.card == 19
        }.count, 3)
        XCTAssertEqual(responsibility?.ownerSeat, 1)
        XCTAssertEqual(responsibility?.payerSeats, [0])
        XCTAssertEqual(responsibility?.points, 2)
        XCTAssertFalse(chickenDetails.contains { $0.kind == .chongFeng })
        for payer in [0, 2, 3] {
            let ordinary = chickenDetails
                .filter { $0.kind == .yao && $0.ownerSeat == 1 && $0.payerSeats.contains(payer) }
                .reduce(0) { $0 + $1.points }
            let liability = payer == 0 ? responsibility?.points ?? 0 : 0
            XCTAssertEqual(ordinary + liability, payer == 0 ? 8 : 6)
        }
    }

    func testPassingHuLocksUntilNextOwnDraw() {
        let game = GameEngine(seed: 101)
        game.deal()
        let sevenPairsWait = [1,1,2,2,3,3,10,10,11,11,19,19,20]
        let pengWait = [20,20,1,2,4,10,13,16,19,22,25,3,6]
        game.setHand([20], seat: 0)
        game.setHand(sevenPairsWait, seat: 1)
        game.setHand(pengWait, seat: 2)

        XCTAssertTrue(game.discard(20))
        XCTAssertTrue(game.collectClaims().contains { $0.seat == 1 && $0.kind == .hu })
        XCTAssertFalse(game.collectClaims().contains { $0.seat == 2 && $0.kind == .peng })
        XCTAssertTrue(game.passClaim(seat: 1))
        XCTAssertTrue(game.players[1].passedWinThisRound)
        XCTAssertFalse(game.collectClaims().contains { $0.seat == 1 && $0.kind == .hu })
        XCTAssertTrue(game.collectClaims().contains { $0.seat == 2 && $0.kind == .peng })

        XCTAssertTrue(game.passClaim(seat: 2))
        XCTAssertEqual(game.currentSeat, 1)
        XCTAssertFalse(game.players[1].passedWinThisRound)
    }

    func testMultiWinSettlesEveryEligibleWinner() {
        let game = GameEngine(seed: 2025)
        game.deal()
        let sevenPairsWait = [1,1,2,2,3,3,10,10,11,11,19,19,20]
        game.setHand([20], seat: 0)
        game.setHand(sevenPairsWait, seat: 1)
        game.setHand(sevenPairsWait, seat: 2)

        XCTAssertTrue(game.discard(20))
        guard let hu = game.collectClaims().first(where: { $0.seat == 1 && $0.kind == .hu }) else {
            return XCTFail("Expected a Hu claim")
        }
        XCTAssertTrue(game.apply(claim: hu))
        XCTAssertEqual(game.phase, .claiming)
        XCTAssertNil(game.settlement)
        guard let second = game.collectClaims().first(where: { $0.seat == 2 && $0.kind == .hu }) else {
            return XCTFail("The second player must choose independently")
        }
        XCTAssertTrue(game.apply(claim: second))
        XCTAssertEqual(game.settlement?.winners.map(\.seat).sorted(), [1, 2])
        XCTAssertEqual(game.settlement?.loserSeats, [0])
    }

    func testMultiWinDisabledOffersOnlyNearestWinner() {
        var config = RuleConfig()
        config.multiWinEnabled = false
        let game = GameEngine(config: config, seed: 2026)
        game.deal()
        let sevenPairsWait = [1,1,2,2,3,3,10,10,11,11,19,19,20]
        game.setHand([20], seat: 0)
        game.setHand(sevenPairsWait, seat: 1)
        game.setHand(sevenPairsWait, seat: 2)

        XCTAssertTrue(game.discard(20))
        let claims = game.collectClaims()
        XCTAssertEqual(claims.map(\.seat), [1])
        XCTAssertTrue(game.apply(claim: claims[0]))
        XCTAssertEqual(game.settlement?.winners.map(\.seat), [1])
    }

    func testDiscardWinCannotBeClaimedAfterTheWindowHasClosed() {
        let game = GameEngine(seed: 2027)
        game.deal()
        let sevenPairsWait = [1,1,2,2,3,3,10,10,11,11,19,19,20]
        game.setHand([20], seat: 0)
        game.setHand(sevenPairsWait, seat: 1)
        game.setHand(sevenPairsWait, seat: 2)

        XCTAssertTrue(game.discard(20))
        XCTAssertTrue(game.passClaim(seat: 1))
        XCTAssertTrue(game.passClaim(seat: 2))
        XCTAssertEqual(game.phase, .discarding)
        XCTAssertFalse(game.canWin(seat: 2, kind: .hotCannon, winCard: 20))
    }

    func testSelfDrawRequiresLegalWinningHand() {
        let game = GameEngine(seed: 77)
        game.deal()
        game.setHand([1,2,3, 10,11,12, 19,20,21, 22,23,24, 5,5], seat: 0)
        XCTAssertTrue(game.canWin(seat: 0, kind: .selfDraw))
        XCTAssertTrue(game.selfDrawWin(seat: 0))

        let invalid = GameEngine(seed: 78)
        invalid.deal()
        invalid.setHand([1,2,3, 10,11,12, 19,20,21, 22,23,24, 5,6], seat: 0)
        XCTAssertFalse(invalid.canWin(seat: 0, kind: .selfDraw))
        XCTAssertFalse(invalid.selfDrawWin(seat: 0))
        XCTAssertEqual(invalid.phase, .discarding)
    }

    func testChickenScoringCanBeDisabledByRuleConfig() {
        var config = RuleConfig()
        config.chickenEnabled = false
        let game = GameEngine(config: config, seed: 91)
        game.deal()
        game.setHand([1,2,3, 10,11,12, 19,20,21, 22,23,24, 5,5], seat: 0)

        XCTAssertTrue(game.selfDrawWin(seat: 0))
        XCTAssertTrue(game.settlement?.chickenDetails.isEmpty == true)
        XCTAssertEqual(game.settlement?.winners.first?.chickenScore, 0)
    }

    func testGuizhouRulesNeverOfferChi() {
        let game = GameEngine(seed: 913)
        game.deal()
        game.setHand([5], seat: 0)
        game.setHand([3,4,6,7,1,2,8,9,10,11,12,19,20], seat: 1)
        game.setHand([3,4,1,2,6,10,11,12,19,20,21,22,23], seat: 2)
        game.setHand([1,2,4,6,8,10,12,14,16,19,21,23,25], seat: 3)

        XCTAssertTrue(game.discard(5))
        XCTAssertTrue(game.collectClaims().isEmpty)
    }

    func testGangPrioritySelectsTheSeatButLetsThatSeatPeng() {
        let game = GameEngine(seed: 914)
        game.deal()
        // Synthetic cross-seat conflict to exercise arbitration between meld claimants.
        let neutralHand = [1,2,3,10,11,12,19,20,21,22,23,24,5]
        game.setHand([4], seat: 0)
        game.setHand([4,4,3,5,1,2,6,7,8,9,10,11,12], seat: 1)
        game.setHand([4,4,4,1,2,3,10,11,12,19,20,21,22], seat: 2)
        game.setHand(neutralHand, seat: 3)

        XCTAssertTrue(game.discard(4))
        let claims = game.collectClaims()
        XCTAssertEqual(Set(claims.map(\.kind)), [.gang, .peng])
        XCTAssertEqual(Set(claims.map(\.seat)), [2])
        let otherPeng = ClaimOption(seat: 1, kind: .peng, card: 4)
        XCTAssertFalse(game.apply(claim: otherPeng))
        XCTAssertTrue(game.passClaim(seat: 2))
        XCTAssertTrue(game.apply(claim: otherPeng))
    }

    func testCannotSkipAnotherPlayersClaimByPassingAll() {
        let game = GameEngine(seed: 915)
        game.deal()
        game.setHand([4], seat: 0)
        game.setHand([4,4,1,2,3,10,11,12,19,20,21,22,23], seat: 1)
        let neutralHand = [1,2,3,10,11,12,19,20,21,22,23,24,5]
        game.setHand(neutralHand, seat: 2)
        game.setHand(neutralHand, seat: 3)
        XCTAssertTrue(game.discard(4))
        XCTAssertEqual(game.collectClaims().map(\.kind), [.peng])
        XCTAssertFalse(game.apply(claim: ClaimOption(seat: 1, kind: .gang, card: 4)))
        XCTAssertFalse(game.passClaim(seat: 3))
        XCTAssertFalse(game.apply(
            claim: ClaimOption(seat: 3, kind: .pass, card: 4), pass: true
        ))
        XCTAssertFalse(game.passAllClaims())
        XCTAssertEqual(game.phase, .claiming)
        XCTAssertTrue(game.collectClaims().contains { $0.seat == 1 && $0.kind == .peng })
    }

    func testPassNextAvailableClaimPassesTheClaimingSeatAndAdvances() {
        let game = GameEngine(seed: 810)
        game.deal()
        game.setHand([20], seat: 0)
        game.setHand([20,20,1,2,4,10,13,16,19,22,25,3,6], seat: 1)
        let neutralHand = [1,2,3,5,6,7,10,11,12,14,15,16,25]
        game.setHand(neutralHand, seat: 2)
        game.setHand(neutralHand, seat: 3)

        XCTAssertTrue(game.discard(20))
        XCTAssertEqual(game.collectClaims().first?.seat, 1)
        XCTAssertTrue(game.passNextAvailableClaim())
        XCTAssertEqual(game.currentSeat, 1)
        XCTAssertEqual(game.phase, .discarding)
    }

    func testConcealedKongDrawsReplacementTileAndRecordsMenDou() {
        let game = GameEngine(seed: 915)
        game.deal()
        let wallBefore = game.wall.remaining
        var expectedWall = game.wall
        let expectedReplacement = expectedWall.drawFromTail()
        game.setHand([1,1,1,1,2,3,4,5,6,7,8,9,10,11], seat: 0)

        XCTAssertTrue(game.declareGang(seat: 0, card: 1))
        XCTAssertEqual(game.phase, .discarding)
        XCTAssertEqual(game.players[0].melds.last?.kind, .anGang)
        XCTAssertEqual(game.players[0].melds.last?.cards, [1,1,1,1])
        XCTAssertEqual(game.players[0].hand.count, 11)
        XCTAssertEqual(game.wall.remaining, wallBefore - 1)
        XCTAssertEqual(game.lastDrawn?.card, expectedReplacement)
        XCTAssertEqual(game.events.last?.text, "杠后补牌")
        XCTAssertTrue(game.douRecords.contains { $0.kind == .men && $0.seat == 0 })
    }

    private let eightDots = Card.index(suit: .tong, rank: 8)

    private func gameAfterDealerDiscardsFourthEightDots() -> GameEngine {
        // This deal puts all four eight dots in the dealer's and seat two's hands.
        let game = GameEngine(seed: 754)
        game.deal()
        XCTAssertEqual(game.players.map { HandCounts($0.hand)[eightDots] }, [1, 0, 3, 0])
        XCTAssertTrue(game.discard(eightDots))
        let claims = game.collectClaims()
        XCTAssertEqual(Set(claims.map(\.kind)), [.peng, .gang])
        XCTAssertEqual(claims.count, 2)
        XCTAssertTrue(claims.allSatisfy { $0.seat == 2 && $0.card == eightDots })
        return game
    }

    func testChoosingPengKeepsOneEightDotsWithoutDrawingOrRecordingDou() {
        let game = gameAfterDealerDiscardsFourthEightDots()
        let remaining = game.wall.remaining
        XCTAssertTrue(game.apply(claim: ClaimOption(seat: 2, kind: .peng, card: eightDots)))
        XCTAssertEqual(game.phase, .discarding)
        XCTAssertEqual(game.currentSeat, 2)
        XCTAssertEqual(game.players[2].melds.map(\.kind), [.peng])
        XCTAssertEqual(game.players[2].melds.first?.cards, Array(repeating: eightDots, count: 3))
        XCTAssertEqual(game.players[2].melds.first?.fromSeat, 0)
        XCTAssertEqual(HandCounts(game.players[2].hand)[eightDots], 1)
        XCTAssertTrue(game.players[0].discards.isEmpty)
        XCTAssertNil(game.lastDrawn)
        XCTAssertEqual(game.wall.remaining, remaining)
        XCTAssertTrue(game.douRecords.isEmpty)
        XCTAssertFalse(game.apply(claim: ClaimOption(seat: 2, kind: .gang, card: eightDots)))
    }

    func testChoosingGangOnEightDotsDrawsFromWallTailAndChargesDiscarderOneMingDou() {
        let game = gameAfterDealerDiscardsFourthEightDots()
        var expectedWall = game.wall
        let expectedReplacement = expectedWall.drawFromTail()
        XCTAssertTrue(game.apply(claim: ClaimOption(seat: 2, kind: .gang, card: eightDots)))
        XCTAssertEqual(game.phase, .discarding)
        XCTAssertEqual(game.currentSeat, 2)
        XCTAssertEqual(game.players[2].melds.map(\.kind), [.mingGang])
        XCTAssertEqual(game.players[2].melds.first?.cards, Array(repeating: eightDots, count: 4))
        XCTAssertEqual(game.players[2].melds.first?.fromSeat, 0)
        XCTAssertEqual(HandCounts(game.players[2].hand)[eightDots], 0)
        XCTAssertTrue(game.players[0].discards.isEmpty)
        XCTAssertEqual(game.lastDrawn?.seat, 2)
        XCTAssertEqual(game.lastDrawn?.card, expectedReplacement)
        XCTAssertEqual(game.wall.remaining, expectedWall.remaining)
        XCTAssertEqual(game.events.last?.text, "杠后补牌")
        XCTAssertEqual(game.douRecords.map(\.kind), [.ming])
        XCTAssertEqual(game.douRecords.first?.seat, 2)
        XCTAssertEqual(game.douRecords.first?.card, eightDots)
        XCTAssertEqual(game.douRecords.first?.payerSeats, [0])
    }

    func testPassingBothEightDotsClaimsOnceAdvancesToNextSeat() {
        let game = gameAfterDealerDiscardsFourthEightDots()
        let originalHand = game.players[2].hand
        var expectedWall = game.wall
        let expectedDraw = expectedWall.draw()
        XCTAssertTrue(game.passClaim(seat: 2))
        XCTAssertEqual(game.phase, .discarding)
        XCTAssertEqual(game.currentSeat, 1)
        XCTAssertEqual(game.players[2].hand, originalHand)
        XCTAssertTrue(game.players[2].melds.isEmpty)
        XCTAssertEqual(game.players[0].discards, [eightDots])
        XCTAssertTrue(game.douRecords.isEmpty)
        XCTAssertEqual(game.wall.remaining, expectedWall.remaining)
        XCTAssertEqual(game.lastDrawn?.seat, 1)
        XCTAssertEqual(game.lastDrawn?.card, expectedDraw)
    }

    func testGuiTileCannotBeConcealedKong() {
        var config = RuleConfig()
        config.guiCard = 10
        let game = GameEngine(config: config, seed: 916)
        game.deal()
        game.setHand([10,10,10,10,1,2,3,4,5,6,7,8,9,11], seat: 0)

        XCTAssertFalse(game.gangOptions(seat: 0).contains {
            $0.card == 10 && $0.kind == .anGang
        })
        XCTAssertFalse(game.declareGang(seat: 0, card: 10))
    }

    func testBaoTingRejectsAHandThatIsNotReady() {
        let game = GameEngine(seed: 917)
        game.deal()
        let unready = [1,2,3,10,11,12,19,20,21,4,6,8,15]
        XCTAssertTrue(HuJudge.ting(unready).isEmpty)
        guard let drawn = game.lastDrawn?.card else {
            return XCTFail("Dealer's initial draw should be tracked")
        }
        game.setHand(unready + [drawn], seat: 0)

        XCTAssertFalse(game.canDeclareBaoTing(seat: 0))
        XCTAssertFalse(game.canDeclareBaoTing(seat: 1))
    }

    func testOpenMeldWinUsesExposedTilesForPatternRecognition() {
        let game = makeGameWithPengOnFour(seed: seedForFourthDraw(16))
        advanceToNextDrawForSeatOne(game)
        let winningHand = [10,10,10,12,12,12,14,14,14,16,16]
        game.setHand(winningHand, seat: 1)

        XCTAssertTrue(game.canWin(seat: 1, kind: .selfDraw))
        XCTAssertTrue(game.selfDrawWin(seat: 1))
        XCTAssertEqual(game.settlement?.winners.first?.pattern, .daDuiZi)
    }

    func testDiLongWaitAndWinWithFivePairsAndAnExposedPung() {
        let game = makeGameWithPengOnFour(seed: seedForFourthDraw(4))
        advanceToNextDrawForSeatOne(game)
        let fivePairs = [1,1,6,6,15,15,16,16,20,20]
        game.setHand(fivePairs + [4], seat: 1)

        XCTAssertEqual(game.waitingTiles(for: fivePairs, seat: 1), [4])
        XCTAssertTrue(game.canWin(seat: 1, kind: .selfDraw))
        XCTAssertTrue(game.selfDrawWin(seat: 1))
        XCTAssertEqual(game.settlement?.winners.first?.pattern, .diLong)
    }

    func testDrawFromExhaustedWallSettlesAsDrawCheck() {
        let game = GameEngine(seed: 918)
        game.deal()
        let noPairHand = [1,2,4,6,8,10,12,14,16,19,21,23,25]
        for seat in 0..<4 {
            game.setHand(noPairHand, seat: seat)
        }

        var steps = 0
        while game.phase != .gameOver && steps < 200 {
            steps += 1
            switch game.phase {
            case .discarding:
                guard let card = game.players[game.currentSeat].hand.last else {
                    return XCTFail("Current player should have a tile to discard")
                }
                XCTAssertTrue(game.discard(card))
            case .claiming:
                let claimSeats = Set(game.collectClaims().map(\.seat)).sorted()
                if claimSeats.isEmpty {
                    XCTAssertTrue(game.passAllClaims())
                } else {
                    for seat in claimSeats where game.phase == .claiming {
                        XCTAssertTrue(game.passClaim(seat: seat))
                    }
                }
            case .drawing:
                game.drawTile()
            default:
                XCTFail("Unexpected phase \(game.phase)")
                return
            }
        }

        XCTAssertEqual(game.phase, .gameOver)
        XCTAssertNotNil(game.settlement)
        XCTAssertEqual(game.settlement?.revealedPlayers.map(\.seat), [0, 1, 2, 3])
        XCTAssertTrue(game.settlement?.revealedPlayers.allSatisfy {
            !$0.hand.isEmpty
        } == true)
        XCTAssertTrue(game.events.contains { $0.kind == .drawGame })
    }

    func testBuGangCompletesAfterRobWindowAndDrawsReplacement() {
        let game = makeGameWithPengOnFour()
        game.setHand([1,1,2,2,3,3,10,10,11,11,19,19,4], seat: 2)
        var expectedWall = game.wall
        let expectedReplacement = expectedWall.drawFromTail()

        XCTAssertTrue(game.gangOptions(seat: 1).contains {
            $0.card == 4 && $0.kind == .buGang
        })
        XCTAssertTrue(game.declareBuGang(seat: 1, card: 4))
        let robGangClaim = game.collectClaims().first {
            $0.seat == 2 && $0.kind == .hu && $0.card == 4
        }
        XCTAssertNotNil(robGangClaim)
        XCTAssertTrue(game.passClaim(seat: 2))

        XCTAssertEqual(game.phase, .discarding)
        XCTAssertEqual(game.currentSeat, 1)
        XCTAssertEqual(game.players[1].melds.first?.kind, .buGang)
        XCTAssertEqual(game.players[1].melds.first?.cards, [4, 4, 4, 4])
        XCTAssertTrue(game.douRecords.contains { $0.kind == .zhuanWan && $0.seat == 1 })
        XCTAssertEqual(game.lastDrawn?.seat, 1)
        XCTAssertEqual(game.lastDrawn?.card, expectedReplacement)
        XCTAssertEqual(game.events.last?.text, "杠后补牌")
    }

    func testRobGangWinsAndDoesNotCompleteOrScoreBuGang() {
        let game = makeGameWithPengOnFour()
        game.setHand([1,1,2,2,3,3,10,10,11,11,19,19,4], seat: 2)

        XCTAssertTrue(game.declareBuGang(seat: 1, card: 4))
        guard let claim = game.collectClaims().first(where: {
            $0.seat == 2 && $0.kind == .hu && $0.card == 4
        }) else {
            return XCTFail("Expected a rob-gang Hu claim")
        }
        XCTAssertTrue(game.apply(claim: claim))

        XCTAssertEqual(game.phase, .gameOver)
        XCTAssertEqual(game.settlement?.winners.map(\.seat), [2])
        XCTAssertEqual(game.settlement?.loserSeats, [1])
        XCTAssertEqual(game.settlement?.winners.first?.extras[.robGang], 25)
        XCTAssertEqual(game.players[1].melds.first?.kind, .peng)
        XCTAssertFalse(game.douRecords.contains { $0.kind == .zhuanWan && $0.seat == 1 })
    }

    func testFullGameReachesTerminal() {
        let game = GameEngine(seed: 2024)
        game.deal()
        var turns = 0
        while game.phase != .gameOver && turns < 5000 {
            turns += 1
            switch game.phase {
            case .discarding:
                let seat = game.currentSeat
                if game.selfDrawWin(seat: seat) { continue }
                guard let card = game.players[seat].hand.last else { break }
                _ = game.discard(card)
            case .claiming:
                let claims = game.collectClaims()
                if let hu = claims.first(where: { $0.kind == .hu }) {
                    _ = game.apply(claim: hu)
                } else {
                    _ = game.apply(claim: ClaimOption(seat: 0, kind: .pass, card: 0), pass: true)
                }
            default:
                break
            }
        }
        XCTAssertEqual(game.phase, .gameOver)
        XCTAssertNotNil(game.settlement)
    }

    func testSevenPairsOnlyWaitIsAvailableToEngine() {
        let game = GameEngine(seed: 8)
        game.deal()
        let hand = [1,1,4,4,7,7,10,10,13,13,16,16,27]
        XCTAssertTrue(game.waitingTiles(for: hand, seat: 0).contains(27))
    }

    func testPassingHuUnblocksBothPengAndGangOnSameDiscard() {
        var config = RuleConfig()
        config.pingHuNeedsSelfDraw = false
        let game = GameEngine(config: config, seed: 8)
        game.deal()
        game.setHand([eightDots], seat: 0)
        game.setHand([17,17,17,15,16,1,2,3,19,20,21,5,5], seat: 1)
        game.setHand([1], seat: 2)
        game.setHand([2], seat: 3)
        XCTAssertTrue(game.discard(eightDots))
        XCTAssertEqual(game.collectClaims().map(\.kind), [.hu])
        XCTAssertFalse(game.apply(claim: ClaimOption(seat: 1, kind: .peng, card: eightDots)))
        XCTAssertTrue(game.passClaim(seat: 1))
        XCTAssertTrue(game.players[1].passedWinThisRound)
        XCTAssertEqual(Set(game.collectClaims().map(\.kind)), [.peng, .gang])
        guard let peng = game.collectClaims().first(where: { $0.seat == 1 && $0.kind == .peng }) else {
            return XCTFail("Passing Hu must leave Peng available")
        }
        XCTAssertTrue(game.apply(claim: peng))
        XCTAssertEqual(game.players[1].melds.first?.kind, .peng)
    }

    func testMultiWinLetsSecondPlayerPass() {
        let game = GameEngine(seed: 2025)
        game.deal()
        let wait = [1,1,2,2,3,3,10,10,11,11,19,19,20]
        game.setHand([20], seat: 0)
        game.setHand(wait, seat: 1)
        game.setHand(wait, seat: 2)
        game.setHand([1], seat: 3)
        XCTAssertTrue(game.discard(20))
        guard let hu = game.collectClaims().first(where: { $0.seat == 1 }) else {
            return XCTFail("Expected Hu")
        }
        XCTAssertTrue(game.apply(claim: hu))
        XCTAssertTrue(game.passClaim(seat: 2))
        XCTAssertEqual(game.settlement?.winners.map(\.seat), [1])
    }

    func testHeavenWinUsesActualWinningTileWithoutDuplicatingIt() {
        let game = GameEngine(seed: 77)
        game.deal()
        let drawn = game.lastDrawn!.card
        // Any tile can complete its own pair after four fixed sequences.
        let hand = [1,2,3,10,11,12,19,20,21,22,23,24,drawn,drawn]
        game.setHand(hand, seat: 0)
        XCTAssertTrue(game.selfDrawWin(seat: 0))
        XCTAssertEqual(game.settlement?.winners.first?.extras[.tianHu], 50)
        XCTAssertEqual(game.settlement?.revealedPlayers.first?.hand.count, 14)
        XCTAssertEqual(game.events.last(where: { $0.kind == .hu })?.card, drawn)
    }

    func testKongReplacementWinGetsGangKai() {
        let game = (0..<500).lazy.compactMap { seed -> GameEngine? in
            let candidate = GameEngine(seed: UInt64(seed))
            candidate.deal()
            var wall = candidate.wall
            return wall.drawFromTail() == 5 ? candidate : nil
        }.first!
        game.setHand([4,4,4,4,1,2,3,10,11,12,19,20,21,5], seat: 0)
        XCTAssertTrue(game.declareGang(seat: 0, card: 4))
        XCTAssertEqual(game.lastDrawn?.card, 5)
        XCTAssertTrue(game.selfDrawWin(seat: 0))
        XCTAssertEqual(game.settlement?.winners.first?.extras[.gangKai], 25)
        XCTAssertEqual(game.settlement?.revealedPlayers.first?.hand.count, 11)
    }

    func testOnlyTheFirstChickenDiscardCanBecomeResponsibilityChicken() {
        let game = GameEngine(seed: 13)
        game.deal()
        game.setHand([19,19], seat: 0)
        game.setHand([1], seat: 1)
        game.setHand([2], seat: 2)
        game.setHand([3], seat: 3)
        XCTAssertTrue(game.discard(19))
        XCTAssertTrue(game.passAllClaims())
        // Complete the other three turns, without giving anyone a first-chicken claim.
        for (seat, card) in [(1,2), (2,3), (3,4)] {
            XCTAssertEqual(game.currentSeat, seat)
            game.setHand([card], seat: seat)
            XCTAssertTrue(game.discard(card))
            XCTAssertTrue(game.passAllClaims())
        }
        game.setHand([19,19], seat: 1)
        game.setHand([1], seat: 2)
        game.setHand([2], seat: 3)
        XCTAssertTrue(game.discard(19))
        guard let peng = game.collectClaims().first(where: { $0.seat == 1 && $0.kind == .peng }) else {
            return XCTFail("Expected the later chicken to be claimed")
        }
        XCTAssertTrue(game.apply(claim: peng))
        game.setHand([20], seat: 1)
        game.setHand([1,1,2,2,3,3,10,10,11,11,19,19,20], seat: 2)
        game.setHand([1], seat: 0)
        game.setHand([2], seat: 3)
        XCTAssertTrue(game.discard(20))
        guard let hu = game.collectClaims().first(where: { $0.seat == 2 && $0.kind == .hu }) else {
            return XCTFail("Expected a seven-pairs win")
        }
        XCTAssertTrue(game.apply(claim: hu))
        XCTAssertTrue(game.settlement?.chickenDetails.contains { $0.kind == .chongFeng } == true)
        XCTAssertFalse(game.settlement?.chickenDetails.contains { $0.kind == .responsibility } == true)
    }

    func testDrawCheckScoresCompletedSevenPairsInsteadOfThirteenTileHand() {
        let game = GameEngine(seed: 40)
        game.deal()
        for seat in 0..<4 { game.setHand([1], seat: seat) }
        while game.wall.remaining > 0 {
            XCTAssertEqual(game.phase, .discarding)
            game.setHand([2], seat: game.currentSeat)
            XCTAssertTrue(game.discard(2))
            XCTAssertTrue(game.passAllClaims())
        }
        let discarder = game.currentSeat
        let listener = (discarder + 1) % 4
        game.setHand([26], seat: discarder)
        game.setHand([1,1,4,4,7,7,10,10,13,13,16,16,27], seat: listener)
        for seat in 0..<4 where seat != discarder && seat != listener {
            game.setHand([3], seat: seat)
        }
        XCTAssertTrue(game.discard(26))
        XCTAssertTrue(game.passAllClaims())
        XCTAssertEqual(game.phase, .gameOver)
        XCTAssertEqual(game.settlement?.winners.map(\.seat), [listener])
        XCTAssertEqual(game.settlement?.winners.first?.pattern, .xiaoQiDui)
        XCTAssertEqual(game.settlement?.scoreChanges[listener], 75)
    }

    // The wall flips 3万, making 4万 the chicken. Seat 1 has a pung of 4万 and
    // draws its fourth copy. Seats 2 and 3 wait on 4万 with 5-6 and 3-5.
    private func tableWithSharedChickenWait(chickenEnabled: Bool = true) -> GameEngine {
        var config = RuleConfig()
        config.chickenEnabled = chickenEnabled
        config.pingHuNeedsSelfDraw = false
        let game = GameEngine(config: config, seed: 37160)
        game.deal()
        let hands = [
            [3,4,10,10,11,15,16,17,17,18,18,19,22,23],
            [1,4,4,8,9,12,12,12,21,22,23,27,27],
            [5,6,11,11,11,14,14,20,21,22,24,25,26],
            [2,2,2,3,5,7,7,7,15,15,20,21,22]
        ]
        XCTAssertEqual(hands.joined().sorted(), game.players.flatMap(\.hand).sorted())
        for (seat, hand) in hands.enumerated() { game.setHand(hand, seat: seat) }
        XCTAssertTrue(game.discard(4))
        XCTAssertTrue(game.passClaim(seat: 2))
        XCTAssertTrue(game.passClaim(seat: 3))
        XCTAssertTrue(game.apply(claim: ClaimOption(seat: 1, kind: .peng, card: 4)))
        for card in [1, 24, 16, 8] {
            XCTAssertTrue(game.discard(card))
            XCTAssertTrue(game.passAllClaims())
        }
        XCTAssertEqual(game.lastDrawn?.seat, 1)
        XCTAssertEqual(game.lastDrawn?.card, 4)
        XCTAssertEqual(game.wall.peekFirstUnwound(), 3)
        return game
    }

    func testRobbedChickenPaysEachWinnerWhoAccepts() throws {
        for seatTwoWins in [true, false] {
            let game = tableWithSharedChickenWait()
            XCTAssertTrue(game.declareBuGang(seat: 1, card: 4))
            XCTAssertTrue(game.apply(claim: ClaimOption(seat: 3, kind: .hu, card: 4)))
            XCTAssertEqual(game.phase, .claiming)
            if seatTwoWins {
                XCTAssertTrue(game.apply(claim: ClaimOption(seat: 2, kind: .hu, card: 4)))
            } else {
                XCTAssertTrue(game.passClaim(seat: 2))
            }
            let result = try XCTUnwrap(game.settlement)
            let winners = seatTwoWins ? [2, 3] : [3]
            XCTAssertEqual(result.winners.map(\.seat).sorted(), winners)
            XCTAssertEqual(result.loserSeats, [1])
            XCTAssertTrue(result.douDetails.isEmpty)
            let chickens = result.chickenDetails.filter { $0.card == 4 }
            XCTAssertEqual(chickens.map(\.ownerSeat).sorted(), [1, 1, 1] + winners)
            for chicken in chickens {
                XCTAssertEqual(chicken.kind, .fanPai)
                XCTAssertEqual(chicken.points, 2)
                XCTAssertEqual(chicken.payerSeats.sorted(), (0..<4).filter { $0 != chicken.ownerSeat })
            }
            // Seat 1 keeps its three chickens. Seat 3 also holds the flipped 3万.
            let net = seatTwoWins ? [-12, -48, 26, 34] : [-10, -16, -10, 36]
            XCTAssertEqual(game.players.map(\.score), net)
        }
    }

    func testDiscardedFourthChickenRemainsWithDiscarderWhenTwoPlayersWin() throws {
        let game = tableWithSharedChickenWait()
        XCTAssertTrue(game.discard(4))
        for seat in [2, 3] {
            XCTAssertTrue(game.apply(claim: ClaimOption(seat: seat, kind: .hu, card: 4)))
        }
        let result = try XCTUnwrap(game.settlement)
        XCTAssertEqual(result.chickenDetails.filter { $0.card == 4 }.map(\.ownerSeat), [1, 1, 1, 1])
        XCTAssertEqual(game.players.map(\.score), [-10, 12, -5, 3])
    }

    func testDisablingChickenLeavesBothRobGangWinsPayable() throws {
        let game = tableWithSharedChickenWait(chickenEnabled: false)
        XCTAssertTrue(game.declareBuGang(seat: 1, card: 4))
        for seat in [2, 3] {
            XCTAssertTrue(game.apply(claim: ClaimOption(seat: seat, kind: .hu, card: 4)))
        }
        let result = try XCTUnwrap(game.settlement)
        XCTAssertTrue(result.chickenDetails.isEmpty)
        XCTAssertTrue(result.douDetails.isEmpty)
        XCTAssertEqual(game.players.map(\.score), [0, -60, 30, 30])
    }

    func testPungDoesNotAllowSelfDrawBeforeNextDraw() {
        let game = makeGameWithPengOnFour()
        game.setHand([10,10,10,12,12,12,14,14,14,16,16], seat: 1)
        XCTAssertNil(game.lastDrawn)
        XCTAssertFalse(game.canWin(seat: 1, kind: .selfDraw))
        XCTAssertFalse(game.selfDrawWin(seat: 1))
    }

    func testReportingBeforeHeavenWinPreservesHeavenBonus() {
        let game = (0..<500).lazy.compactMap { seed -> GameEngine? in
            let candidate = GameEngine(seed: UInt64(seed))
            candidate.deal()
            return candidate.lastDrawn?.card == 5 ? candidate : nil
        }.first!
        game.setHand([1,2,3,10,11,12,19,20,21,22,23,24,5,5], seat: 0)
        XCTAssertTrue(game.declareBaoTing(seat: 0))
        XCTAssertTrue(game.selfDrawWin(seat: 0))
        XCTAssertEqual(game.settlement?.winners.first?.extras[.tianHu], 50)
    }

    private func seedForFourthDraw(_ card: Int) -> UInt64 {
        for seed in UInt64(0)..<1000 {
            let candidate = GameEngine(seed: seed)
            candidate.deal()
            var wall = candidate.wall
            _ = wall.draw()
            _ = wall.draw()
            _ = wall.draw()
            if wall.draw() == card { return seed }
        }
        XCTFail("Could not find a seed for the requested draw")
        return 0
    }

    private func advanceToNextDrawForSeatOne(_ game: GameEngine) {
        game.setHand([27], seat: 1)
        for seat in [0, 2, 3] { game.setHand([1], seat: seat) }
        XCTAssertTrue(game.discard(27))
        XCTAssertTrue(game.passAllClaims())
        for seat in [2, 3, 0] {
            XCTAssertEqual(game.currentSeat, seat)
            game.setHand([2], seat: seat)
            XCTAssertTrue(game.discard(2))
            XCTAssertTrue(game.passAllClaims())
        }
        XCTAssertEqual(game.currentSeat, 1)
        XCTAssertEqual(game.lastDrawn?.seat, 1)
    }

    private func makeGameWithPengOnFour(seed: UInt64 = 314) -> GameEngine {
        let game = GameEngine(seed: seed)
        game.deal()
        let neutralHand = [1,2,3,10,11,12,19,20,21,22,23,24,5]
        game.setHand([4], seat: 0)
        game.setHand([4,4,1,2,3,10,11,12,19,20,21,22,23], seat: 1)
        game.setHand(neutralHand, seat: 2)
        game.setHand(neutralHand, seat: 3)
        XCTAssertTrue(game.discard(4))
        guard let peng = game.collectClaims().first(where: {
            $0.seat == 1 && $0.kind == .peng
        }) else {
            XCTFail("Expected a Peng claim")
            return game
        }
        XCTAssertTrue(game.apply(claim: peng))
        game.setHand([4,1,2,3,10,11,12,19,20,21,22,23], seat: 1)
        return game
    }

}
