import XCTest
#if os(iOS)
import UIKit
#endif

/// These interactions run against the installed app on macOS, iPhone, and iPad.
final class TableInteractionTests: XCTestCase {
    private let timeout: TimeInterval = 45

    override func setUpWithError() throws {
        continueAfterFailure = false
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
    }

    private func launchHome(_ scenario: String = "deal") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["QIANSHAN_UI_TEST_SCENARIO"] = scenario
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: timeout))
        return app
    }

    private func launch(_ scenario: String = "deal") -> XCUIApplication {
        let app = launchHome(scenario)
        press(app.buttons["home.enter"])
        return app
    }

    private func revealInSheet(_ control: XCUIElement, in app: XCUIApplication,
                               file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(control.waitForExistence(timeout: timeout), "Could not find \(control)", file: file, line: line)
        for _ in 0..<3 where !control.isHittable {
            let scroll = app.scrollViews.firstMatch
            guard scroll.exists else { break }
            let above = control.frame.minY < scroll.frame.minY
            #if os(macOS)
            scroll.scroll(byDeltaX: 0, deltaY: above ? 240 : -240)
            #else
            if above { scroll.swipeDown() } else { scroll.swipeUp() }
            #endif
        }
        XCTAssertTrue(control.isHittable, "Could not reach \(control)", file: file, line: line)
    }

    private func press(_ control: XCUIElement,
                       file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(control.waitForExistence(timeout: timeout), "Could not find \(control)", file: file, line: line)
        XCTAssertTrue(control.isHittable, "Could not reach \(control)", file: file, line: line)
        #if os(macOS)
        control.click()
        #else
        control.tap()
        #endif
    }

    private func attach(_ name: String, _ app: XCUIApplication) {
        #if os(iOS)
        // XCUIApplication's old crop can survive an iPad rotation even after the
        // window has laid out. Capture the composed display in its current orientation.
        let screenshot = XCUIScreen.main.screenshot()
        #else
        let screenshot = app.screenshot()
        #endif
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// AppKit buttons can expose their visible text as a title instead of a label.
    private func caption(_ control: XCUIElement) -> String {
        let label = control.label
        return label.isEmpty ? control.title : label
    }

    private func switchValue(_ control: XCUIElement) -> String? {
        if let value = control.value as? NSNumber { return value.stringValue }
        return control.value as? String
    }

    private func visibleText(_ text: String, in app: XCUIApplication) -> XCUIElement {
        #if os(macOS)
        // AppKit groups adjacent log entries into one whitespace-delimited value.
        // Require a complete entry or heading, including a legal tile for the generic discard check.
        let entry = text == "你打出 " ? "你打出 [1-9][万筒条]" : NSRegularExpression.escapedPattern(for: text)
        let pattern = #"(?s)(?:.*\s)?\#(entry)(?:\s.*)?"#
        return app.descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@ OR title MATCHES %@ OR value MATCHES %@", pattern, pattern, pattern)
        ).firstMatch
        #else
        return app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", text, text)
        ).firstMatch
        #endif
    }

    private func tiles(named name: String, in container: XCUIElement) -> XCUIElementQuery {
        container.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR title == %@", name, name))
    }

    private func wildcardTiles(_ name: String, in container: XCUIElement) -> XCUIElementQuery {
        container.descendants(matching: .any).matching(NSPredicate(
            format: "(label BEGINSWITH %@ AND label CONTAINS %@) OR (title BEGINSWITH %@ AND title CONTAINS %@)",
            name + "，", "癞子", name + "，", "癞子"))
    }

    private func checkTableFits(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.buttons["hand.tile.0"].waitForExistence(timeout: timeout), file: file, line: line)
        let window = app.windows.firstMatch.frame
        let surface = app.descendants(matching: .any).matching(identifier: "table.surface").firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: timeout), file: file, line: line)
        let table = surface.frame.insetBy(dx: -1, dy: -1)
        #if os(macOS)
        // The title bar belongs to the native window, above the playable table.
        let playArea = CGRect(x: window.minX, y: window.minY + 40,
                              width: window.width, height: window.height - 40)
        #else
        let playArea = window
        #endif
        XCTAssertTrue(table.contains(playArea), "The table at \(table) must fill \(playArea)", file: file, line: line)
        func hitRegion(_ identifier: String) -> CGRect {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.isHittable, "\(identifier) must be immediately reachable", file: file, line: line)
            let frame = button.frame
            XCTAssertFalse(frame.isEmpty, "\(identifier) has an empty hit region", file: file, line: line)
            XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(frame),
                          "\(identifier) at \(frame) extends past the window \(window)", file: file, line: line)
            return frame
        }
        let seats = (0..<4).map { hitRegion("table.seat.\($0)") }
        let controls = seats + [hitRegion("action.discard"), hitRegion("toolbar.home")]
        let frames = (0..<14).map { index -> CGRect in
            hitRegion("hand.tile.\(index)")
        }
        var rows: [(y: CGFloat, count: Int)] = []
        for frame in frames {
            XCTAssertTrue(table.contains(frame), "Hand tile \(frame) falls off table \(table)", file: file, line: line)
            for control in controls {
                let overlap = control.intersection(frame)
                XCTAssertTrue(overlap.isNull || overlap.width <= 1 || overlap.height <= 1,
                              "A control obscures the hand at \(overlap)", file: file, line: line)
            }
            XCTAssertGreaterThan(frame.width, 25, "Rack tile compressed down to \(frame)", file: file, line: line)
            if let index = rows.firstIndex(where: { abs($0.y - frame.midY) < 4 }) {
                rows[index].count += 1
            } else {
                rows.append((frame.midY, 1))
            }
        }
        XCTAssertEqual(rows.map(\.count).sorted(), window.width < 610 ? [7, 7] : [14],
                       "One complete wide rack or two compact rows", file: file, line: line)
        for i in frames.indices {
            for j in frames.indices where j > i {
                let overlap = frames[i].intersection(frames[j])
                XCTAssertTrue(overlap.isNull || overlap.width <= 1 || overlap.height <= 1,
                              "Hand hit regions \(i) and \(j) overlap: \(overlap)", file: file, line: line)
            }
        }
    }

    func testBoardAndRackAtDeviceWidth() {
        let app = launch()
        checkTableFits(in: app)
        attach("牌桌布局", app)
        #if os(iOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let landscape = NSPredicate { _, _ in
            let frame = app.windows.firstMatch.frame
            return frame.width > frame.height
        }
        let rotated = XCTNSPredicateExpectation(predicate: landscape, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 10), .completed)
        checkTableFits(in: app)
        attach("横屏牌桌", app)
        #endif
    }

    func testHomeStartsAndResumesSelectedHand() {
        let app = launchHome()
        let enter = app.buttons["home.enter"]
        XCTAssertTrue(enter.waitForExistence(timeout: timeout))
        XCTAssertTrue(caption(enter).contains("开始对局"))
        XCTAssertFalse(app.buttons["table.seat.0"].exists)
        attach("首页", app)
        press(enter)

        let tile = app.buttons["hand.tile.0"]
        press(tile)
        let discard = app.buttons["action.discard"]
        let chosen = caption(discard)
        XCTAssertTrue(chosen.contains("打出"))
        press(app.buttons["toolbar.home"])
        XCTAssertTrue(enter.waitForExistence(timeout: timeout))
        XCTAssertTrue(caption(enter).contains("继续对局"))
        XCTAssertFalse(tile.exists)
        press(enter)

        XCTAssertTrue(discard.waitForExistence(timeout: timeout))
        XCTAssertEqual(caption(discard), chosen)
        // Tapping the same physical tile again must discard the preselected tile.
        press(tile)
        let card = chosen.components(separatedBy: "·").last?.trimmingCharacters(in: .whitespaces) ?? ""
        press(app.buttons["toolbar.log"])
        XCTAssertTrue(visibleText("你打出 " + card, in: app).waitForExistence(timeout: timeout))
    }

    func testTripletCanChoosePungOrKongOnEightDots() {
        #if os(iOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        for (choice, logEntry, remaining) in [("碰", "你碰 8筒", 55), ("杠", "你明杠 8筒", 54)] {
            let app = launch("claimEightDots")
            XCTAssertTrue(visibleText("可应牌 · 8筒", in: app).waitForExistence(timeout: timeout))
            #if os(iOS)
            let frame = app.windows.firstMatch.frame
            XCTAssertGreaterThan(frame.width, frame.height)
            #endif
            for title in ["碰", "杠", "过"] {
                XCTAssertTrue(app.buttons[title].isHittable, "\(title) should be immediately available")
            }
            if choice == "碰" { attach("八筒可碰可杠", app) }
            press(app.buttons[choice])

            let discard = app.buttons["action.discard"]
            XCTAssertTrue(discard.waitForExistence(timeout: timeout))
            XCTAssertTrue(discard.isHittable)
            XCTAssertTrue(caption(app.buttons["table.seat.0"]).contains("11张手牌"))
            let wall = app.descendants(matching: .any).matching(identifier: "table.wall").firstMatch
            XCTAssertEqual(caption(wall), "牌墙剩余\(remaining)张")
            attach("八筒选\(choice)后", app)
            press(app.buttons["toolbar.log"])
            XCTAssertTrue(visibleText("对家打出 8筒", in: app).waitForExistence(timeout: timeout))
            XCTAssertTrue(visibleText(logEntry, in: app).exists)
            app.terminate()
        }
    }

    func testOpponentKongsPlayersFourWanAndDrawsReplacement() {
        #if os(iOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        let app = launch("opponentKongsFourWan")
        let fourWan = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND (label BEGINSWITH %@ OR title BEGINSWITH %@)",
            "hand.tile.", "4万", "4万")).firstMatch
        XCTAssertTrue(fourWan.waitForExistence(timeout: timeout))
        #if os(iOS)
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.width, window.height)
        #endif
        attach("四家各出十张后的牌桌", app)
        press(fourWan)
        press(fourWan)

        // After the exposed kong, the replacement and subsequent discard leave ten concealed tiles.
        let opponent = app.buttons["table.seat.1"]
        let discarded = NSPredicate { _, _ in self.caption(opponent).contains("10张手牌") }
        XCTAssertEqual(XCTWaiter.wait(for: [
            XCTNSPredicateExpectation(predicate: discarded, object: nil)
        ], timeout: timeout), .completed)
        press(opponent)
        XCTAssertTrue(visibleText("明杠", in: app).waitForExistence(timeout: timeout))
        let history = app.scrollViews.containing(.button, identifier: "seat.history.close").firstMatch
        let exposed = history.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR title == %@", "4万", "4万"))
        XCTAssertEqual(exposed.count, 4)
        attach("下家明杠四万后的座位明细", app)
        press(app.buttons["seat.history.close"])
        press(app.buttons["toolbar.log"])
        for entry in ["你打出 4万", "下家明杠 4万", "下家杠后补牌"] {
            XCTAssertTrue(visibleText(entry, in: app).waitForExistence(timeout: timeout), entry)
        }
        press(app.buttons["关闭"])
        let returned = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"),
                                                 object: app.buttons["toolbar.log"])
        XCTAssertEqual(XCTWaiter.wait(for: [returned], timeout: timeout), .completed)
    }

    func testFirstDiscardedChickenMarkedOnTableAndInHistory() {
        #if os(iOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        // The opposite player discarded the first bamboo chicken in slot 4 and another in slot 6.
        let app = launch("opponentWinsKongFourWan")
        let table = app.descendants(matching: .any).matching(identifier: "table.surface").firstMatch
        let charge = tiles(named: "1条，冲锋鸡", in: table)
        let ordinary = tiles(named: "1条，鸡牌", in: table)
        XCTAssertTrue(charge.firstMatch.waitForExistence(timeout: timeout))
        XCTAssertEqual(charge.count, 1)
        XCTAssertEqual(ordinary.count, 1)
        let markedFrame = charge.firstMatch.frame
        let laterFrame = ordinary.firstMatch.frame
        // North fills right to left, then wraps away from the centre on narrow screens.
        XCTAssertTrue(markedFrame.midY > laterFrame.midY + 1 ||
                      (abs(markedFrame.midY - laterFrame.midY) < 1 && markedFrame.midX > laterFrame.midX))
        attach("牌河中的冲锋鸡与后打的幺鸡", app)

        press(app.buttons["table.seat.2"])
        let history = app.scrollViews.containing(.button, identifier: "seat.history.close").firstMatch
        let historyCharge = tiles(named: "1条，冲锋鸡", in: history)
        let historyOrdinary = tiles(named: "1条，鸡牌", in: history)
        XCTAssertTrue(historyCharge.firstMatch.waitForExistence(timeout: timeout))
        XCTAssertEqual(historyCharge.count, 1)
        XCTAssertEqual(historyOrdinary.count, 1)
        XCTAssertLessThan(historyCharge.firstMatch.frame.midX, historyOrdinary.firstMatch.frame.midX)
        attach("座位明细中的冲锋鸡", app)
        press(app.buttons["seat.history.close"])
    }

    func testEachChickenKindHasItsOwnChargingMarker() {
        #if os(iOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        // You discard the first bamboo, then west discards the first eight dots.
        // North later discards another eight dots, which remains ordinary.
        let app = launch("opponentKongsFourWan")
        let table = app.descendants(matching: .any).matching(identifier: "table.surface").firstMatch
        let bamboo = tiles(named: "1条，冲锋鸡", in: table)
        let dots = tiles(named: "8筒，冲锋鸡", in: table)
        XCTAssertTrue(bamboo.firstMatch.waitForExistence(timeout: timeout))
        XCTAssertTrue(dots.firstMatch.waitForExistence(timeout: timeout))
        XCTAssertEqual(bamboo.count, 1)
        XCTAssertEqual(dots.count, 1)
        XCTAssertEqual(tiles(named: "8筒，鸡牌", in: table).count, 1)
        attach("幺鸡与乌骨鸡各自的冲锋标记", app)

        for (seat, name) in [(0, "1条，冲锋鸡"), (3, "8筒，冲锋鸡"), (2, "8筒，鸡牌")] {
            press(app.buttons["table.seat.\(seat)"])
            let history = app.scrollViews.containing(.button, identifier: "seat.history.close").firstMatch
            let chicken = tiles(named: name, in: history)
            XCTAssertTrue(chicken.firstMatch.waitForExistence(timeout: timeout))
            XCTAssertEqual(chicken.count, 1)
            attach("座位\(seat) · \(name)", app)
            press(app.buttons["seat.history.close"])
        }
    }

    func testOpenSeatChooseTileAndDiscard() {
        let app = launch()
        let seat = app.buttons["table.seat.0"]
        attach("牌桌", app)
        press(seat)
        XCTAssertTrue(visibleText("弃牌 · 0 张", in: app).waitForExistence(timeout: timeout))
        attach("座位明细", app)
        press(app.buttons["seat.history.close"])

        let tile = app.buttons["hand.tile.0"]
        press(tile)
        let discard = app.buttons["action.discard"]
        XCTAssertTrue(discard.waitForExistence(timeout: timeout))
        let action = caption(discard)
        XCTAssertTrue(action.contains("打出"), "Selected tile should replace the suggested discard: \(action)")
        let selectedCard = action.components(separatedBy: "·").last?.trimmingCharacters(in: .whitespaces) ?? ""
        XCTAssertFalse(selectedCard.isEmpty)
        attach("已选手牌", app)
        press(discard)
        press(app.buttons["toolbar.log"])
        XCTAssertTrue(visibleText("你打出 " + selectedCard, in: app).waitForExistence(timeout: timeout))
        attach("出牌记录", app)
        press(app.buttons["关闭"])
        XCTAssertTrue(seat.waitForExistence(timeout: timeout))
    }

    func testOneWanWildcardAppearsInHandRiversHistoryAndSettlement() {
        #if os(iOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        let app = launch("wildcardOneWan")
        let oneWan = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND (label BEGINSWITH %@ OR title BEGINSWITH %@)",
            "hand.tile.", "1万", "1万"))
        XCTAssertTrue(oneWan.firstMatch.waitForExistence(timeout: timeout))
        for tile in oneWan.allElementsBoundByIndex {
            XCTAssertTrue(caption(tile).contains("癞子"))
        }
        let table = app.descendants(matching: .any).matching(identifier: "table.surface").firstMatch
        XCTAssertEqual(wildcardTiles("1万", in: table).count, 3)
        XCTAssertEqual(wildcardTiles("2万", in: table).count, 0)
        attach("一万癞子在手牌和三侧牌河中的标记", app)

        for seat in 1...3 {
            press(app.buttons["table.seat.\(seat)"])
            let history = app.scrollViews.containing(.button, identifier: "seat.history.close").firstMatch
            XCTAssertTrue(wildcardTiles("1万", in: history).firstMatch.waitForExistence(timeout: timeout))
            XCTAssertEqual(wildcardTiles("1万", in: history).count, 1)
            if seat == 1 { attach("一万癞子的弃牌详情", app) }
            press(app.buttons["seat.history.close"])
        }

        press(app.buttons["action.hu"])
        XCTAssertTrue(visibleText("本局结算", in: app).waitForExistence(timeout: timeout))
        let revealedHands = visibleText("四家明牌", in: app)
        revealInSheet(revealedHands, in: app)
        let settlement = app.scrollViews.containing(.staticText, identifier: "四家明牌").firstMatch
        XCTAssertTrue(wildcardTiles("1万", in: settlement).firstMatch.waitForExistence(timeout: timeout))
        XCTAssertEqual(wildcardTiles("2万", in: settlement).count, 0)
        attach("结算明牌中的一万癞子", app)
        app.terminate()

        let disabled = launch("deal")
        XCTAssertTrue(disabled.buttons["hand.tile.0"].waitForExistence(timeout: timeout))
        let marked = disabled.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ OR title CONTAINS %@", "癞子", "癞子"))
        XCTAssertEqual(marked.count, 0, "A new hand with wildcards disabled must not retain any marker")
    }

    func testWildcardAndChargingChickenMarkersCoexist() {
        #if os(iOS)
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        #endif
        let app = launch("wildcardChicken")
        let table = app.descendants(matching: .any).matching(identifier: "table.surface").firstMatch
        let chargingWildcard = wildcardTiles("1条", in: table).matching(NSPredicate(
            format: "label CONTAINS %@ OR title CONTAINS %@", "冲锋鸡", "冲锋鸡"))
        XCTAssertTrue(chargingWildcard.firstMatch.waitForExistence(timeout: timeout))
        XCTAssertEqual(chargingWildcard.count, 1)
        XCTAssertEqual(wildcardTiles("8筒", in: table).count, 0)
        XCTAssertEqual(tiles(named: "8筒，冲锋鸡", in: table).count, 1)
        attach("癞子与冲锋鸡角标同时显示", app)
        press(app.buttons["table.seat.0"])
        let history = app.scrollViews.containing(.button, identifier: "seat.history.close").firstMatch
        let historyWildcard = wildcardTiles("1条", in: history).matching(NSPredicate(
            format: "label CONTAINS %@ OR title CONTAINS %@", "冲锋鸡", "冲锋鸡"))
        XCTAssertTrue(historyWildcard.firstMatch.waitForExistence(timeout: timeout))
        XCTAssertEqual(historyWildcard.count, 1)
        attach("弃牌详情中的癞子与冲锋鸡", app)
        press(app.buttons["seat.history.close"])
    }

    #if os(iOS)
    func testPushDiscardsAnUnselectedTile() {
        let app = launch("deal")
        let tile = app.buttons["hand.tile.2"]
        XCTAssertTrue(tile.waitForExistence(timeout: timeout))
        let card = caption(tile).components(separatedBy: "，")[0]
        XCTAssertFalse(card.isEmpty)
        let start = tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.12, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -tile.frame.height)))
        press(app.buttons["toolbar.log"])
        XCTAssertTrue(visibleText("你打出 " + card, in: app).waitForExistence(timeout: timeout))
        let discards = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "你打出 "))
        XCTAssertEqual(discards.count, 1)
    }

    func testShortAndSidewaysPushesCancelWithoutTapping() {
        let app = launch("deal")
        let tile = app.buttons["hand.tile.2"]
        let discard = app.buttons["action.discard"]
        XCTAssertTrue(tile.waitForExistence(timeout: timeout))
        let initialAction = caption(discard)
        let start = tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.12, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -tile.frame.height * 0.4)))
        XCTAssertEqual(caption(discard), initialAction, "A short drag must not become a tap")

        press(tile)
        let selectedAction = caption(discard)
        XCTAssertTrue(selectedAction.contains("打出"))
        let selectedStart = tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        selectedStart.press(forDuration: 0.12, thenDragTo: selectedStart.withOffset(
            CGVector(dx: tile.frame.width * 1.6, dy: -tile.frame.height)))
        XCTAssertEqual(caption(discard), selectedAction, "A diagonal release must keep the selection")
        press(app.buttons["toolbar.log"])
        XCTAssertFalse(visibleText("你打出 ", in: app).exists)
    }
    #endif

    func testRuleManualAndSavedToggle() {
        let app = launch()
        let settings = app.buttons["toolbar.settings"]
        press(settings)
        press(app.buttons["玩法手册"])
        XCTAssertTrue(visibleText("行牌与通行证", in: app).waitForExistence(timeout: timeout))
        attach("玩法手册", app)
        press(app.buttons["牌局设置"])

        let toggle = app.descendants(matching: .any).matching(identifier: "settings.chicken").firstMatch
        revealInSheet(toggle, in: app)
        let original = switchValue(toggle)
        XCTAssertNotNil(original, "The switch must expose its on/off value")
        press(toggle)
        let edited = switchValue(toggle)
        XCTAssertNotNil(edited)
        XCTAssertNotEqual(edited, original)
        attach("规则设置", app)
        press(app.buttons["保存设置"])
        press(settings)
        revealInSheet(toggle, in: app)
        XCTAssertEqual(switchValue(toggle), edited, "Saving should preserve the new setting when the sheet reopens")
        let cancel = app.buttons["取消"]
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: cancel)
        XCTAssertEqual(XCTWaiter.wait(for: [hittable], timeout: timeout), .completed,
                       "The sheet's fixed cancel button must be available without scrolling")
        press(cancel)
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: cancel)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: timeout), .completed)
        XCTAssertTrue(settings.isHittable)
    }

    func testAutoPlayAdvancesAndCanBePaused() {
        let app = launch()
        let auto = app.buttons["toolbar.auto"]
        press(auto)
        XCTAssertTrue(caption(auto).contains("暂停"))
        press(auto)
        XCTAssertTrue(caption(auto).contains("托管"))
        press(app.buttons["toolbar.log"])
        XCTAssertTrue(visibleText("你打出 ", in: app).waitForExistence(timeout: timeout),
                      "The automated player should have discarded on the human seat's behalf")
        press(app.buttons["关闭"])
        press(auto)
        press(app.buttons["toolbar.home"])
        press(app.buttons["home.enter"])
        XCTAssertTrue(auto.waitForExistence(timeout: timeout))
        XCTAssertTrue(caption(auto).contains("托管"), "Returning home must pause automatic play")
    }

    func testConfirmWinThenStartNextHand() {
        let app = launch("selfDraw")
        press(app.buttons["action.hu"])
        XCTAssertTrue(visibleText("本局结算", in: app).waitForExistence(timeout: timeout))
        XCTAssertTrue(visibleText("牌型与收款", in: app).waitForExistence(timeout: timeout))
        // The dealer opens with four sequences and a pair. Ping hu (5), heaven (50)
        // and one 1-tiao chicken (2) give 57 per opponent; no kong was declared.
        let expected = [("你", "+171"), ("下家", "-57"), ("对家", "-57"), ("上家", "-57")]
        for (seat, entry) in expected.enumerated() {
            let cell = app.descendants(matching: .any).matching(identifier: "score.net.\(seat)").firstMatch
            XCTAssertTrue(cell.exists, "Missing score for \(entry.0)")
            XCTAssertEqual(caption(cell), entry.0)
            XCTAssertEqual(cell.value as? String, entry.1)
        }
        for line in ["你 · 平胡", "收 171 分", "牌型每家 5 分 × 3 家", "每家加分  天胡 +50",
                     "牌型及额外 165  ·  豆 0  ·  鸡 6", "牌型付款  下家、对家、上家"] {
            XCTAssertTrue(visibleText(line, in: app).exists, "Missing settlement detail: \(line)")
        }
        attach("自摸结算", app)
        XCTAssertFalse(visibleText("按住暂隐结算", in: app).exists)
        let nextHand = app.buttons["再来一局"]
        let viewTable = app.buttons["查看牌桌"]
        let backToResult = app.buttons["返回结算"]
        let humanScore = app.descendants(matching: .any).matching(identifier: "score.net.0").firstMatch
        #if os(iOS)
        XCTAssertTrue(viewTable.waitForExistence(timeout: timeout))
        let gap = nextHand.frame.minX - viewTable.frame.maxX
        XCTAssertGreaterThan(gap, 20)
        let blank = viewTable.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: gap / 2, dy: 0))
        blank.press(forDuration: 0.85)
        XCTAssertEqual(humanScore.value as? String, "+171")
        #endif
        press(viewTable)
        XCTAssertTrue(backToResult.waitForExistence(timeout: timeout))
        let seat = app.buttons["table.seat.0"]
        XCTAssertTrue(caption(seat).contains("，171分，"))
        XCTAssertTrue((seat.value as? String)?.contains("庄家") == true)
        XCTAssertFalse((app.buttons["table.seat.1"].value as? String)?.contains("庄家") == true)
        attach("结算后查看牌桌", app)
        press(seat)
        XCTAssertTrue(visibleText("弃牌 · 0 张", in: app).waitForExistence(timeout: timeout))
        press(app.buttons["seat.history.close"])
        press(backToResult)
        XCTAssertTrue(humanScore.waitForExistence(timeout: timeout))
        XCTAssertEqual(humanScore.value as? String, "+171")
        #if os(iOS)
        // Dismissing the sheet by swiping is a second way to revisit the finished hand.
        let start = visibleText("本局结算", in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = start.withOffset(CGVector(dx: 0, dy: app.windows.firstMatch.frame.height * 0.58))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(backToResult.waitForExistence(timeout: timeout))
        XCTAssertTrue(caption(seat).contains("，171分，"))
        press(backToResult)
        XCTAssertTrue(humanScore.waitForExistence(timeout: timeout))
        XCTAssertEqual(humanScore.value as? String, "+171")
        #endif
        press(nextHand)
        let newDealer = app.buttons["table.seat.1"]
        XCTAssertTrue(newDealer.waitForExistence(timeout: timeout))
        XCTAssertTrue((newDealer.value as? String)?.contains("庄家") == true,
                      "Next hand should move the dealer to seat one: \(String(describing: newDealer.value))")
        XCTAssertFalse(visibleText("本局结算", in: app).exists)
        attach("下一局", app)
    }

    func testOpponentWinsOnKongOfPlayersFourWan() {
        let app = launch("opponentWinsKongFourWan")
        // Ten rounds of drawn-tile discards leave this four-wan in the original rack.
        let fourWan = app.buttons["hand.tile.1"]
        XCTAssertTrue(fourWan.waitForExistence(timeout: timeout))
        XCTAssertTrue(caption(fourWan).hasPrefix("4万"))
        press(fourWan)
        press(fourWan)

        XCTAssertTrue(visibleText("杠开", in: app).waitForExistence(timeout: timeout))
        let winner = app.descendants(matching: .any).matching(identifier: "score.net.1").firstMatch
        XCTAssertEqual(winner.value as? String, "+121")
        revealInSheet(visibleText("四家明牌", in: app), in: app)
        attach("四万明杠补牌胡后的四家明牌", app)
        press(app.buttons["查看牌桌"])
        press(app.buttons["返回结算"])
        XCTAssertTrue(winner.waitForExistence(timeout: timeout))
        XCTAssertEqual(winner.value as? String, "+121")
    }
}
