import Foundation

enum TranscriptionQualityService {
    static let minimumRecordingDuration: TimeInterval = 0.3

    static func shouldRejectRecording(duration: TimeInterval) -> Bool {
        duration < minimumRecordingDuration
    }

    static func cleanedTranscript(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Phrases Whisper hallucinates from its training data when the audio contains
    /// no real speech (silence). Matched as normalized substrings because nobody
    /// dictates these, so false positives are effectively impossible.
    private static let hallucinationMarkers: [String] = [
        "amara.org",
        "untertitel im auftrag des zdf",
        "untertitelung des zdf",
        "untertitel von stephanie geiges",
        "untertitel der amara"
    ]

    static func isHallucinatedSilence(_ text: String) -> Bool {
        let normalized = cleanedTranscript(text).lowercased()
        guard !normalized.isEmpty else { return false }
        return hallucinationMarkers.contains { normalized.contains($0) }
    }

    static func isLikelyArtifact(_ text: String, recordingDuration: TimeInterval) -> Bool {
        let cleaned = cleanedTranscript(text)
        guard !cleaned.isEmpty else { return true }

        if isHallucinatedSilence(cleaned) {
            return true
        }

        let words = cleaned.split { $0.isWhitespace || $0.isNewline }
        let letters = cleaned.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count

        if letters == 0 {
            return true
        }

        if recordingDuration < 0.55 && (words.count >= 5 || cleaned.count >= 32) {
            return true
        }

        if recordingDuration < 0.8 && cleaned.count >= 56 {
            return true
        }

        return false
    }
}
