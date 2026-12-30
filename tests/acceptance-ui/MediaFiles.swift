import AVFoundation
import UniformTypeIdentifiers
import XCTest

/// Small audio and video files, made as a test runs, which WebKit shows in a player of its own
/// (LINKS-5.2). By default they are the files the hosted `LinksTests` makes: the two test targets
/// share no source folder.
extension DocumentBrowser {
    /// `seconds` of silence, by default a tenth of a second: WAV audio, 8-bit mono at 8 kHz.
    static func audio(seconds: Double = 0.1) -> Data {
        let samples = Int(8000 * seconds)
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + samples))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(8000))
        append(UInt32(8000))
        append(UInt16(1))
        append(UInt16(8))
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(samples))
        data.append(contentsOf: [UInt8](repeating: 128, count: samples))
        return data
    }

    /// Square H.264 video, by default 64 pixels wide and in MP4, written by AVFoundation: a second of
    /// each of `shades`, from 0 black to 255 white, by default a second of grey. The writer works on
    /// queues of its own while the test waits: up to 5 s for each frame and 10 s to finish, so a writer
    /// that can't write fails the test rather than holding it up.
    static func video(shades: [UInt8] = [128], side: Int = 64, fileType: AVFileType = .mp4) throws -> Data {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            .appendingPathExtension(UTType(fileType.rawValue)?.preferredFilenameExtension ?? "mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try AVAssetWriter(outputURL: url, fileType: fileType)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: side, AVVideoHeightKey: side])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: side, kCVPixelBufferHeightKey as String: side,
            ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<10 * shades.count {
            let deadline = Date.now.addingTimeInterval(5)
            while !input.isReadyForMoreMediaData, writer.status == .writing, Date.now < deadline {
                Thread.sleep(forTimeInterval: 0.01)
            }
            guard input.isReadyForMoreMediaData, writer.status == .writing else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
            var buffer: CVPixelBuffer?
            if let pool = adaptor.pixelBufferPool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) }
            guard let buffer else { throw CocoaError(.fileWriteUnknown) }
            CVPixelBufferLockBaseAddress(buffer, [])
            memset(CVPixelBufferGetBaseAddress(buffer), Int32(shades[frame / 10]), CVPixelBufferGetDataSize(buffer))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10)) else {
                throw writer.error ?? CocoaError(.fileWriteUnknown)
            }
        }
        input.markAsFinished()
        let finished = DispatchSemaphore(value: 0)
        writer.finishWriting { finished.signal() }
        guard finished.wait(timeout: .now() + 10) == .success, writer.status == .completed else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
        return try Data(contentsOf: url)
    }

    /// Where an element of the page shown, below the web view itself, is as tall as it is wide, to
    /// half a point, and at least `side` points across, read from one snapshot of the page: the
    /// page's `<video>` for a clip ``video(shades:side:fileType:)`` makes. Nil if there is none.
    func pageSquare(atLeast side: CGFloat) -> CGRect? {
        guard let page = try? app.webViews.firstMatch.snapshot() else { return nil }
        var pending = page.children
        while let element = pending.popLast() {
            if abs(element.frame.width - element.frame.height) <= 0.5, element.frame.width >= side - 0.5 {
                return element.frame
            }
            pending += element.children
        }
        return nil
    }
}
