import AVFoundation
import CoreAudio

/// The microphone, and nothing else. AVAudioEngine joins it to the speakers as one device, and macOS once crashed Fen inside that while closing it.
/// Opening, closing and every bit of sound happen one after another on one queue, so nothing can arrive in the middle of closing, and the main thread never waits for the hardware.
final class Microphone: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    /// One plain channel, whatever the microphone has.
    static var format: [String: Any] { [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false] }
    typealias Heard = @Sendable (CMSampleBuffer, Double) -> Void
    private let line = DispatchQueue(label: "local.dot.microphone", qos: .userInitiated), lock = NSLock()
    private var wanted = 0                          // under `lock`: which opening counts. Closing makes the last one stale at once
    private var session: AVCaptureSession?, hears: Heard?, watching: [NSObjectProtocol] = [], unlisten: (() -> Void)? // only on `line`

    /// `lost`: the microphone went away, or another one was chosen. Both answers come on the main queue, and neither after a close.
    func open(_ hears: @escaping Heard, lost: @escaping @Sendable () -> Void, failed: @escaping @Sendable (String) -> Void) {
        let mine = lock.withLock { wanted += 1; return wanted }
        let tell: @Sendable (@escaping @Sendable () -> Void) -> Void = { [weak self] f in DispatchQueue.main.async { if self?.isWanted(mine) == true { f() } } }
        line.async { [self] in
            shut()
            guard isWanted(mine) else { return } // stopped before it even started
            guard let mic = AVCaptureDevice.default(for: .audio) else { return tell { failed("I can’t find a microphone") } }
            let s = AVCaptureSession(), out = AVCaptureAudioDataOutput()
            out.audioSettings = Self.format
            guard let input = try? AVCaptureDeviceInput(device: mic), s.canAddInput(input), s.canAddOutput(out) else { return tell { failed("The microphone didn’t start") } }
            s.addInput(input); s.addOutput(out)
            out.setSampleBufferDelegate(self, queue: line)
            self.hears = hears; session = s
            s.startRunning()
            guard s.isRunning else { shut(); return tell { failed("The microphone didn’t start") } }
            guard isWanted(mine) else { return shut() }
            let gone: @Sendable () -> Void = { tell(lost) }
            watching = [(AVCaptureDevice.wasDisconnectedNotification, mic), (AVCaptureSession.runtimeErrorNotification, s)].map { NotificationCenter.default.addObserver(forName: $0, object: $1, queue: nil) { _ in gone() } }
            // Headphones with a microphone put in: carry on with those.
            var which = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            let block: AudioObjectPropertyListenerBlock = { _, _ in gone() }
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &which, .main, block)
            unlisten = { AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &which, .main, block) }
        }
    }
    func close() {
        lock.withLock { wanted += 1 }
        line.async { [self] in shut() }
    }
    private func isWanted(_ n: Int) -> Bool { lock.withLock { wanted == n } }
    /// Stops the sound first, then lets go of who was listening.
    private func shut() {
        watching.forEach(NotificationCenter.default.removeObserver); watching = []
        unlisten?(); unlisten = nil
        session?.stopRunning()
        session?.outputs.forEach { ($0 as? AVCaptureAudioDataOutput)?.setSampleBufferDelegate(nil, queue: nil) }
        session = nil; hears = nil
    }
    func captureOutput(_ output: AVCaptureOutput, didOutput sound: CMSampleBuffer, from connection: AVCaptureConnection) { hears?(sound, Self.level(sound)) }
    /// How loud, as the root of the mean square.
    static func level(_ sound: CMSampleBuffer) -> Double {
        guard let data = CMSampleBufferGetDataBuffer(sound) else { return 0 }
        var length = 0, bytes: UnsafeMutablePointer<CChar>?
        guard CMBlockBufferGetDataPointer(data, atOffset: 0, lengthAtOffsetOut: &length, totalLengthOut: nil, dataPointerOut: &bytes) == noErr, let bytes, length >= 4 else { return 0 }
        let n = length / 4
        return bytes.withMemoryRebound(to: Float.self, capacity: n) { s in var sum: Float = 0; for i in 0..<n { sum += s[i] * s[i] }; return Double((sum / Float(n)).squareRoot()) }
    }
}
