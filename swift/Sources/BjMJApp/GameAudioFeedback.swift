import AVFoundation
import BjMJCore
import Foundation

enum GameSoundCue: String, CaseIterable {
    case deal
    case select
    case draw
    case discard
    case claim
    case gang
    case ready
    case pass
    case win
    case drawGame
    case warning
    case tap

    var recordingNames: [String] {
        switch self {
        case .deal, .select, .draw, .claim, .gang, .win: [rawValue]
        case .discard: ["discard1", "discard2", "discard3", "discard4"]
        case .ready, .pass, .drawGame, .warning, .tap: []
        }
    }

    var frequencies: [Double] {
        switch self {
        case .deal: [440, 550, 660]
        case .select: [880]
        case .draw: [660]
        case .discard: [480, 360]
        case .claim: [620, 820]
        case .gang: [440, 590, 760]
        case .ready: [660, 880]
        case .pass: [390]
        case .win: [523, 659, 784, 1047]
        case .drawGame: [440, 330]
        case .warning: [300, 220]
        case .tap: [740]
        }
    }
}

enum TableVoiceCall: String, CaseIterable {
    case peng, gang, baoting, hu, zimo

    var cue: GameSoundCue {
        switch self {
        case .peng: .claim
        case .gang: .gang
        case .baoting: .ready
        case .hu, .zimo: .win
        }
    }
}

enum TableSoundEvent: Equatable {
    case effect(GameSoundCue)
    case discard(tile: Int, seat: Int)
    case call(TableVoiceCall, seat: Int)

    var cue: GameSoundCue {
        switch self {
        case .effect(let cue): cue
        case .discard: .discard
        case .call(let call, _): call.cue
        }
    }

    var voiceResource: String? {
        let seat: Int
        let clip: String
        switch self {
        case .effect: return nil
        case .discard(let tile, let player):
            guard let suit = Card.suit(of: tile) else { return nil }
            let suitName: String
            switch suit {
            case .wan: suitName = "wan"
            case .tong: suitName = "tong"
            case .tiao: suitName = "tiao"
            }
            seat = player
            clip = "\(suitName)-\(Card.rank(of: tile))"
        case .call(let call, let player):
            seat = player
            clip = call.rawValue
        }
        switch seat {
        case 0, 2: return "voice-woman-\(clip)"
        case 1, 3: return "voice-man-\(clip)"
        default: return nil
        }
    }
}

/// A single sync can advance several computer turns. Preserve their order, with
/// every announced discard retained until it plays or the player leaves the round.
struct TableSoundQueue {
    static let routineSoundLimit = 16
    private(set) var events: [TableSoundEvent] = []

    mutating func append(_ newEvents: [TableSoundEvent]) {
        for event in newEvents {
            events.append(event)
            if events.count > Self.routineSoundLimit,
               let oldestDraw = events.firstIndex(of: .effect(.draw)) {
                events.remove(at: oldestDraw)
            }
        }
    }

    mutating func takeFirst() -> TableSoundEvent? {
        events.isEmpty ? nil : events.removeFirst()
    }

    func spacing(after cue: GameSoundCue) -> TimeInterval {
        let milliseconds: Int
        switch cue {
        case .deal: milliseconds = 320
        case .gang, .win: milliseconds = 220
        case .claim, .ready: milliseconds = 155
        default: milliseconds = 105
        }
        // Under normal play let the distinct impacts breathe. A batch of fast
        // AI moves gets tighter spacing while each recording finishes naturally.
        return Double(min(milliseconds, 750 / (events.count + 1))) / 1000
    }
}

@MainActor
final class GameAudioFeedback {
    static let shared = GameAudioFeedback()

    private var players: [String: [AVAudioPlayer]] = [:]
    private var tablePlayers: [AVAudioPlayer] = []
    private var voicePlayer: AVAudioPlayer?
    private var pendingEvents = TableSoundQueue()
    private var nextEvent: Task<Void, Never>?
    private var discardVariant = 0
    private var warmedRecordings = false

    func play(_ cue: GameSoundCue) {
        _ = start(cue)
    }

    func playEvents(_ events: [TableSoundEvent]) {
        guard !events.isEmpty else { return }
        if !warmedRecordings {
            configureSession()
            for cue in GameSoundCue.allCases {
                for name in cue.recordingNames {
                    guard players[name] == nil, let url = GameAudioAssets.url(for: name),
                          let player = try? AVAudioPlayer(contentsOf: url) else { continue }
                    player.prepareToPlay()
                    players[name] = [player]
                }
            }
            warmedRecordings = true
        }
        pendingEvents.append(events)
        if nextEvent == nil { playNextEvent() }
    }

    func resetEvents() {
        nextEvent?.cancel()
        nextEvent = nil
        pendingEvents = TableSoundQueue()
        voicePlayer?.stop()
        voicePlayer = nil
        for player in tablePlayers { player.stop() }
        tablePlayers.removeAll()
    }

    private func playNextEvent() {
        if let voice = voicePlayer, voice.isPlaying {
            // Audio-device start latency can outlast the nominal clip duration.
            scheduleNextEvent(after: max(0.02, voice.duration - voice.currentTime))
            return
        }
        guard let event = pendingEvents.takeFirst() else {
            nextEvent = nil
            return
        }
        tablePlayers.removeAll { !$0.isPlaying }
        let voice = event.voiceResource
        if let player = start(event.cue, accompanyingVoice: voice != nil) { tablePlayers.append(player) }
        let voiceDuration = voice.map(playVoice) ?? 0
        // Finish the announcement before starting the next seat's action.
        let interval = max(pendingEvents.spacing(after: event.cue), voiceDuration)
        scheduleNextEvent(after: interval)
    }

    private func scheduleNextEvent(after interval: TimeInterval) {
        nextEvent = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.playNextEvent()
        }
    }

    private func playVoice(_ name: String) -> TimeInterval {
        guard let url = GameAudioAssets.url(for: name) else {
            NSLog("Missing mahjong tile callout: %@", name)
            return 0
        }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            guard player.play() else {
                NSLog("Unable to start mahjong tile callout: %@", name)
                return 0
            }
            voicePlayer = player
            return player.duration
        } catch {
            NSLog("Unable to load mahjong tile callout %@: %@", name, error.localizedDescription)
            return 0
        }
    }

    private func start(_ cue: GameSoundCue, accompanyingVoice: Bool = false) -> AVAudioPlayer? {
        let names = cue.recordingNames
        let name: String?
        if cue == .discard {
            name = names[discardVariant]
            discardVariant = (discardVariant + 1) % names.count
        } else {
            name = names.first
        }
        let key = name ?? cue.rawValue
        do {
            configureSession()
            let player: AVAudioPlayer
            if let idle = players[key]?.first(where: { !$0.isPlaying }) {
                player = idle
            } else {
                if let name, let url = GameAudioAssets.url(for: name) {
                    player = try AVAudioPlayer(contentsOf: url)
                } else {
                    player = try AVAudioPlayer(data: makeWave(frequencies: cue.frequencies))
                }
                players[key, default: []].append(player)
            }
            // Keep the physical tile sound below the spoken call.
            let volume: Float = name == nil ? 0.45 : 0.85
            player.volume = accompanyingVoice ? min(volume, 0.48) : volume
            player.currentTime = 0
            guard player.play() else {
                NSLog("Unable to start mahjong sound cue: %@", cue.rawValue)
                return nil
            }
            return player
        } catch {
            NSLog("Unable to create mahjong sound cue %@: %@", cue.rawValue, error.localizedDescription)
            return nil
        }
    }

    private func configureSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        if session.category != .ambient {
            do {
                try session.setCategory(.ambient)
            } catch {
                NSLog("Unable to configure mahjong sound session: %@", error.localizedDescription)
            }
        }
        #endif
    }

    private func makeWave(frequencies: [Double]) -> Data {
        let sampleRate: UInt32 = 24_000
        let framesPerNote = Int(sampleRate) * 65 / 1_000
        let gapFrames = Int(sampleRate) * 15 / 1_000
        var samples: [Int16] = []
        samples.reserveCapacity(frequencies.count * (framesPerNote + gapFrames))

        for frequency in frequencies {
            for frame in 0..<framesPerNote {
                let progress = Double(frame) / Double(framesPerNote)
                let attack = min(1, Double(frame) / 120)
                let release = min(1, Double(framesPerNote - frame) / 240)
                let envelope = attack * release * exp(-2.2 * progress)
                let wave = sin(2 * Double.pi * frequency * Double(frame) / Double(sampleRate))
                samples.append(Int16(wave * envelope * 8_000))
            }
            samples.append(contentsOf: repeatElement(0, count: gapFrames))
        }

        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        appendLittleEndian(UInt32(36 + samples.count * MemoryLayout<Int16>.size), to: &data)
        data.append(contentsOf: "WAVEfmt ".utf8)
        appendLittleEndian(UInt32(16), to: &data)
        appendLittleEndian(UInt16(1), to: &data)
        appendLittleEndian(UInt16(1), to: &data)
        appendLittleEndian(sampleRate, to: &data)
        appendLittleEndian(sampleRate * UInt32(MemoryLayout<Int16>.size), to: &data)
        appendLittleEndian(UInt16(MemoryLayout<Int16>.size), to: &data)
        appendLittleEndian(UInt16(16), to: &data)
        data.append(contentsOf: "data".utf8)
        appendLittleEndian(UInt32(samples.count * MemoryLayout<Int16>.size), to: &data)
        for sample in samples {
            appendLittleEndian(UInt16(bitPattern: sample), to: &data)
        }
        return data
    }

    private func appendLittleEndian<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        var value = value.littleEndian
        withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
    }
}
