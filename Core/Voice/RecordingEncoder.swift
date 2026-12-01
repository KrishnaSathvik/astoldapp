import Foundation
import AVFoundation

/// Turns a crash-tolerant capture into the file the relay is sent.
///
/// **Why there are two formats** (A1, 2026-11-11). An AAC `.m4a` written by `AVAudioRecorder` is only
/// readable once it is closed: the MPEG-4 index is written last, so a process killed mid-recording leaves
/// a file no reader can open, and every word in it is gone however carefully the launch sweep treats it.
/// Measured on this machine by killing a writer with `SIGKILL` four seconds in: the `.m4a` was unreadable,
/// while 16-bit PCM in a `.caf` container read back 3.91 of the 4 seconds (CAF allows a data chunk of
/// unknown length, so the audio is readable up to the last write).
///
/// So the microphone writes PCM `.caf` (`AVAudioRecorderService.captureSettings`), and the file is
/// encoded to the **same** mono AAC `.m4a` the app always uploaded, immediately before the upload. The
/// relay sees no change. The `.caf` is the only copy until the `.m4a` exists and measures, and only then
/// is it deleted — so a termination at any point leaves one readable recording, never zero.
enum RecordingEncoder {
    /// Exactly what `AVAudioRecorderService` recorded and uploaded before A1.
    static var uploadSettings: [String: Any] {
        [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVNumberOfChannelsKey: 1,
            AVSampleRateKey: 44_100.0,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
    }

    /// Whether this file is a capture that still has to be encoded before it may be sent.
    static func needsEncoding(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "caf"
    }

    /// The upload file for a capture: the same random name, so the two are recognisably one recording.
    static func uploadURL(for capture: URL) -> URL {
        capture.deletingPathExtension().appendingPathExtension("m4a")
    }

    /// Encode off the main actor. Throws, and leaves no partial `.m4a` behind, if the capture cannot be
    /// read or the result cannot be measured. The capture itself is never touched here.
    static func encode(_ capture: URL) async throws -> URL {
        try await Task.detached(priority: .userInitiated) { try encodeNow(capture) }.value
    }

    static func encodeNow(_ capture: URL) throws -> URL {
        let output = uploadURL(for: capture)
        let fm = FileManager.default
        try? fm.removeItem(at: output)
        do {
            let input = try AVAudioFile(forReading: capture)
            let format = input.processingFormat
            let writer = try AVAudioFile(forWriting: output,
                                         settings: uploadSettings,
                                         commonFormat: format.commonFormat,
                                         interleaved: format.isInterleaved)
            protect(output)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32_768) else {
                throw TranscriptionError.serviceUnavailable
            }
            while input.framePosition < input.length {
                try input.read(into: buffer)
                if buffer.frameLength == 0 { break }
                try writer.write(from: buffer)
            }
            writer.close()
            guard let seconds = recordedSeconds(output), seconds > 0 else {
                throw TranscriptionError.serviceUnavailable
            }
            return output
        } catch {
            try? fm.removeItem(at: output)
            throw error
        }
    }

    /// How much audio a file holds, read synchronously from its own header and length, or `nil` when
    /// it cannot be opened as audio at all.
    static func recordedSeconds(_ url: URL) -> Double? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let rate = file.fileFormat.sampleRate
        guard rate > 0 else { return nil }
        return Double(file.length) / rate
    }

    /// The same protection `AVAudioRecorderService.start()` gives the capture (`RULES.md` §3).
    static func protect(_ url: URL) {
        #if os(iOS)
        try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete],
                                               ofItemAtPath: url.path)
        #else
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        #endif
    }
}
