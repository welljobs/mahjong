import CoreGraphics
import XCTest
@testable import BjMJApp

final class TableLayoutTests: XCTestCase {
    func testSeatsWallAndFullRiversFitWithoutOverlap() {
        for width: CGFloat in [300, 355, 520, 549, 550, 700, 830, 1320] {
            for height: CGFloat in [165, 200, 239, 240, 310, 520, 850] {
                let size = CGSize(width: width, height: height)
                let layout = TableLayout(size: size)
                let table = CGRect(origin: .zero, size: size)
                var regions = [CGRect(x: table.midX - layout.dial / 2, y: table.midY - layout.dial / 2,
                                      width: layout.dial, height: layout.dial)]
                for seat in 0..<4 {
                    let point = layout.seatCenter(seat)
                    let target = CGRect(x: point.x - layout.seatWidth / 2, y: point.y - layout.seatHeight / 2,
                                        width: layout.seatWidth, height: layout.seatHeight)
                    let bank = layout.river(seat)
                    let river = bank.bounds
                    XCTAssertGreaterThanOrEqual(target.height, 44)
                    XCTAssertGreaterThanOrEqual(river.width + 0.001, bank.tileSize.width)
                    XCTAssertGreaterThanOrEqual(river.height + 0.001, bank.tileSize.height)
                    regions.append(contentsOf: [target, river])
                }
                for (index, region) in regions.enumerated() {
                    XCTAssertTrue(table.contains(region), "Region outside table at \(size): \(region)")
                    for neighbor in regions.dropFirst(index + 1) {
                        XCTAssertTrue(region.intersection(neighbor).isEmpty,
                                      "Overlapping regions at \(size): \(region) and \(neighbor)")
                    }
                }
            }
        }
    }

    func testRiverOriginsDirectionsTurnsAndOverflow() {
        for size in [CGSize(width: 760, height: 208), CGSize(width: 1040, height: 495),
                     CGSize(width: 374, height: 454), CGSize(width: 800, height: 950)] {
            let layout = TableLayout(size: size)
            let hub = CGPoint(x: size.width / 2, y: size.height / 2)
            for seat in 0..<4 {
                let bank = layout.river(seat)
                XCTAssertGreaterThan(bank.perLine, 1)
                let first = bank.center(slot: 0)
                let next = bank.center(slot: 1)
                let wrap = bank.center(slot: bank.perLine)
                switch seat {
                case 0:
                    XCTAssertLessThan(first.x, hub.x)
                    XCTAssertGreaterThan(first.y, hub.y)
                    XCTAssertGreaterThan(next.x, first.x)
                    XCTAssertGreaterThan(wrap.y, first.y)
                    XCTAssertEqual(bank.rotation, 0)
                case 1:
                    XCTAssertGreaterThan(first.x, hub.x)
                    XCTAssertGreaterThan(first.y, hub.y)
                    XCTAssertLessThan(next.y, first.y)
                    XCTAssertGreaterThan(wrap.x, first.x)
                    XCTAssertEqual(bank.rotation, -90)
                case 2:
                    XCTAssertGreaterThan(first.x, hub.x)
                    XCTAssertLessThan(first.y, hub.y)
                    XCTAssertLessThan(next.x, first.x)
                    XCTAssertLessThan(wrap.y, first.y)
                    XCTAssertEqual(bank.rotation, 0)
                default:
                    XCTAssertLessThan(first.x, hub.x)
                    XCTAssertLessThan(first.y, hub.y)
                    XCTAssertGreaterThan(next.y, first.y)
                    XCTAssertLessThan(wrap.x, first.x)
                    XCTAssertEqual(bank.rotation, 90)
                }
                var tiles: [CGRect] = []
                for slot in 0..<bank.capacity {
                    let p = bank.center(slot: slot)
                    let box = CGRect(x: p.x - bank.tileSize.width / 2, y: p.y - bank.tileSize.height / 2,
                                     width: bank.tileSize.width, height: bank.tileSize.height)
                    XCTAssertTrue(bank.bounds.insetBy(dx: -0.001, dy: -0.001).contains(box))
                    XCTAssertTrue(tiles.allSatisfy { box.intersection($0).isEmpty })
                    tiles.append(box)
                }
                XCTAssertEqual(bank.visibleIndices(count: bank.capacity), 0..<bank.capacity)
                let visible = bank.visibleIndices(count: bank.capacity + 1)
                XCTAssertEqual(visible.last, bank.capacity)
                XCTAssertEqual(visible.first, bank.lines > 1 ? bank.perLine : 1)
            }
        }
    }
}
