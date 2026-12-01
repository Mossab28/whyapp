import AVFoundation
import CryptoKit
import Foundation
import Speech

/// Transcription par le moteur vocal de macOS (SpeechAnalyzer), sur l'appareil : aucun modele a
/// telecharger ni a garder en memoire. La langue n'est pas detectee par le moteur : on essaie les
/// langues de l'utilisateur et on garde le resultat dont il est le plus sur.
actor Transcriber {
    static let shared = Transcriber()
    /// Au-dessus de ce niveau de confiance, inutile d'essayer une autre langue.
    private static let sureEnough = 0.8

    private var cache: [String: String] = [:]
    private var candidates: [Locale]?

    func transcribe(_ audio: Data) async throws -> String {
        let key = SHA256.hash(data: audio).map { String(format: "%02x", $0) }.joined()
        if let hit = cache[key] { return hit }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("wt-\(UUID().uuidString).ogg")
        try audio.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        var best: (text: String, confidence: Double)?
        for locale in await candidateLocales() {
            let attempt = try await Self.run(url, locale: locale)
            if best == nil || attempt.confidence > best!.confidence { best = attempt }
            if attempt.confidence >= Self.sureEnough { break }
        }
        let text = Self.readable(best?.text ?? "")
        cache[key] = text
        return text
    }

    /// Langues du Mac d'abord, puis le francais et l'anglais ; trois au plus.
    private func candidateLocales() async -> [Locale] {
        if let c = candidates { return c }
        var out: [Locale] = []
        for id in Locale.preferredLanguages + ["fr-FR", "en-US"] {
            guard out.count < 3,
                  let l = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: id)),
                  !out.contains(where: { $0.identifier == l.identifier })
            else { continue }
            out.append(l)
        }
        candidates = out
        return out
    }

    private static func run(_ url: URL, locale: Locale) async throws -> (text: String, confidence: Double) {
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                            attributeOptions: [.transcriptionConfidence])
        if let install = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await install.downloadAndInstall()
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let file = try AVAudioFile(forReading: url)
        async let collected: (String, Double, Int) = transcriber.results.reduce(into: ("", 0.0, 0)) { acc, r in
            acc.0 += String(r.text.characters)
            for run in r.text.runs {
                guard let c = run.transcriptionConfidence else { continue }
                let n = r.text[run.range].characters.count
                acc.1 += c * Double(n)
                acc.2 += n
            }
        }
        if let end = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        let (text, sum, count) = try await collected
        return (text, count > 0 ? sum / Double(count) : 0)
    }

    /// Retire les hesitations (uh, euh, hum) et recapitalise les debuts de phrase touches.
    static func readable(_ text: String) -> String {
        var out = text.replacingOccurrences(
            of: #"(?<![\p{L}'’-])(?:uh+|um+|euh+|heu+|hum+|hmm+|erm+)(?![\p{L}'’-])[,.]?\s*"#,
            with: "", options: [.regularExpression, .caseInsensitive])
        out = out.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var result = ""
        var capitalizeNext = true
        for ch in out {
            if capitalizeNext, ch.isLetter {
                result.append(contentsOf: String(ch).uppercased())
                capitalizeNext = false
            } else {
                result.append(ch)
                if ".!?".contains(ch) { capitalizeNext = true } else if !ch.isWhitespace { capitalizeNext = false }
            }
        }
        return result
    }
}
