import AVFAudio
import Foundation
import SFBAudioEngine
import Testing
@testable import InkcratePlayback

struct FormatPlaybackTests {
    @Test(arguments: [
        "tone.mp3", "tone.m4a", "tone.aac", "tone.alac", "tone.flac", "tone.wav", "tone.aiff", "tone.aif",
    ])
    func decodesMustFormat(_ name: String) throws {
        let url = try fixture(name)
        let frames = try decodeFrameCount(url)
        #expect(frames > 8_000)
        #expect(frames < 200_000)
    }

    @Test(arguments: [
        "tone.mp3", "tone.m4a", "tone.aac", "tone.alac", "tone.flac", "tone.wav", "tone.aiff", "tone.aif",
    ])
    func playsMustFormat(_ name: String) async throws {
        let url = try fixture(name)
        let engine = await MainActor.run { SFBAudioPlayerEngine() }
        let started = await MainActor.run { PlayProbe(engine: engine) }
        try await MainActor.run { try engine.play(url: url) }
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            let done = await started.didStart
            let failed = await started.failed
            if done || failed != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let failure = await started.failed
        #expect(failure == nil)
        #expect(await started.didStart)
        await MainActor.run { engine.stop() }
    }

    @Test func gaplessEnqueueKeepsPlaybackRunning() async throws {
        let first = try fixture("gap-a.wav")
        let second = try fixture("gap-b.wav")
        let engine = await MainActor.run { SFBAudioPlayerEngine() }

        let transition = await MainActor.run { GaplessProbe(engine: engine) }
        try await MainActor.run {
            try engine.play(url: first)
            try engine.enqueue(url: second)
        }

        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if await transition.finished { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let report = await transition.report()
        #expect(report.playedSecond)
        #expect(!report.stoppedBeforeSecond)
        #expect(report.failures.isEmpty)
        await MainActor.run { engine.stop() }
    }

    private func decodeFrameCount(_ url: URL) throws -> AVAudioFramePosition {
        let decoder: AudioDecoder
        if url.pathExtension.lowercased() == "aac" || url.pathExtension.lowercased() == "alac" {
            decoder = try AudioDecoder(url: url, decoderName: .coreAudio)
        } else {
            decoder = try AudioDecoder(url: url)
        }
        try decoder.open()
        defer { try? decoder.close() }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: decoder.processingFormat, frameCapacity: 4_096) else {
            throw ProbeError.buffer
        }
        var total: AVAudioFramePosition = 0
        while true {
            try decoder.decode(into: buffer, length: 4_096)
            if buffer.frameLength == 0 { break }
            total += AVAudioFramePosition(buffer.frameLength)
        }
        return total
    }

    private func fixture(_ name: String) throws -> URL {
        let url = Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")
            ?? Bundle.module.url(forResource: name, withExtension: nil)
        guard let url else { throw ProbeError.missing(name) }
        return url
    }
}

private enum ProbeError: Error {
    case buffer
    case missing(String)
}

@MainActor
private final class PlayProbe {
    private(set) var didStart = false
    private(set) var failed: String?

    init(engine: SFBAudioPlayerEngine) {
        engine.onEvent = { [weak self] event in
            switch event {
            case .started:
                self?.didStart = true
            case .failed(let message):
                self?.failed = message
            default:
                break
            }
        }
    }
}

@MainActor
private final class GaplessProbe {
    private(set) var playedSecond = false
    private(set) var stoppedBeforeSecond = false
    private(set) var failures: [String] = []
    private var sawFirst = false

    init(engine: SFBAudioPlayerEngine) {
        engine.onEvent = { [weak self] event in
            self?.handle(event)
        }
    }

    var finished: Bool { playedSecond || !failures.isEmpty }

    func report() -> (playedSecond: Bool, stoppedBeforeSecond: Bool, failures: [String]) {
        (playedSecond, stoppedBeforeSecond, failures)
    }

    private func handle(_ event: PlaybackEvent) {
        switch event {
        case .started(let url):
            let name = url?.lastPathComponent ?? ""
            if name.contains("gap-a") {
                sawFirst = true
            } else if name.contains("gap-b"), sawFirst {
                playedSecond = true
            }
        case .stateChanged(let playing):
            if sawFirst, !playing, !playedSecond {
                stoppedBeforeSecond = true
            }
        case .failed(let message):
            failures.append(message)
        case .decodingCompleted:
            break
        }
    }
}
