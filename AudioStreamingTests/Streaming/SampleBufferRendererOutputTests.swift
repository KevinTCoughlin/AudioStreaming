import AVFoundation
import XCTest
@testable import AudioStreaming

/// Plays a local file through `.sampleBufferRenderer` on the default output device.
final class SampleBufferRendererOutputTests: XCTestCase {
    private final class Recorder: AudioPlayerDelegate {
        var startedAt: Date?
        var finishedAt: Date?
        var errors = [AudioPlayerError]()

        func audioPlayerDidStartPlaying(player _: AudioPlayer, with _: AudioEntryId) {
            if startedAt == nil { startedAt = Date() }
        }

        func audioPlayerDidFinishBuffering(player _: AudioPlayer, with _: AudioEntryId) {}
        func audioPlayerStateChanged(player _: AudioPlayer, with _: AudioPlayerState, previous _: AudioPlayerState) {}
        func audioPlayerDidFinishPlaying(player _: AudioPlayer, entryId _: AudioEntryId,
                                         stopReason _: AudioPlayerStopReason, progress _: Double, duration _: Double)
        {
            finishedAt = Date()
        }

        func audioPlayerUnexpectedError(player _: AudioPlayer, error: AudioPlayerError) { errors.append(error) }
        func audioPlayerDidCancel(player _: AudioPlayer, queuedItems _: [AudioEntryId]) {}
        func audioPlayerDidReadMetadata(player _: AudioPlayer, metadata _: [String: String]) {}
    }

    private func makeToneFile(seconds: Double) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("renderer-output-\(UUID().uuidString).wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
        ])
        let frames = AVAudioFrameCount(44100 * seconds)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for channel in 0 ..< 2 {
            let samples = buffer.floatChannelData![channel]
            for frame in 0 ..< Int(frames) {
                samples[frame] = 0.01 * sin(Float(frame) * 2 * .pi * 440 / 44100)
            }
        }
        try file.write(from: buffer)
        return url
    }

    private func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return condition()
    }

    func testPlaysToTheEndWithProgressAndFinishMatchingWhatIsHeard() throws {
        let seconds = 3.0
        let url = try makeToneFile(seconds: seconds)
        defer { try? FileManager.default.removeItem(at: url) }
        let configuration = AudioPlayerConfiguration(outputMode: .sampleBufferRenderer(maxBufferedSeconds: 2))
        let player = AudioPlayer(configuration: configuration)
        let recorder = Recorder()
        player.delegate = recorder
        defer { player.stop() }

        player.play(url: url)
        XCTAssertTrue(waitUntil(timeout: 5) { recorder.startedAt != nil })
        let started = try XCTUnwrap(recorder.startedAt)

        // The renderer is fed up to 2 s ahead; progress must follow what is heard, not what is rendered.
        _ = waitUntil(timeout: 1) { false }
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertGreaterThan(player.progress, 0.2, "progress does not advance")
        XCTAssertLessThan(player.progress, elapsed + 0.5, "progress \(player.progress) runs ahead of \(elapsed) s heard")

        // The engine finishes rendering about 2 s early; the finish callback waits until it is heard.
        XCTAssertTrue(waitUntil(timeout: seconds + 4) { recorder.finishedAt != nil })
        let finishedAfter = try XCTUnwrap(recorder.finishedAt).timeIntervalSince(started)
        XCTAssertGreaterThan(finishedAfter, seconds - 0.5, "finish reported \(finishedAfter) s after start")
        XCTAssertTrue(recorder.errors.isEmpty, "\(recorder.errors)")
    }
}
