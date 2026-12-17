import XCTest
@testable import BjMJCore

final class PatternScoringTests: XCTestCase {
    private struct Example {
        let pattern: BjPattern
        let points: Int
        let hand: [Int]
        let meld: [Int]
        let winCard: Int

        init(_ pattern: BjPattern, _ points: Int, _ hand: [Int], meld: [Int] = [], winCard: Int) {
            self.pattern = pattern
            self.points = points
            self.hand = hand
            self.meld = meld
            self.winCard = winCard
        }

        func context(_ kind: WinKind) -> WinContext {
            WinContext(seat: 0, hand: hand, melds: meld, winCard: winCard, kind: kind)
        }
    }

    // Winning tiles are included in the concealed hand. Each exposed meld is a real pung.
    private let examples = [
        Example(.pingHu, 5, [1,2,3, 5,6,7, 10,11,12, 13,14,15, 9,9], winCard: 12),
        Example(.daDuiZi, 15, [1,1,1, 5,5,5, 11,11,11, 14,14,14, 8,8], winCard: 5),
        Example(.xiaoQiDui, 25, [1,1, 3,3, 5,5, 7,7, 10,10, 12,12, 14,14], winCard: 3),
        Example(.qingYiSe, 25, [1,2,3, 4,5,6, 6,7,8, 9,9], meld: [2,2,2], winCard: 5),
        Example(.qingDaDui, 40, [1,1,1, 3,3,3, 7,7,7, 9,9], meld: [5,5,5], winCard: 7),
        Example(.diLong, 50, [1,1, 4,4, 7,7, 11,11, 14,14, 8], meld: [8,8,8], winCard: 8),
        Example(.longQiDui, 50, [1,1,1,1, 4,4, 7,7, 10,10, 12,12, 14,14], winCard: 14),
        Example(.qingQiDui, 50, [1,1, 2,2, 3,3, 4,4, 5,5, 6,6, 7,7], winCard: 7),
        Example(.danDiao, 50, [1,1,1, 3,3,3, 7,7,7, 9,9], meld: [5,5,5], winCard: 9),
        Example(.qingLongQi, 75, [1,1,1,1, 2,2, 4,4, 5,5, 7,7, 8,8], winCard: 2),
        Example(.qingDiLong, 75, [1,1, 2,2, 4,4, 5,5, 7,7, 8], meld: [8,8,8], winCard: 8)
    ]

    func testEveryWinningPatternSettlesItsBaseShareForSelfDrawAndDiscard() throws {
        XCTAssertEqual(Set(examples.map(\.pattern)), Set(BjPattern.allCases))
        var config = RuleConfig()
        config.suGuaDouBonus = 0
        config.pingHuNeedsSelfDraw = false
        for example in examples {
            let name = example.pattern.rawValue
            let isLegal = HuJudge.isHu(example.hand)
                || (example.meld.isEmpty && SpecialHands.isSevenPairs(example.hand))
                || SpecialHands.isDiLong(hand: example.hand, melds: example.meld, winCard: example.winCard)
            XCTAssertTrue(isLegal, name)
            for kind in [WinKind.selfDraw, .discard] {
                let discard = kind == .discard
                let result = Settler.settle(contexts: [example.context(kind)], douRecords: [], chickenRecords: [],
                                            cannonSeat: discard ? 1 : nil, config: config)
                let winner = try XCTUnwrap(result.winners.first, name)
                XCTAssertEqual(winner.pattern, example.pattern, name)
                XCTAssertEqual(winner.patternPoints, example.points, name)
                XCTAssertTrue(winner.extras.isEmpty, name)
                let points = example.points
                let expected = discard ? [points, -points, 0, 0] : [3 * points, -points, -points, -points]
                XCTAssertEqual((0..<4).map { result.scoreChanges[$0, default: 0] }, expected, "\(name) \(kind.rawValue)")
            }
        }
    }

    func testEachPatternWithAnUnclaimedFirstChickenAndAnOpponentsConcealedKong() throws {
        // Seat 0 discarded the first 8-tong (4 from each opponent).
        // Seat 2 declared a concealed kong of 9-tiao (5 from each other seat).
        let kong = ChickenMeld(cards: [27,27,27,27], isGang: true)
        let dou = DouRecord(kind: .men, seat: 2, card: 27)
        for example in examples {
            let ownMelds = example.meld.isEmpty ? [] : [ChickenMeld(cards: example.meld, isGang: false)]
            let chickens = ChickenScore.collect(listeningSeats: [0], hands: [example.hand, [], [], []],
                                                discards: [[17], [], [], []], exposedMelds: [ownMelds, [], [kong], []],
                                                flippedCard: 24, firstChickenDiscarder: 0, firstChickenCard: 17,
                                                firstChickenClaimant: nil)
            for kind in [WinKind.selfDraw, .discard] {
                var config = RuleConfig()
                config.pingHuNeedsSelfDraw = false
                let discard = kind == .discard
                let result = Settler.settle(contexts: [example.context(kind)], douRecords: [dou],
                                            chickenRecords: chickens, cannonSeat: discard ? 1 : nil, config: config)
                let winner = try XCTUnwrap(result.winners.first)
                XCTAssertEqual(winner.pattern, example.pattern)
                XCTAssertEqual(winner.chickenScore, 12)
                XCTAssertEqual(winner.douScore, 0)
                let p = example.points
                let expected = discard ? [p + 7, -p - 9, 11, -9] : [3 * p + 7, -p - 9, 11 - p, -p - 9]
                XCTAssertEqual((0..<4).map { result.scoreChanges[$0, default: 0] }, expected,
                               "\(example.pattern.rawValue) \(kind.rawValue)")
            }
        }
    }

    func testWinAndReportBonusesChargeTheSamePayersAsThePattern() throws {
        let hand = [1,2,3, 1,2,3, 4,5,6, 6,7,8, 9,9]
        // Pure one suit scores 25. The winning 8 completes a sequence and can be a robbed fourth copy.
        let scenarios: [(WinKind, Bool, [ExtraScore: Int], [Int])] = [
            (.heaven, true, [.tianHu: 50, .yuanBao: 50], [375, -125, -125, -125]),
            (.selfDraw, false, [.baoTing: 25], [150, -50, -50, -50]),
            (.discard, true, [.yuanBao: 50], [75, -75, 0, 0]),
            (.hotCannon, true, [.hotCannon: 25, .yuanBao: 50], [100, -100, 0, 0]),
            (.robGang, false, [.robGang: 25, .baoTing: 25], [75, -75, 0, 0])
        ]
        for (kind, originalReport, extras, balances) in scenarios {
            let cannon = [.discard, .hotCannon, .robGang].contains(kind) ? 1 : nil
            let context = WinContext(seat: 0, hand: hand, winCard: 8, kind: kind,
                                     isBaoTing: true, isYuanBao: originalReport)
            let result = Settler.settle(contexts: [context], douRecords: [], chickenRecords: [],
                                        hotCannonDiscarder: kind == .hotCannon ? cannon : nil,
                                        robbedGangSeat: kind == .robGang ? cannon : nil, cannonSeat: cannon)
            let winner = try XCTUnwrap(result.winners.first)
            XCTAssertEqual(winner.pattern, .qingYiSe)
            XCTAssertEqual(winner.extras, extras)
            XCTAssertEqual((0..<4).map { result.scoreChanges[$0, default: 0] }, balances, kind.rawValue)
        }
    }

    func testKongReplacementScoresPatternBonusAndConcealedKongSeparately() throws {
        let context = WinContext(seat: 0, hand: [1,1,1, 3,3,3, 7,7,7, 9,9],
                                 melds: [11,11,11,11], winCard: 7, kind: .gangShang)
        let result = Settler.settle(contexts: [context], douRecords: [DouRecord(kind: .men, seat: 0, card: 11)],
                                    chickenRecords: [])
        let winner = try XCTUnwrap(result.winners.first)
        XCTAssertEqual(winner.pattern, .daDuiZi)
        XCTAssertEqual(winner.extras, [.gangKai: 25])
        XCTAssertEqual(winner.douScore, 15)
        XCTAssertEqual(result.scoreChanges, [0: 135, 1: -45, 2: -45, 3: -45])
    }

    func testExposedPungsCannotSupplyTilesToAConcealedSequence() {
        let pungs = [1,1,1, 2,2,2, 3,3,3]
        for (pair, expected) in [(4, BjPattern.qingYiSe), (11, .pingHu)] {
            let hand = [1,2,3,pair,pair]
            XCTAssertTrue(HuJudge.isHu(hand))
            for winCard in [3, pair] {
                let pattern = FanCalculator.recognize(hand: hand, melds: pungs, winCard: winCard)
                XCTAssertEqual(pattern, expected)
                XCTAssertEqual(HuGate.canWin(pattern: pattern, kind: .discard, hasPassport: false),
                               expected == .qingYiSe)
            }
        }
    }

    func testPureTripletsScoreSingleWaitOnlyIfWinningTileCanFormThePairWithGui() {
        let needsTriplet = [1,1,27, 2,2,2, 4,4,4, 6,6,6, 8,8]
        let needsPair = [1,1,1, 2,2,2, 4,4,4, 6,6,6, 8,27]
        let examples = [(needsTriplet, 8, BjPattern.danDiao), (needsTriplet, 27, .qingDaDui),
                        (needsPair, 27, .danDiao)]
        for (hand, card, expected) in examples {
            XCTAssertTrue(HuJudge.isHu(hand, guiCard: 27))
            XCTAssertEqual(FanCalculator.recognize(hand: hand, winCard: card, guiCard: 27), expected)
        }
    }
}
