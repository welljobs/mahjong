import XCTest
@testable import BjMJCore

final class RuleTests: XCTestCase {
    func testPatternPointsMatchScreenshot() {
        XCTAssertEqual(BjPattern.pingHu.points, 5)
        XCTAssertEqual(BjPattern.daDuiZi.points, 15)
        XCTAssertEqual(BjPattern.xiaoQiDui.points, 25)
        XCTAssertEqual(BjPattern.qingYiSe.points, 25)
        XCTAssertEqual(BjPattern.qingDaDui.points, 40)
        XCTAssertEqual(BjPattern.diLong.points, 50)
        XCTAssertEqual(BjPattern.longQiDui.points, 50)
        XCTAssertEqual(BjPattern.qingQiDui.points, 50)
        XCTAssertEqual(BjPattern.danDiao.rawValue, "清单吊")
        XCTAssertEqual(BjPattern.danDiao.points, 50)
        XCTAssertEqual(BjPattern.qingLongQi.points, 75)
        XCTAssertEqual(BjPattern.qingDiLong.points, 75)
    }

    func testExtraPointsMatchScreenshot() {
        XCTAssertEqual(ExtraScore.tianHu.points, 50)
        XCTAssertEqual(ExtraScore.baoTing.points, 25)
        XCTAssertEqual(ExtraScore.hotCannon.points, 25)
        XCTAssertEqual(ExtraScore.gangKai.points, 25)
        XCTAssertEqual(ExtraScore.robGang.points, 25)
        XCTAssertEqual(ExtraScore.suGuaDou.points, BjPattern.qingYiSe.points)
        XCTAssertEqual(RuleConfig().suGuaDouBonus, BjPattern.qingYiSe.points)
    }

    func testHuGatePassport() {
        XCTAssertFalse(HuGate.canWin(pattern: .pingHu, kind: .discard, hasPassport: false))
        XCTAssertTrue(HuGate.canWin(pattern: .pingHu, kind: .discard, hasPassport: true))
        XCTAssertTrue(HuGate.canWin(
            pattern: .pingHu, kind: .discard,
            hasPassport: false, isYuanBaoDiscard: true
        ))
        XCTAssertTrue(HuGate.canWin(pattern: .pingHu, kind: .selfDraw, hasPassport: false))
        XCTAssertTrue(HuGate.canWin(pattern: .xiaoQiDui, kind: .discard, hasPassport: false))
    }

    func testDiLongWaitsOnTheFourthTileOfAnExposedPung() {
        let pairs = [1,1,6,6,15,15,16,16,20,20]
        let exposedPung = [13,13,13]

        XCTAssertEqual(
            SpecialHands.diLongWaits(hand: pairs, melds: exposedPung),
            [13]
        )
        XCTAssertTrue(SpecialHands.isDiLong(
            hand: pairs + [13], melds: exposedPung, winCard: 13
        ))
        XCTAssertEqual(
            FanCalculator.recognize(
                hand: pairs + [13], melds: exposedPung, winCard: 13
            ),
            .diLong
        )
    }

    func testHuGateCoversEveryWinKindAndPassLock() {
        let alwaysAllowed: [WinKind] = [.selfDraw, .gangShang, .robGang, .hotCannon, .heaven, .earth]
        for kind in alwaysAllowed {
            XCTAssertTrue(
                HuGate.canWin(pattern: .pingHu, kind: kind, hasPassport: false),
                "\(kind) should bypass the ping-hu discard gate"
            )
        }
        XCTAssertFalse(HuGate.canWin(
            pattern: .pingHu, kind: .discard, hasPassport: false, hasPassedThisRound: true
        ))
        XCTAssertFalse(HuGate.canWin(
            pattern: .pingHu, kind: .discard, hasPassport: false,
            hasPassedThisRound: true, isYuanBaoDiscard: true
        ))
        var config = RuleConfig()
        config.pingHuNeedsSelfDraw = false
        XCTAssertTrue(HuGate.canWin(
            pattern: .pingHu, kind: .discard, hasPassport: false,
            config: config
        ))
        XCTAssertTrue(HuGate.canWin(
            pattern: .daDuiZi, kind: .discard, hasPassport: false
        ))
    }

    func testDouScoring() {
        let dou = [
            DouRecord(kind: .ming, seat: 0, card: 1, fromSeat: 1),
            DouRecord(kind: .zhuanWan, seat: 0, card: 2),
            DouRecord(kind: .men, seat: 0, card: 3),
            DouRecord(kind: .men, seat: 1, card: 4)
        ]
        // 明豆 5*1 + 转弯豆 5*3 + 闷豆 5*3 = 35
        XCTAssertEqual(Settler.douScoreFor(seat: 0, records: dou), 35)
        XCTAssertEqual(Settler.douScoreFor(seat: 1, records: dou), 15)
    }

    func testChickenCardAndGold() {
        XCTAssertEqual(ChickenScore.chickenCard(from: 5), 6)
        XCTAssertEqual(ChickenScore.chickenCard(from: 9), 1)
        XCTAssertEqual(ChickenScore.chickenCard(from: 18), 10)
        XCTAssertTrue(ChickenScore.isGoldChicken(27))
    }

    func testFixedChickenTileIdentities() {
        XCTAssertTrue(ChickenScore.isFixedChicken(ChickenScore.yaoJi))
        XCTAssertTrue(ChickenScore.isFixedChicken(ChickenScore.wuGuJi))
        XCTAssertFalse(ChickenScore.isFixedChicken(18))
    }

    func testChickenCardWrapsAtNineForEverySuit() {
        for suit in Suit.allCases {
            for rank in 1...9 {
                let flipped = Card.index(suit: suit, rank: rank)
                let nextRank = rank == 9 ? 1 : rank + 1
                XCTAssertEqual(
                    ChickenScore.chickenCard(from: flipped),
                    Card.index(suit: suit, rank: nextRank)
                )
            }
        }
        XCTAssertEqual(ChickenScore.chickenCard(from: 0), 0)
        XCTAssertEqual(ChickenScore.chickenCard(from: 28), 0)
    }

    func testGoldChickenTriggersWhenTheNextChickenIsYaoOrWuGu() {
        for card in 1...Card.count {
            XCTAssertEqual(ChickenScore.isGoldChicken(card), card == 16 || card == 27)
        }
    }

    func testChickenRecordsCoverHandDiscardsGoldAndBaoToggle() {
        let records = ChickenScore.collect(
            listeningSeats: [0],
            hands: [[19, 17, 11, 10], [], [], []],
            discards: [[19], [], [19, 17], []],
            flippedCard: 27,
            firstChickenDiscarder: 0,
            firstChickenCard: 19,
            firstChickenClaimant: nil
        )

        XCTAssertEqual(records.filter { $0.kind == .yao }.count, 1)
        XCTAssertEqual(records.filter { $0.kind == .wuGu }.count, 1)
        XCTAssertTrue(records.filter { $0.kind == .yao }.allSatisfy(\.isGold))
        XCTAssertEqual(records.filter { $0.kind == .bao }.count, 2)
        XCTAssertEqual(records.filter { $0.kind == .chongFeng }.count, 1)
        XCTAssertTrue(records.filter { $0.kind == .bao }.allSatisfy { $0.payerSeats == [2] })
        XCTAssertTrue(records.filter(\.isGold).allSatisfy { $0.ownerSeat == 0 })

        let withoutBao = ChickenScore.collect(
            listeningSeats: [0],
            hands: [[19, 17, 11, 10], [], [], []],
            discards: [[19], [], [19, 17], []],
            flippedCard: 27,
            firstChickenDiscarder: 0,
            firstChickenCard: 19,
            firstChickenClaimant: nil,
            baoEnabled: false
        )
        XCTAssertFalse(withoutBao.contains { $0.kind == .bao })
        XCTAssertEqual(withoutBao.count, records.count - 2)
    }

    func testClaimingTheFirstChickenPaysResponsibilityToTheClaimer() {
        let records = ChickenScore.collect(
            listeningSeats: [1],
            hands: [[], [], [], []],
            discards: [[], [19], [], []],
            flippedCard: 2,
            firstChickenDiscarder: 1,
            firstChickenCard: 19,
            firstChickenClaimant: 0
        )

        let responsibility = records.filter { $0.kind == .responsibility }
        XCTAssertEqual(responsibility.count, 1)
        XCTAssertEqual(responsibility.first?.ownerSeat, 1)
        XCTAssertEqual(responsibility.first?.payerSeats, [0])
        XCTAssertEqual(responsibility.first?.points, 2)
    }

    func testChickenOnlyForCalledSeats() {
        let recs = ChickenScore.collect(
            listeningSeats: [0],
            hands: [[19], [19]],
            discards: [[19], [19]],
            flippedCard: 5,
            firstChickenDiscarder: 0,
            firstChickenCard: 19,
            firstChickenClaimant: nil
        )
        XCTAssertFalse(recs.isEmpty)
        XCTAssertTrue(recs.allSatisfy { $0.ownerSeat == 0 })
        XCTAssertEqual(Settler.chickenScoreFor(seat: 0, records: recs),
                       recs.reduce(0) { $0 + $1.points * $1.payerSeats.count })
    }

    func testPatternRecognition() {
        let xiaoQiDui = [1,1,2,2,3,3,10,10,11,11,19,19,20,20]
        XCTAssertEqual(FanCalculator.recognize(hand: xiaoQiDui, winCard: 20), .xiaoQiDui)
        let longQiDui = [1,1,1,1,2,2,3,3,4,4,5,5,6,6]
        XCTAssertEqual(FanCalculator.recognize(hand: longQiDui, winCard: 6), .qingLongQi)
        let qing = [1,1,2,2,3,3,4,4,5,5,6,6,7,7]
        XCTAssertEqual(FanCalculator.recognize(hand: qing, winCard: 7), .qingQiDui)
    }

    func testPatternRecognitionIncludesExposedMelds() {
        let concealedTriplets = [10,10,10,12,12,12,14,14,14,16,16]
        XCTAssertEqual(
            FanCalculator.recognize(
                hand: concealedTriplets, melds: [1,1,1], winCard: 16
            ),
            .daDuiZi
        )

        let settled = Settler.settle(
            contexts: [WinContext(
                seat: 1, hand: concealedTriplets, melds: [1,1,1],
                winCard: 16, kind: .selfDraw
            )],
            douRecords: [],
            chickenRecords: []
        )
        XCTAssertEqual(settled.winners.first?.pattern, .daDuiZi)
        XCTAssertEqual(settled.winners.first?.patternPoints, BjPattern.daDuiZi.points)
    }

    func testExtrasMapWinKindsAndBaoPrecedence() {
        let hand = [1,1,2,2,3,3,10,10,11,11,19,19,20,20]
        let expectations: [(WinKind, [ExtraScore: Int])] = [
            (.selfDraw, [:]),
            (.discard, [:]),
            (.heaven, [.tianHu: 50]),
            (.gangShang, [.gangKai: 25]),
            (.robGang, [.robGang: 25]),
            (.hotCannon, [.hotCannon: 25]),
            (.earth, [:])
        ]
        for (kind, expected) in expectations {
            XCTAssertEqual(
                FanCalculator.extras(for: WinContext(
                    seat: 0, hand: hand, winCard: 20, kind: kind
                )),
                expected,
                "\(kind) extras differ"
            )
        }

        let yuanBao = FanCalculator.extras(for: WinContext(
            seat: 0, hand: hand, winCard: 20, kind: .selfDraw,
            isBaoTing: true, isShaBao: true, isYuanBao: true
        ))
        XCTAssertEqual(yuanBao, [.yuanBao: 50])
        let baoTing = FanCalculator.extras(for: WinContext(
            seat: 0, hand: hand, winCard: 20, kind: .selfDraw,
            isShaBao: true
        ))
        XCTAssertEqual(baoTing, [.baoTing: 25])
    }

    func testBaoChickenPaidToCalledPlayer() {
        let recs = ChickenScore.collect(
            listeningSeats: [0, 1],
            hands: [[], [], [], []],
            discards: [[], [], [19, 19, 17], []],
            flippedCard: 5,
            firstChickenDiscarder: 2,
            firstChickenCard: 19,
            firstChickenClaimant: nil
        )
        let bao = recs.filter { $0.kind == .bao }
        XCTAssertFalse(bao.isEmpty)
        XCTAssertTrue(bao.allSatisfy { $0.ownerSeat == 0 || $0.ownerSeat == 1 })
        XCTAssertTrue(bao.allSatisfy { $0.payerSeats == [2] })
        XCTAssertEqual(Settler.chickenPayFor(seat: 2, records: recs),
                       recs.filter { $0.payerSeats == [2] }.reduce(0) { $0 + $1.points })
    }

    func testChickenPointsVaryByChickenType() {
        XCTAssertEqual(ChickenRecord(kind: .bao, ownerSeat: 0, payerSeats: [1], card: 19).points, 2)
        XCTAssertEqual(ChickenRecord(kind: .bao, ownerSeat: 0, payerSeats: [1], card: 17).points, 2)
        XCTAssertEqual(ChickenRecord(kind: .chongFeng, ownerSeat: 0, payerSeats: [1], card: 19).points, 4)
        XCTAssertEqual(ChickenRecord(kind: .chongFeng, ownerSeat: 0, payerSeats: [1], card: 17).points, 4)
        XCTAssertEqual(ChickenRecord(kind: .responsibility, ownerSeat: 0, payerSeats: [1], card: 19).points, 2)
        XCTAssertEqual(ChickenRecord(kind: .responsibility, ownerSeat: 0, payerSeats: [1], card: 17).points, 2)
        XCTAssertEqual(ChickenRecord(kind: .gold, ownerSeat: 0, payerSeats: [1], card: 19, isGold: true).points, 6)
        XCTAssertEqual(ChickenRecord(kind: .gold, ownerSeat: 0, payerSeats: [1], card: 17, isGold: true).points, 6)
    }

    func testBaoSeparatesOrdinaryChongResponsibilityAndGangChicken() {
        let records = ChickenScore.collect(
            listeningSeats: [0, 1],
            hands: [[], [], [19, 17], []],
            discards: [[], [], [19, 19], []],
            exposedMelds: [
                [],
                [],
                [ChickenMeld(cards: [17, 17, 17, 17], isGang: true)],
                []
            ],
            flippedCard: 5,
            firstChickenDiscarder: 2,
            firstChickenCard: 19,
            firstChickenClaimant: nil
        )

        let ordinaryBao = records.filter { $0.kind == .bao && !$0.isGang }
        let gangBao = records.filter { $0.kind == .bao && $0.isGang }
        let chongBao = records.filter { $0.kind == .chongFeng && $0.isBao }
        let responsibility = records.filter { $0.kind == .responsibility }

        XCTAssertEqual(ordinaryBao.filter { $0.card == 19 }.count, 2)
        XCTAssertFalse(ordinaryBao.contains { $0.card == 17 })
        XCTAssertTrue(ordinaryBao.allSatisfy { $0.displayKind == "普通包鸡" })
        XCTAssertEqual(gangBao.count, 8)
        XCTAssertTrue(gangBao.allSatisfy { $0.points == 2 && $0.displayKind == "杠鸡包赔" })
        XCTAssertEqual(chongBao.count, 2)
        XCTAssertTrue(chongBao.allSatisfy {
            $0.points == 4 && $0.payerSeats == [2] && $0.displayKind == "包冲鸡"
        })
        XCTAssertTrue(responsibility.isEmpty)
    }

    func testResponsibilityChickenPayoutFollowsListeningPlayer() {
        let discarderUnlistened = ChickenScore.collect(
            listeningSeats: [0], hands: [[], [], [], []], discards: [[], [], [], []],
            exposedMelds: [[ChickenMeld(cards: [19, 19, 19], isGang: false)], [], [], []],
            flippedCard: 5, firstChickenDiscarder: 1, firstChickenCard: 19,
            firstChickenClaimant: 0
        )
        let responsibilityForListener = discarderUnlistened.first { $0.kind == .responsibility }
        XCTAssertEqual(responsibilityForListener?.ownerSeat, 0)
        XCTAssertEqual(responsibilityForListener?.payerSeats, [1])
        XCTAssertEqual(responsibilityForListener?.points, 2)
        let discarderPays = discarderUnlistened
            .filter { $0.ownerSeat == 0 && $0.payerSeats.contains(1) }
            .reduce(0) { $0 + $1.points }
        XCTAssertEqual(discarderPays, 8)

        let claimantUnlistened = ChickenScore.collect(
            listeningSeats: [1, 2, 3], hands: [[], [], [], []], discards: [[], [], [], []],
            exposedMelds: [[ChickenMeld(cards: [19, 19, 19], isGang: false)], [], [], []],
            flippedCard: 5, firstChickenDiscarder: 1, firstChickenCard: 19,
            firstChickenClaimant: 0
        )
        let responsibilityForDiscarder = claimantUnlistened.first { $0.kind == .responsibility }
        XCTAssertEqual(responsibilityForDiscarder?.ownerSeat, 1)
        XCTAssertEqual(responsibilityForDiscarder?.payerSeats, [0])
        XCTAssertEqual(responsibilityForDiscarder?.points, 2)
        for receiver in [1, 2, 3] {
            let received = claimantUnlistened
                .filter { $0.ownerSeat == receiver && $0.payerSeats.contains(0) }
                .reduce(0) { $0 + $1.points }
            XCTAssertEqual(received, receiver == 1 ? 8 : 6)
        }

        let neitherListening = ChickenScore.collect(
            listeningSeats: [2], hands: [[], [], [], []], discards: [[], [], [], []],
            flippedCard: 5, firstChickenDiscarder: 0, firstChickenCard: 19,
            firstChickenClaimant: 1
        )
        XCTAssertFalse(neitherListening.contains { $0.kind == .responsibility })
        XCTAssertFalse(neitherListening.contains { $0.kind == .chongFeng })
    }

    func testGangChickenMatchesPerPayerResponsibilityAndGoldBreakdown() {
        for (flippedCard, expectedBase, expectedLiability, expectedSource, expectedOthers) in [
            (5, 8, 2, 10, 8),
            (27, 24, 6, 30, 24)
        ] {
            let records = ChickenScore.collect(
                listeningSeats: [0],
                hands: [[], [], [], []],
                discards: [[], [], [], []],
                exposedMelds: [
                    [ChickenMeld(cards: [19, 19, 19, 19], isGang: true)],
                    [], [], []
                ],
                flippedCard: flippedCard,
                firstChickenDiscarder: 1,
                firstChickenCard: 19,
                firstChickenClaimant: 0
            )
            let chickenRows = records.filter { $0.kind == .yao && $0.ownerSeat == 0 }
            let liability = records.first { $0.kind == .responsibility }

            XCTAssertEqual(chickenRows.count, 4)
            XCTAssertEqual(chickenRows.reduce(0) { $0 + $1.points }, expectedBase)
            XCTAssertEqual(liability?.points, expectedLiability)
            XCTAssertEqual(records.filter { $0.payerSeats.contains(1) }.reduce(0) { $0 + $1.points },
                           expectedSource)
            XCTAssertEqual(records.filter { $0.payerSeats.contains(2) }.reduce(0) { $0 + $1.points },
                           expectedOthers)
        }
    }

    func testPassWinBlocking() {
        // 听牌者放过本轮首张胡牌后，本轮点炮不得再胡
        XCTAssertFalse(HuGate.canWin(
            pattern: .xiaoQiDui, kind: .discard, hasPassport: true, hasPassedThisRound: true
        ))
        XCTAssertTrue(HuGate.canWin(
            pattern: .xiaoQiDui, kind: .selfDraw, hasPassport: false, hasPassedThisRound: true
        ))
        let penalty = Settler.passWinPenalty(pattern: .xiaoQiDui, seat: 2)
        XCTAssertEqual(penalty.loserSeats, [2])
        XCTAssertTrue(penalty.notes.first?.contains("25") == true)
    }

    func testDrawCheck() {
        let draw = Settler.drawCheck(listeningSeats: [0, 2], patterns: [0: .xiaoQiDui, 2: .pingHu])
        XCTAssertEqual(draw.winners.count, 2)
        XCTAssertEqual(draw.loserSeats.sorted(), [1, 3])
        XCTAssertEqual(draw.scoreChanges, [0: 50, 1: -30, 2: 10, 3: -30])
        let allListening = Settler.drawCheck(listeningSeats: [0, 1, 2, 3], patterns: [:])
        XCTAssertTrue(allListening.winners.isEmpty)
    }

    func testDrawCheckIgnoresAllDouKindsForEveryListeningState() {
        let records = [
            DouRecord(kind: .ming, seat: 0, card: 1, fromSeat: 1),
            DouRecord(kind: .men, seat: 2, card: 2),
            DouRecord(kind: .zhuanWan, seat: 3, card: 3, fromSeat: 0)
        ]
        let cases: [(listening: Set<Int>, net: [Int])] = [
            ([], [0, 0, 0, 0]),
            ([0, 1, 2, 3], [0, 0, 0, 0]),
            ([0, 2], [50, -30, 10, -30])
        ]
        for testCase in cases {
            let draw = Settler.drawCheck(
                listeningSeats: testCase.listening,
                patterns: [0: .xiaoQiDui, 2: .pingHu],
                douRecords: records
            )

            XCTAssertEqual((0..<4).map { draw.scoreChanges[$0, default: 0] }, testCase.net)
            XCTAssertTrue(draw.douDetails.isEmpty)
            XCTAssertTrue(draw.chickenDetails.isEmpty)
            XCTAssertTrue(draw.winners.allSatisfy { $0.douScore == 0 && $0.chickenScore == 0 })
        }
    }

    func testThreeListeningPlayersReceiveOnlyFivePointsAfterDrawnMingGangs() {
        let draw = Settler.drawCheck(
            listeningSeats: [0, 1, 2],
            patterns: [0: .pingHu, 1: .pingHu, 2: .pingHu],
            douRecords: [
                DouRecord(kind: .ming, seat: 2, card: 6, fromSeat: 0),
                DouRecord(kind: .ming, seat: 2, card: 27, fromSeat: 3),
                DouRecord(kind: .ming, seat: 3, card: 20, fromSeat: 0)
            ]
        )

        XCTAssertEqual(draw.scoreChanges, [0: 5, 1: 5, 2: 5, 3: -15])
        XCTAssertEqual(draw.winners.map(\.total), [5, 5, 5])
        XCTAssertTrue(draw.douDetails.isEmpty)
    }

    func testSettlementTotal() {
        let hand = [1,1,2,2,3,3,10,10,11,11,19,19,20,20]
        let ctx = WinContext(seat: 0, hand: hand, winCard: 20, kind: .selfDraw, isCalled: true)
        let result = Settler.settle(
            contexts: [ctx], douRecords: [DouRecord(kind: .men, seat: 0, card: 1)],
            chickenRecords: [], cannonSeat: nil
        )
        let winner = result.winners.first!
        // 小七对 25 + 闷豆 5*3=15 = 40
        XCTAssertEqual(winner.patternPoints, 25)
        XCTAssertEqual(winner.douScore, 15)
        XCTAssertEqual(winner.total, 40)
    }

    func testSuGuaDouBonusRequiresConfiguredValueAndNoChickenOrDou() {
        let hand = [1,2,3,4,5,6,10,11,12,13,14,15,19,19]
        var config = RuleConfig()
        config.suGuaDouBonus = 10

        let plainSelfDraw = Settler.settle(
            contexts: [WinContext(seat: 0, hand: hand, winCard: 19, kind: .selfDraw)],
            douRecords: [],
            chickenRecords: [],
            config: config
        )
        XCTAssertEqual(plainSelfDraw.winners.first?.extras[.suGuaDou], 5)
        XCTAssertEqual(plainSelfDraw.scoreChanges, [0: 30, 1: -10, 2: -10, 3: -10])

        let withChicken = Settler.settle(
            contexts: [WinContext(seat: 0, hand: hand, winCard: 19, kind: .selfDraw)],
            douRecords: [],
            chickenRecords: [ChickenRecord(kind: .yao, ownerSeat: 0, payerSeats: [1], card: 19)],
            config: config
        )
        XCTAssertNil(withChicken.winners.first?.extras[.suGuaDou])
    }

    func testSuGuaDouUsesQingYiSePointsByDefault() {
        let hand = [1,2,3,4,5,6,10,11,12,13,14,15,19,19]
        let result = Settler.settle(
            contexts: [WinContext(seat: 0, hand: hand, winCard: 19, kind: .selfDraw)],
            douRecords: [],
            chickenRecords: []
        )

        XCTAssertEqual(result.winners.first?.extras[.suGuaDou], 20)
        XCTAssertEqual(result.scoreChanges, [0: 75, 1: -25, 2: -25, 3: -25])
    }

    func testSuGuaDouDisabledOrSuppressedByDouOrDiscardWin() {
        let hand = [1,2,3,4,5,6,10,11,12,13,14,15,19,19]
        let context = WinContext(seat: 0, hand: hand, winCard: 19, kind: .selfDraw)
        var config = RuleConfig()
        config.suGuaDouBonus = 0
        let disabled = Settler.settle(contexts: [context], douRecords: [], chickenRecords: [], config: config)
        XCTAssertNil(disabled.winners.first?.extras[.suGuaDou])
        XCTAssertEqual(disabled.scoreChanges, [0: 15, 1: -5, 2: -5, 3: -5])

        let withDou = Settler.settle(
            contexts: [context], douRecords: [DouRecord(kind: .men, seat: 0, card: 1)],
            chickenRecords: []
        )
        XCTAssertNil(withDou.winners.first?.extras[.suGuaDou])

        let discard = Settler.settle(
            contexts: [WinContext(seat: 0, hand: hand, winCard: 19, kind: .discard)],
            douRecords: [], chickenRecords: [], cannonSeat: 1
        )
        XCTAssertNil(discard.winners.first?.extras[.suGuaDou])
        XCTAssertEqual(discard.scoreChanges, [0: 5, 1: -5])
    }

    func testHeavenlySelfDrawCanAlsoQualifyForSuGuaDou() {
        let hand = [1,2,3,4,5,6,10,11,12,13,14,15,19,19]
        let result = Settler.settle(
            contexts: [WinContext(seat: 0, hand: hand, winCard: 19, kind: .heaven)],
            douRecords: [], chickenRecords: []
        )
        XCTAssertEqual(result.winners.first?.extras[.suGuaDou], 20)
        XCTAssertEqual(result.winners.first?.extras[.tianHu], 50)
        XCTAssertEqual(result.scoreChanges, [0: 225, 1: -75, 2: -75, 3: -75])
    }

    func testBaoCoversFlippedAndNextChickenFromDiscardsAndMelds() {
        let records = ChickenScore.collect(
            listeningSeats: [0, 1], hands: [[], [], [], []],
            discards: [[], [], [5, 6], []],
            exposedMelds: [[], [], [ChickenMeld(cards: [6, 6, 6, 6], isGang: true)], []],
            flippedCard: 5, firstChickenDiscarder: nil, firstChickenCard: nil,
            firstChickenClaimant: nil
        )
        let bao = records.filter { $0.kind == .bao }
        for receiver in [0, 1] {
            let received = bao.filter { $0.ownerSeat == receiver }
            XCTAssertEqual(received.filter { $0.card == 5 }.count, 1)
            XCTAssertEqual(received.filter { $0.card == 6 && !$0.isGang }.count, 1)
            XCTAssertEqual(received.filter { $0.card == 6 && $0.isGang }.count, 4)
            XCTAssertTrue(received.allSatisfy { $0.payerSeats == [2] && $0.points == 2 })
        }
        XCTAssertEqual(Settler.chickenPayFor(seat: 2, records: records), 24)
    }

    func testBaoFixedChickenDoesNotCountTwiceWhenItIsTheFlippedOrNextTile() {
        for (flipped, chicken) in [(19, 19), (27, 19), (17, 17), (16, 17)] {
            let records = ChickenScore.collect(
                listeningSeats: [0], hands: [[], [], [], []],
                discards: [[], [chicken], [], []], flippedCard: flipped,
                firstChickenDiscarder: nil, firstChickenCard: nil, firstChickenClaimant: nil
            )
            let bao = records.filter { $0.kind == .bao && $0.card == chicken }
            XCTAssertEqual(bao.count, 1, "翻牌 \(flipped)，鸡牌 \(chicken)")
            XCTAssertEqual(bao.first?.points, ChickenScore.isGoldChicken(flipped) ? 6 : 2)
        }
    }

    func testBaoDisabledExcludesFlippedAndNextChicken() {
        let records = ChickenScore.collect(
            listeningSeats: [0], hands: [[], [], [], []], discards: [[], [5, 6], [], []],
            flippedCard: 5, firstChickenDiscarder: nil, firstChickenCard: nil,
            firstChickenClaimant: nil, baoEnabled: false
        )
        XCTAssertTrue(records.isEmpty)
    }

    func testSettlementRetainsChickenRecordsForBreakdownUI() {
        let record = ChickenRecord(kind: .yao, ownerSeat: 0, payerSeats: [1, 2, 3], card: 19)
        let hand = [1,1,2,2,3,3,10,10,11,11,19,19,20,20]
        let result = Settler.settle(
            contexts: [WinContext(seat: 0, hand: hand, winCard: 20, kind: .selfDraw)],
            douRecords: [],
            chickenRecords: [record]
        )

        XCTAssertEqual(result.chickenDetails.count, 1)
        XCTAssertEqual(result.chickenDetails.first?.ownerSeat, 0)
        XCTAssertEqual(result.chickenDetails.first?.payerSeats, [1, 2, 3])
    }

    func testHotCannonBurnsDiscardersDouAndChickenButKeepsOtherPlayersScores() {
        let discardedDou = DouRecord(kind: .men, seat: 0, card: 1)
        let activeDou = DouRecord(kind: .ming, seat: 1, card: 2, fromSeat: 2)
        let discardedChicken = ChickenRecord(
            kind: .yao, ownerSeat: 0, payerSeats: [1, 2, 3], card: 19
        )
        let activeChicken = ChickenRecord(
            kind: .yao, ownerSeat: 1, payerSeats: [0, 2, 3], card: 20
        )
        let burnedBaoChicken = ChickenRecord(
            kind: .bao, ownerSeat: 1, payerSeats: [0], card: 19, isBao: true
        )
        let hand = [1,2,3, 10,11,12, 19,20,21, 22,23,24, 5,5]
        let result = Settler.settle(
            contexts: [
                WinContext(
                    seat: 1, hand: hand, winCard: 5, kind: .hotCannon,
                    isCalled: true
                )
            ],
            douRecords: [discardedDou, activeDou],
            chickenRecords: [discardedChicken, activeChicken, burnedBaoChicken],
            hotCannonDiscarder: 0,
            cannonSeat: 0
        )

        XCTAssertEqual(result.douDetails.map(\.seat), [1])
        XCTAssertEqual(result.chickenDetails.count, 1)
        XCTAssertEqual(result.chickenDetails.first?.kind, .yao)
        XCTAssertEqual(result.winners.first?.douScore, 5)
        XCTAssertEqual(result.winners.first?.chickenScore, 6)
        XCTAssertEqual(result.winners.first?.extras[.hotCannon], ExtraScore.hotCannon.points)
        XCTAssertTrue(result.notes.contains { $0.contains("全烧") })
    }

    func testSettlementScoreChanges() {
        let settlement = Settlement(
            winners: [
                SeatSettlement(seat: 1, pattern: .pingHu, patternPoints: 15),
                SeatSettlement(seat: 2, pattern: .pingHu, patternPoints: 5)
            ],
            loserSeats: [0, 3]
        )
        XCTAssertEqual(settlement.scoreChanges, [0: -20, 1: 30, 2: 10, 3: -20])
        XCTAssertEqual(settlement.scoreChanges.values.reduce(0, +), 0)
    }

    func testPingHuPaysFiveToEachPayerBeforeChickenTransfers() {
        let chicken = ChickenRecord(
            kind: .yao, ownerSeat: 0, payerSeats: [1, 2, 3], card: 19
        )
        let settlement = Settlement(
            winners: [
                SeatSettlement(
                    seat: 0, pattern: .pingHu, patternPoints: 5, chickenScore: 6
                )
            ],
            loserSeats: [1, 2, 3],
            chickenDetails: [chicken]
        )

        XCTAssertEqual(settlement.pointsPayout(for: settlement.winners[0]), 15)
        XCTAssertEqual(settlement.scoreChanges, [0: 21, 1: -7, 2: -7, 3: -7])
        XCTAssertEqual(settlement.scoreChanges.values.reduce(0, +), 0)
    }

    func testDiscardWinnerIsPaidByOnlyTheCannonSeat() {
        let settlement = Settlement(
            winners: [SeatSettlement(seat: 0, pattern: .pingHu, patternPoints: 5)],
            loserSeats: [2]
        )

        XCTAssertEqual(settlement.scoreChanges, [0: 5, 2: -5])
    }

    func testDouTransfersUseTheConfiguredPayerCount() {
        let settlement = Settlement(
            douDetails: [
                DouRecord(kind: .ming, seat: 0, card: 1, fromSeat: 1),
                DouRecord(kind: .zhuanWan, seat: 1, card: 2),
                DouRecord(kind: .men, seat: 2, card: 3)
            ]
        )

        XCTAssertEqual(settlement.scoreChanges, [0: -5, 1: 5, 2: 10, 3: -10])
        XCTAssertEqual(settlement.scoreChanges.values.reduce(0, +), 0)
    }

    func testSettlementChickenTransfersFollowListedPayersAndBalance() {
        let chickenRecords = [
            ChickenRecord(kind: .yao, ownerSeat: 0, payerSeats: [1, 2, 3], card: 19),
            ChickenRecord(kind: .bao, ownerSeat: 1, payerSeats: [0], card: 17)
        ]
        let settlement = Settlement(
            winners: [
                SeatSettlement(
                    seat: 0, pattern: .pingHu, patternPoints: 5,
                    chickenScore: Settler.chickenScoreFor(seat: 0, records: chickenRecords)
                )
            ],
            loserSeats: [1, 2, 3],
            chickenDetails: chickenRecords
        )

        XCTAssertEqual(settlement.scoreChanges, [0: 19, 1: -5, 2: -7, 3: -7])
        XCTAssertEqual(settlement.scoreChanges.values.reduce(0, +), 0)
    }
}
