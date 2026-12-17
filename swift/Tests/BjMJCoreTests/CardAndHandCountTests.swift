import XCTest
@testable import BjMJCore

final class CardAndHandCountTests: XCTestCase {
    func testEveryCardRoundTripsThroughSuitRankAndIndex() {
        for suit in Suit.allCases {
            for rank in 1...9 {
                let card = Card.index(suit: suit, rank: rank)
                XCTAssertEqual(Card.suit(of: card), suit)
                XCTAssertEqual(Card.rank(of: card), rank)
                XCTAssertEqual(card, suit.from + rank - 1)
            }
        }
    }

    func testSuitRangesAndNamesCoverTheThreeLegalSuits() {
        XCTAssertEqual(Suit.allCases.map(\.from), [1, 10, 19])
        XCTAssertEqual(Suit.allCases.map(\.to), [9, 18, 27])
        XCTAssertEqual(Suit.allCases.map(\.description), ["万", "筒", "条"])
    }

    func testInvalidCardIndicesHaveNoSuitOrDisplayName() {
        for card in [-1, 0, 28, 99] {
            XCTAssertNil(Card.suit(of: card))
            XCTAssertEqual(Card.string(card), "?")
        }
    }

    func testHandCountsTrackDuplicateTilesAndSuitKeys() {
        let counts = HandCounts([1, 1, 2, 5, 9, 10, 10, 18, 19, 27])

        XCTAssertEqual(counts.total, 10)
        XCTAssertEqual(counts[1], 2)
        XCTAssertEqual(counts.cardCount(suit: .wan), 5)
        XCTAssertEqual(counts.cardCount(suit: .tong), 3)
        XCTAssertEqual(counts.cardCount(suit: .tiao), 2)
        XCTAssertEqual(counts.key(suit: .wan), 210010001)
    }

    func testHandCountsIgnoreIndicesOutsideTheTileDomain() {
        let counts = HandCounts([-1, 0, 1, 28, 100])

        XCTAssertEqual(counts.total, 1)
        XCTAssertEqual(counts[1], 1)
    }
}
