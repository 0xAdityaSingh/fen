// Renders film.html frame by frame with macOS alone: WebKit draws, Metal draws the characters, AVFoundation encodes.
//   film stills out/ 1.2 3.4 …     film video out.mp4 [sound.wav] [fps] [width] [megabits]     film events out.json
import AppKit
import AVFoundation
import SwiftUI
import WebKit

final class Files: NSObject, WKURLSchemeHandler {
    let root: URL
    init(_ r: URL) { root = r }
    func webView(_ v: WKWebView, start task: WKURLSchemeTask) { MainActor.assumeIsolated {
        let url = task.request.url!, c = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        var data = Data(), type = "text/html"
        if url.path == "/face" {
            var q: [String: Double] = [:], who = "fen"
            for i in c.queryItems ?? [] { if i.name == "who" { who = i.value! } else { q[i.name] = Double(i.value!) } }
            let f = Face(open: q["open"] ?? 1, gaze: .init(width: q["gx"] ?? 0, height: q["gy"] ?? 0), joy: q["joy"] ?? 0, asleep: q["asleep"] ?? 0, brow: q["brow"] ?? 0, sway: q["sway"] ?? 0)
            data = NSBitmapImageRep(cgImage: Studio.shared!.photograph(Look(character: .init(rawValue: who)!), f, pixels: Int(q["px"]!))!).tiffRepresentation!; type = "image/tiff"
        } else {
            data = (try? Data(contentsOf: root.appendingPathComponent(url.path))) ?? Data()
            if url.pathExtension == "ttf" { type = "font/ttf" }
        }
        task.didReceive(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": type, "Access-Control-Allow-Origin": "*"])!)
        task.didReceive(data); task.didFinish()
    } }
    func webView(_ v: WKWebView, stop task: WKURLSchemeTask) {}
}

@main struct Film {
    @MainActor static func main() {
        let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
        Task { @MainActor in do { try await go() } catch { print("FAILED", error); exit(1) }; exit(0) }
        app.run()
    }
    @MainActor static func go() async throws {
        let a = CommandLine.arguments, here = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let conf = WKWebViewConfiguration(); conf.setURLSchemeHandler(Files(here), forURLScheme: "fen")
        let v = WKWebView(frame: .init(x: 0, y: 0, width: 1920, height: 1080), configuration: conf)
        let win = NSWindow(contentRect: v.frame, styleMask: .borderless, backing: .buffered, defer: false); win.contentView = v
        v.load(URLRequest(url: URL(string: "fen://film/" + (ProcessInfo.processInfo.environment["PAGE"] ?? "film.html"))!))
        while (try? await v.evaluateJavaScript("window.READY===true")) as? Bool != true { try await Task.sleep(for: .milliseconds(100)) }
        func frame(_ t: Double) async throws -> CGImage {
            _ = try await v.callAsyncJavaScript("await window.renderAt(t); return 1", arguments: ["t": t], contentWorld: .page)
            let c = WKSnapshotConfiguration(); c.rect = v.bounds
            return try await v.takeSnapshot(configuration: c).cgImage(forProposedRect: nil, context: nil, hints: nil)!
        }
        switch a[1] {
        case "events": try (try await v.evaluateJavaScript("JSON.stringify(window.EVENTS)") as! String).write(toFile: a[2], atomically: true, encoding: .utf8)
        case "stills":
            for s in a.dropFirst(3) {
                let i = try await frame(Double(s)!), small = CGContext(data: nil, width: 960, height: 540, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
                small.interpolationQuality = .high
                small.draw(i, in: .init(x: 0, y: 0, width: 960, height: 540))
                try NSBitmapImageRep(cgImage: small.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(a[2])/\(String(format: "%05.2f", Double(s)!)).png"))
            }
        default:
            let out = URL(fileURLWithPath: a[2]), fps = a.count > 4 ? Int32(a[4])! : 60, wide = a.count > 5 ? Int(a[5])! : 3840, tall = wide * 9 / 16, rate = (a.count > 6 ? Int(a[6])! : 45) * 1_000_000, total = try await v.evaluateJavaScript("window.TOTAL") as! Double
            let w = try AVAssetWriter(outputURL: out, fileType: .mp4); w.shouldOptimizeForNetworkUse = true
            let vi = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: wide, AVVideoHeightKey: tall,
                AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
                AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: rate, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel, AVVideoExpectedSourceFrameRateKey: fps]])
            let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vi, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: wide, kCVPixelBufferHeightKey as String: tall, kCVPixelBufferCGBitmapContextCompatibilityKey as String: true])
            w.add(vi)
            var ai: AVAssetWriterInput?, reader: AVAssetReader?, track: AVAssetReaderTrackOutput?
            if a.count > 3, a[3] != "-" {
                let s = AVURLAsset(url: URL(fileURLWithPath: a[3])); reader = try AVAssetReader(asset: s)
                track = AVAssetReaderTrackOutput(track: try await s.loadTracks(withMediaType: .audio)[0], outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM])
                reader!.add(track!); ai = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]); w.add(ai!)
            }
            guard w.startWriting() else { throw w.error! }
            w.startSession(atSourceTime: .zero); reader?.startReading()
            var sound = ai != nil
            func feed() { while sound, ai!.isReadyForMoreMediaData { if let b = track!.copyNextSampleBuffer() { ai!.append(b) } else { ai!.markAsFinished(); sound = false } } }
            let n = Int((total * Double(fps)).rounded()), space = CGColorSpace(name: CGColorSpace.sRGB)!, began = Date()
            for i in 0..<n {
                let image = try await frame(Double(i) / Double(fps))
                while !vi.isReadyForMoreMediaData { feed(); try await Task.sleep(for: .milliseconds(3)) }
                feed()
                try autoreleasepool {
                    var pb: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, ad.pixelBufferPool!, &pb); CVPixelBufferLockBaseAddress(pb!, [])
                    CGContext(data: CVPixelBufferGetBaseAddress(pb!), width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb!), space: space, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!.draw(image, in: .init(x: 0, y: 0, width: wide, height: tall))
                    CVPixelBufferUnlockBaseAddress(pb!, [])
                    guard ad.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps)) else { throw w.error! }
                }
                if i % 120 == 0 { print("\(i)/\(n)  \(Int(-began.timeIntervalSinceNow))s"); fflush(stdout) }
            }
            vi.markAsFinished(); while sound { feed(); try await Task.sleep(for: .milliseconds(5)) }
            await w.finishWriting(); guard w.status == .completed else { throw w.error! }
            print("done", out.path)
        }
    }
}
