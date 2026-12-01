import Foundation

/// What happens, at launch, to recordings a terminated process left behind (A1, 2026-11-11).
///
/// Before A1 every unremembered temporary recording was "abandoned by definition" and deleted. That was
/// the data loss: a crash or force-quit during recording, finalization or upload took the user's words
/// with it. Now a left-behind recording that still holds audio is **kept and offered back** on the same
/// one recovery surface, with the same two choices — transcribe it or delete it. Nothing is ever sent
/// without that tap, and a recording made before the transcription disclosure was accepted asks for it
/// first (`VoiceCaptureModel(recovering:)`).
///
/// The limits that keep this from becoming the audio archive `RULES.md` §7 excludes are unchanged:
/// - **24 hours**, measured from when the audio was last written (the file's modification date), then
///   deleted whatever else is true.
/// - **One offer at a time.** The single remembered slot is still the only thing the interface shows.
///   If it is already taken, a further survivor waits on disk, inside its own 24 hours, for a later
///   launch. Nothing lists, plays, names or dates them.
/// - Runs **once per launch**, before any capture can start (`LaunchVoiceRecovery`), so it can never
///   mistake a live recording for a left-behind one.
enum InterruptedRecordingRecovery {
    struct Outcome: Equatable {
        /// What the recovery surface should offer now, if anything.
        var offered: RetainedVoiceRecording?
        /// Every recording the sweep that follows must spare.
        var spared: [RetainedVoiceRecording]
    }

    /// What a single file turned out to be.
    enum Assessment: Equatable {
        /// Readable audio of at least the minimum kept length.
        case audio
        /// Readable, but holds no usable audio: empty, under a second, or a container nobody can open.
        case notAudio
        /// Could not be read at all — for example a protected file while the device is locked. Never a
        /// reason to delete: it is spared until its 24 hours end, and looked at again next launch.
        case unreadable
    }

    static func recover(store: RetainedRecordingStoring,
                        directory: URL = FileManager.default.temporaryDirectory,
                        now: Date = .now,
                        minimumKept: Duration = VoiceLimits.minimumKeptRecording,
                        assessing: (URL, Duration) -> Assessment = { assess($0, minimumKept: $1) }) -> Outcome {
        let fm = FileManager.default
        let remembered = store.recoverable(at: now, in: directory)
        var spared: [RetainedVoiceRecording] = remembered.map { [$0] } ?? []

        guard let files = try? fm.contentsOfDirectory(at: directory,
                                                      includingPropertiesForKeys: [.contentModificationDateKey])
        else { return Outcome(offered: remembered, spared: spared) }

        let recordings = files.filter(AVAudioRecorderService.isTemporaryRecording)
        let byRecording = Dictionary(grouping: recordings) { $0.deletingPathExtension().lastPathComponent }
        let rememberedName = remembered?.url.lastPathComponent
        let rememberedStem = remembered?.url.deletingPathExtension().lastPathComponent

        var survivors: [RetainedVoiceRecording] = []
        for (stem, group) in byRecording {
            // The remembered recording is already accounted for. A sibling is an encode that the process
            // did not live to finish adopting; the remembered file still holds the audio.
            if stem == rememberedStem {
                for file in group where file.lastPathComponent != rememberedName { try? fm.removeItem(at: file) }
                continue
            }
            let lastWritten = group.compactMap(modificationDate).max() ?? now
            let candidate = { (url: URL) in
                RetainedVoiceRecording(url: url, retainedAt: lastWritten, origin: .interrupted)
            }
            guard !candidate(group[0]).hasExpired(at: now) else {
                group.forEach { try? fm.removeItem(at: $0) }
                continue
            }
            // An encoded upload that measures is the finished form; otherwise the capture it came from.
            let ordered = group.sorted { rank($0) < rank($1) }
            let verdicts = ordered.map { ($0, assessing($0, minimumKept)) }
            if let usable = verdicts.first(where: { $0.1 == .audio })?.0 {
                for file in group where file != usable { try? fm.removeItem(at: file) }
                survivors.append(candidate(usable))
            } else if verdicts.contains(where: { $0.1 == .unreadable }) {
                for (file, verdict) in verdicts {
                    if verdict == .unreadable { spared.append(candidate(file)) } else { try? fm.removeItem(at: file) }
                }
            } else {
                group.forEach { try? fm.removeItem(at: $0) }
            }
        }

        // Oldest first: it is the one closest to its 24 hours.
        survivors.sort { $0.retainedAt < $1.retainedAt }
        spared.append(contentsOf: survivors)
        var offered = remembered
        if offered == nil, let first = survivors.first {
            store.remember(first)
            offered = store.remembered == nil ? nil : first
        }
        return Outcome(offered: offered, spared: spared)
    }

    /// Reads the file itself: never a guess from its size or name.
    static func assess(_ url: URL, minimumKept: Duration) -> Assessment {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return .unreadable }
        try? handle.close()
        guard let seconds = RecordingEncoder.recordedSeconds(url) else { return .notAudio }
        let minimum = Double(minimumKept.components.seconds)
            + Double(minimumKept.components.attoseconds) / 1e18
        return seconds >= minimum ? .audio : .notAudio
    }

    private static func rank(_ url: URL) -> Int {
        url.pathExtension.lowercased() == "m4a" ? 0 : 1
    }

    private static func modificationDate(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }
}

/// Runs recovery and then the sweep, **once per process** (`RULES.md` §3: a later sweep would delete a
/// live recording). Every launch path calls this before it reads the remembered recording, and whichever
/// gets there first does the work.
@MainActor
enum LaunchVoiceRecovery {
    private static var hasRun = false

    static func runOnce(store: RetainedRecordingStoring) {
        guard !hasRun else { return }
        hasRun = true
        let outcome = InterruptedRecordingRecovery.recover(store: store)
        AVAudioRecorderService.purgeAbandonedRecordings(keeping: outcome.spared)
        VoiceDiagnostics.launchRecovery(offered: outcome.offered != nil, spared: outcome.spared.count)
    }
}
