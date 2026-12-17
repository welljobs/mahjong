import AVFoundation
import XCTest
@testable import BjMJApp

final class GameAudioFeedbackTests: XCTestCase {
    func testBundledTableCuesDecodeAndHaveDistinctDiscardVariants() throws {
        let expected: [GameSoundCue: [String]] = [
            .deal: ["deal"], .draw: ["draw"], .select: ["select"],
            .discard: ["discard1", "discard2", "discard3", "discard4"],
            .claim: ["claim"], .gang: ["gang"], .win: ["win"],
        ]
        var recordings = Set<Data>()
        for (cue, names) in expected {
            XCTAssertEqual(cue.recordingNames, names)
            for name in names {
                let url = try XCTUnwrap(GameAudioAssets.url(for: name), name)
                XCTAssertTrue(recordings.insert(try Data(contentsOf: url)).inserted, name)
                let player = try AVAudioPlayer(contentsOf: url)
                XCTAssertGreaterThan(player.duration, 0.1, name)
                XCTAssertLessThan(player.duration, 1.0, name)
            }
        }
    }

    func testEveryTileAndCallHasADecodableGuizhouVoiceForItsSeat() throws {
        let suits = ["wan", "tong", "tiao"]
        let calls: [(TableVoiceCall, GameSoundCue, String)] = [
            (.peng, .claim, "peng"), (.gang, .gang, "gang"), (.hu, .win, "hu"),
            (.zimo, .win, "zimo"), (.baoting, .ready, "baoting"),
        ]
        var resources = Set<String>()
        for (seat, voice) in ["woman", "man", "woman", "man"].enumerated() {
            for tile in 1...27 {
                let event = TableSoundEvent.discard(tile: tile, seat: seat)
                let name = "voice-\(voice)-\(suits[(tile - 1) / 9])-\((tile - 1) % 9 + 1)"
                XCTAssertEqual(event.voiceResource, name)
                XCTAssertEqual(event.cue, .discard)
                resources.insert(name)
            }
            for (action, cue, suffix) in calls {
                let event = TableSoundEvent.call(action, seat: seat)
                let name = "voice-\(voice)-\(suffix)"
                XCTAssertEqual(event.voiceResource, name)
                XCTAssertEqual(event.cue, cue)
                resources.insert(name)
            }
        }
        XCTAssertEqual(resources.count, 64)
        for name in resources.sorted() {
            let url = try XCTUnwrap(GameAudioAssets.url(for: name), name)
            let audio = try AVAudioFile(forReading: url)
            XCTAssertGreaterThan(audio.length, 0, name)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: audio.processingFormat,
                                                        frameCapacity: AVAudioFrameCount(audio.length)))
            try audio.read(into: buffer)
            let samples = try XCTUnwrap(buffer.floatChannelData?[0], name)
            XCTAssertTrue((0..<Int(buffer.frameLength)).contains { abs(samples[$0]) > 0.01 }, name)
        }
        for invalidTile in [-1, 0, 28] {
            XCTAssertNil(TableSoundEvent.discard(tile: invalidTile, seat: 0).voiceResource)
        }
        for invalidSeat in [-1, 4] {
            XCTAssertNil(TableSoundEvent.discard(tile: 8, seat: invalidSeat).voiceResource)
            XCTAssertNil(TableSoundEvent.call(.peng, seat: invalidSeat).voiceResource)
        }
        for cue in GameSoundCue.allCases {
            XCTAssertNil(TableSoundEvent.effect(cue).voiceResource)
        }
    }

    func testCompleteBatchesPlayInOrderAcrossSyncs() {
        var queue = TableSoundQueue()
        queue.append([.effect(.deal), .discard(tile: 8, seat: 0)])
        XCTAssertEqual(queue.takeFirst(), .effect(.deal))
        queue.append([.call(.gang, seat: 2), .effect(.draw), .discard(tile: 17, seat: 2), .call(.hu, seat: 3)])
        XCTAssertEqual(queue.events, [.discard(tile: 8, seat: 0), .call(.gang, seat: 2), .effect(.draw),
                                      .discard(tile: 17, seat: 2), .call(.hu, seat: 3)])
    }

    func testFastBurstsPreserveAllDiscardAnnouncementsIncludingRepeats() {
        var queue = TableSoundQueue()
        var expected = [TableSoundEvent.effect(.claim)]
        queue.append(expected)
        for turn in 0..<(TableSoundQueue.routineSoundLimit + 5) {
            let tile = [8, 8, 17, 26][turn % 4]
            expected.append(.discard(tile: tile, seat: turn % 4))
            queue.append([.effect(.draw), .discard(tile: tile, seat: turn % 4)])
        }
        expected.append(.call(.hu, seat: 3))
        queue.append([.call(.hu, seat: 3)])
        XCTAssertEqual(queue.events, expected)
    }
}
