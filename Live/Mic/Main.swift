import AppKit
import AVFoundation
import Speech

/// Fen's real microphone code, opened and closed over and over at random moments, with Fen's own little sounds (silent) playing across it. What it hears is counted and thrown away.
///   mic-test <times> <seconds for each long listen> [recording.wav]
@main struct MicTest {
    @MainActor static func pump(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    @MainActor static func main() async {
        setvbuf(stdout, nil, _IONBF, 0)
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { print("SKIPPED: the microphone isn't allowed for the program running this. It was not asked for."); exit(77) }
        let a = CommandLine.arguments, times = Int(a.dropFirst().first ?? "") ?? 300, long = Double(a.dropFirst(2).first ?? "") ?? 20
        final class Count: @unchecked Sendable { let lock = NSLock(); var heard = 0, late = 0, open = false, loud = 0.0, failed: [String] = [] }
        let c = Count(), mic = Microphone(), sounds: [Sound] = [.listen, .rest], play = sounds.map { s in let n = NSSound(data: s.wav)!; n.volume = 0; return n }
        var worst = 0.0, silent = 0
        @MainActor func open() { let t = Date(); mic.open({ _, l in c.lock.withLock { c.heard += 1; c.loud = max(c.loud, l) } }, lost: {}, failed: { m in c.lock.withLock { c.failed.append(m) } }); worst = max(worst, Date().timeIntervalSince(t)) }
        @MainActor func close() { let t = Date(); mic.close(); worst = max(worst, Date().timeIntervalSince(t)) }
        for i in 1...times {
            play[0].stop(); play[0].play(); open(); await pump(Double.random(in: 0...1) < 0.4 ? .random(in: 0...0.03) : .random(in: 0...0.6))
            play[1].stop(); play[1].play(); close(); if Bool.random() { await pump(.random(in: 0...0.08)) } // sometimes straight into the next one
            if i % 50 == 0 { print(i, terminator: " ") }
        }
        await pump(1); let before = c.lock.withLock { c.heard }; await pump(1); let after = c.lock.withLock { c.heard }
        print("\n\(times) short ones: sound arrived \(before) times, \(after - before) after the last close, failures \(c.failed), longest the main thread waited \(String(format: "%.1f", worst * 1000)) ms")
        if long > 0 { for _ in 0..<5 { let n = c.lock.withLock { c.heard }; play[0].play(); open(); await pump(long); let got = c.lock.withLock { c.heard } - n; if got == 0 { silent += 1 }; play[1].stop(); play[1].play(); close(); await pump(0.3) }; print("5 long ones of \(Int(long)) s: \(silent) without sound") }
        var ok = after == before && silent == 0 && c.failed.isEmpty && before > 0
        // The same kind of sound, from a recording, has to be understood.
        if let file = a.dropFirst(3).first, SFSpeechRecognizer.authorizationStatus() == .authorized, let rec = SFSpeechRecognizer(locale: .init(identifier: "en-US")), rec.supportsOnDeviceRecognition {
            let asset = AVURLAsset(url: URL(filePath: file)), reader = try! AVAssetReader(asset: asset), out = AVAssetReaderTrackOutput(track: try! await asset.loadTracks(withMediaType: .audio)[0], outputSettings: Microphone.format)
            reader.add(out); reader.startReading(); let q = SFSpeechAudioBufferRecognitionRequest(); q.requiresOnDeviceRecognition = true
            while let b = out.copyNextSampleBuffer() { q.appendAudioSampleBuffer(b) }; q.endAudio()
            var words = ""; var done = false; let t = rec.recognitionTask(with: q) { r, e in DispatchQueue.main.async { if let r { words = r.bestTranscription.formattedString }; if e != nil || r?.isFinal == true { done = true } } }
            for _ in 0..<100 where !done { await pump(0.1) }; t.cancel(); print("understood: “\(words)”"); ok = ok && words.lowercased().contains("scroll down")
        } else { print("speech from a recording: not tried (\(SFSpeechRecognizer.authorizationStatus().rawValue))") }
        print(ok ? "Passed" : "FAILED"); exit(ok ? 0 : 1)
    }
}
