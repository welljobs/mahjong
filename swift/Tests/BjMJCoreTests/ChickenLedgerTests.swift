import XCTest
@testable import BjMJCore

final class ChickenLedgerTests: XCTestCase {
    // Rows are the payers, columns are the recipients. Checking just the sum or
    // each seat's net change would miss equal transfers in opposite directions.
    private func assertPayments(
        _ records: [ChickenRecord], _ expected: [[Int]], net: [Int],
        file: StaticString = #filePath, line: UInt = #line
    ) {
        var actual = Array(repeating: Array(repeating: 0, count: 4), count: 4)
        for record in records {
            XCTAssertTrue((0..<4).contains(record.ownerSeat), file: file, line: line)
            XCTAssertFalse(record.payerSeats.contains(record.ownerSeat), file: file, line: line)
            for payer in record.payerSeats {
                actual[payer][record.ownerSeat] += record.points
            }
        }
        XCTAssertEqual(actual, expected, file: file, line: line)
        let changes = Settlement(chickenDetails: records).scoreChanges
        XCTAssertEqual((0..<4).map { changes[$0, default: 0] }, net, file: file, line: line)
        for seat in 0..<4 {
            XCTAssertEqual(Settler.chickenScoreFor(seat: seat, records: records),
                           expected.reduce(0) { $0 + $1[seat] }, file: file, line: line)
            XCTAssertEqual(Settler.chickenPayFor(seat: seat, records: records),
                           expected[seat].reduce(0, +), file: file, line: line)
        }
    }

    func testEveryFlipPaysEachPhysicalChickenOnceInWinningHandsOfAllThreeSuits() {
        // Use a complete opening hand in each suit; all three opponents have
        // non-listening hands, and a fourth copy of any flip is still available.
        let nextTiles = [2,3,4,5,6,7,8,9,1, 11,12,13,14,15,16,17,18,10, 20,21,22,23,24,25,26,27,19]
        for suit in 0..<3 {
            let winner = [1,2,3,4,5,6,7,8,9,1,2,3,4,4].map { $0 + 9 * suit }
            let otherSuits = (0..<3).filter { $0 != suit }
            let idle = [1,2,4,5,7,8,9].map { $0 + 9 * otherSuits[0] }
                + [1,2,4,5,7,8].map { $0 + 9 * otherSuits[1] }
            XCTAssertTrue(HuJudge.isHu(winner))
            XCTAssertTrue(HuJudge.ting(idle).isEmpty)
            for (offset, next) in nextTiles.enumerated() {
                let flip = offset + 1
                let gold = flip == 16 || flip == 27
                let distinctChickenTiles: Set<Int> = [17, 19, flip, next]
                let billedTiles = winner.filter(distinctChickenTiles.contains)
                let records = ChickenScore.collect(
                    listeningSeats: [0], hands: [winner, idle, idle, idle], discards: [],
                    flippedCard: flip, firstChickenDiscarder: nil, firstChickenCard: nil,
                    firstChickenClaimant: nil
                )
                let scenario = "suit \(suit), flip \(flip)"
                XCTAssertEqual(records.map(\.card).sorted(), billedTiles.sorted(), scenario)
                XCTAssertTrue(records.allSatisfy {
                    $0.ownerSeat == 0 && $0.payerSeats == [1, 2, 3] && $0.isGold == gold
                        && $0.points == (gold ? 6 : 2)
                }, scenario)
                let share = billedTiles.count * (gold ? 6 : 2)
                let changes = Settlement(chickenDetails: records).scoreChanges
                XCTAssertEqual((0..<4).map { changes[$0, default: 0] },
                               [share * 3, -share, -share, -share], scenario)
            }
        }
    }

    func testConcealedExposedAndDiscardedChickensHaveExactFourSeatPayments() {
        // Seat 0 wins with a pung of 6万; seat 1 waits on 9筒. Seat 2 has a
        // concealed kong of 1条, then discards the first 8筒 and a second 8筒.
        // Seat 3 has both a concealed and a discarded 5万: only the discard pays.
        let hands = [
            [1,2,3,10,11,12,22,23,24,17,17],
            [1,2,3,7,8,9,10,11,12,22,23,24,18],
            [1,4,7,10,13,16,18,20,23,25],
            [2,4,5,6,8,11,13,15,18,20,21,25,27]
        ]
        let discards = [[3,13], [5,8,13], [17,14,17], [16,5,27]]
        let melds = [[ChickenMeld(cards: [6,6,6], isGang: false)], [],
                     [ChickenMeld(cards: [19,19,19,19], isGang: true)], []]
        func collect(_ flip: Int, baoEnabled: Bool = true) -> [ChickenRecord] {
            let occupied = hands.flatMap { $0 } + discards.flatMap { $0 } + melds.flatMap { $0.flatMap(\.cards) } + [flip]
            XCTAssertLessThanOrEqual(HandCounts(occupied).counts.max() ?? 0, 4)
            return ChickenScore.collect(listeningSeats: [0, 1], hands: hands, discards: discards,
                                        exposedMelds: melds, flippedCard: flip, firstChickenDiscarder: 2,
                                        firstChickenCard: 17, firstChickenClaimant: nil, baoEnabled: baoEnabled)
        }

        // Flip 5万. Seats 0/1 earn 10/2 from every opponent. Seat 2 owes each
        // listener 8 for the kong + 4 for the first discard + 2 for the next.
        let ordinary = collect(5)
        assertPayments(ordinary, [[0,2,0,0], [10,0,0,0], [24,16,0,0], [12,4,0,0]],
                       net: [44,12,-40,-16])
        XCTAssertEqual(ordinary.filter { $0.kind == .wuGu }.count, 2)
        XCTAssertEqual(ordinary.filter { $0.kind == .fanPai }.map(\.card), [6,6,6])
        XCTAssertEqual(ordinary.filter { $0.kind == .benJi }.map(\.card), [5])
        XCTAssertEqual(ordinary.filter { $0.isGang && $0.isBao }.count, 8)
        XCTAssertEqual(ordinary.filter { $0.kind == .chongFeng && $0.isBao }.count, 2)

        // Flip 7筒: the new flip changes which tiles are chickens. Seat 2 now
        // owes 24 + 12 + 6 per listener, and seat 3's visible 7筒 pays 6.
        let gold = collect(16)
        assertPayments(gold, [[0,0,0,0], [12,0,0,0], [54,42,0,0], [18,6,0,0]],
                       net: [84,36,-96,-24])
        XCTAssertTrue(gold.allSatisfy(\.isGold))
        XCTAssertEqual(gold.filter { $0.kind == .chongFeng }.map(\.points), [12,12])

        assertPayments(collect(5, baoEnabled: false),
                       [[0,2,0,0], [10,0,0,0], [10,2,0,0], [10,2,0,0]],
                       net: [28,-4,-12,-12])
    }

    func testOnlyFirstOfTwoIdenticalDiscardsReceivesTheChongPremium() {
        // Seat 2 owns three 8筒: one in hand and two in its river. When the
        // flip is also 8筒, all four physical copies are accounted for.
        for (flip, share) in [(5, 8), (17, 8), (16, 24)] {
            let records = ChickenScore.collect(
                listeningSeats: [2], hands: [[], [], [17]], discards: [[], [], [17, 17]],
                flippedCard: flip, firstChickenDiscarder: 2, firstChickenCard: 17, firstChickenClaimant: nil
            )
            XCTAssertEqual(records.filter { $0.kind == .chongFeng }.count, 1)
            XCTAssertEqual(records.filter { $0.kind == .wuGu }.count, 2)
            XCTAssertFalse(records.contains(where: \.isBao))
            assertPayments(records, [[0,0,share,0], [0,0,share,0], [0,0,0,0], [0,0,share,0]],
                           net: [-share,-share,3*share,-share])
        }
    }

    func testEachChickenKindGetsItsOwnChargingPremiumWithoutDoubleCounting() {
        let firsts = [FirstChickenDiscard(card: 19, seat: 0), FirstChickenDiscard(card: 17, seat: 0)]
        for (flip, share) in [(5, 12), (16, 36)] {
            let records = ChickenScore.collect(
                listeningSeats: [0,1,2,3], hands: [], discards: [[19,17,19,17]],
                flippedCard: flip, firstChickenDiscards: firsts
            )
            XCTAssertEqual(records.filter { $0.kind == .chongFeng }.map(\.card).sorted(), [17,19])
            XCTAssertEqual(records.filter { $0.kind == .yao || $0.kind == .wuGu }.count, 2)
            assertPayments(records, [[0,0,0,0], [share,0,0,0], [share,0,0,0], [share,0,0,0]],
                           net: [3*share,-share,-share,-share])

            let bao = ChickenScore.collect(
                listeningSeats: [1,2], hands: [], discards: [[19,17,19,17]],
                flippedCard: flip, firstChickenDiscards: firsts
            )
            XCTAssertEqual(bao.filter { $0.kind == .chongFeng && $0.isBao }.count, 4)
            assertPayments(bao, [[0,share,share,0], [0,0,0,0], [0,0,0,0], [0,0,0,0]],
                           net: [-2*share,share,share,0])
        }
        XCTAssertTrue(ChickenScore.collect(
            listeningSeats: [1,2], hands: [], discards: [[19,17,19,17]],
            flippedCard: 5, firstChickenDiscards: firsts, baoEnabled: false
        ).isEmpty)
    }

    func testClaimedBambooKeepsItsResponsibilityWhileDotsKeepTheirChargingPremium() {
        let records = ChickenScore.collect(
            listeningSeats: [0,1,2,3], hands: [], discards: [[], [], [17,17]],
            exposedMelds: [[], [ChickenMeld(cards: [19,19,19], isGang: false)]],
            flippedCard: 5,
            firstChickenDiscards: [FirstChickenDiscard(card: 19, seat: 0, claimantSeat: 1),
                                   FirstChickenDiscard(card: 17, seat: 2)]
        )
        XCTAssertEqual(records.filter { $0.kind == .chongFeng }.map(\.card), [17])
        XCTAssertEqual(records.filter { $0.kind == .responsibility }.map(\.card), [19])
        assertPayments(records, [[0,8,6,0], [0,0,6,0], [0,6,0,0], [0,6,6,0]],
                       net: [-14,14,12,-12])
    }

    func testBothClaimedChickenKindsKeepTheirOwnResponsibilityPayments() {
        let records = ChickenScore.collect(
            listeningSeats: [1,3], hands: [], discards: [],
            exposedMelds: [[], [ChickenMeld(cards: [19,19,19], isGang: false)],
                           [], [ChickenMeld(cards: [17,17,17,17], isGang: true)]],
            flippedCard: 5,
            firstChickenDiscards: [FirstChickenDiscard(card: 19, seat: 0, claimantSeat: 1),
                                   FirstChickenDiscard(card: 17, seat: 2, claimantSeat: 3)]
        )
        XCTAssertFalse(records.contains { $0.kind == .chongFeng })
        XCTAssertEqual(records.filter { $0.kind == .responsibility }.map(\.card).sorted(), [17,19])
        assertPayments(records, [[0,8,0,8], [0,0,0,8], [0,6,0,10], [0,6,0,0]],
                       net: [-16,12,-16,20])
    }

    func testFirstChickenPungAndKongSettleLiabilityInBothDirections() {
        // These are the only chicken tiles in each snapshot. The claimed
        // discard is in seat 0's meld, never also in seat 1's river.
        for count in [3, 4] {
            let meld = ChickenMeld(cards: Array(repeating: 19, count: count), isGang: count == 4)
            for flip in [5, 27] {
                let share = (count == 3 ? 6 : 8) * (flip == 5 ? 1 : 3)
                let responsibility = flip == 5 ? 2 : 6
                func collect(_ listening: Set<Int>) -> [ChickenRecord] {
                    ChickenScore.collect(listeningSeats: listening, hands: [], discards: [],
                                         exposedMelds: [[meld]], flippedCard: flip,
                                         firstChickenDiscarder: 1, firstChickenCard: 19, firstChickenClaimant: 0)
                }

                for listening: Set<Int> in [[0], [0,1,2,3]] {
                    let records = collect(listening)
                    let extra = records.filter { $0.kind == .responsibility }
                    XCTAssertEqual(extra.count, 1)
                    XCTAssertEqual(extra.first?.isBao, !listening.contains(1))
                    XCTAssertFalse(records.contains { $0.kind == .chongFeng })
                    assertPayments(records, [[0,0,0,0], [share+responsibility,0,0,0],
                                             [share,0,0,0], [share,0,0,0]],
                                   net: [3*share+responsibility,-share-responsibility,-share,-share])
                }

                let reversed = collect([1,2])
                assertPayments(reversed, [[0,share+responsibility,share,0], [0,0,0,0],
                                          [0,0,0,0], [0,0,0,0]],
                               net: [-2*share-responsibility,share+responsibility,share,0])
                let neither = collect([2])
                XCTAssertFalse(neither.contains { $0.kind == .responsibility })
                assertPayments(neither, [[0,0,share,0], [0,0,0,0], [0,0,0,0], [0,0,0,0]],
                               net: [-share,0,share,0])
                XCTAssertTrue(collect([]).isEmpty)
            }
        }
    }
}
