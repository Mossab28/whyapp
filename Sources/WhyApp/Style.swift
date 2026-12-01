import Foundation

/// Ce que l'autocompletion a appris : tes propres messages (id -> texte), gardes sur le Mac dans
/// ~/Library/Application Support/WhyApp/style.json, lisible par toi seul. Rien ne part ailleurs.
final class Style {
    static let shared = Style()
    private static let limit = 60_000

    private let url: URL
    private let queue = DispatchQueue(label: "whyapp.style")
    private var texts: [[String]] = []
    private var ids = Set<String>()
    private var loaded = false
    private var seedAt = 0

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WhyApp")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        url = dir.appendingPathComponent("style.json")
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["texts"] as? [[String]]
        else { return }
        texts = list.filter { $0.count == 2 }
        ids = Set(texts.map { $0[0] })
        seedAt = obj["seedAt"] as? Int ?? 0
    }

    func load() -> [String: Any] {
        queue.sync {
            loadIfNeeded()
            return ["texts": texts, "seedAt": seedAt]
        }
    }

    /// Avancement de la relecture de l'historique, ecrit sur disque tout de suite (sync) : si la page
    /// tombe pendant un mot, on reprend au suivant.
    func setSeedAt(_ n: Int) {
        queue.sync {
            loadIfNeeded()
            seedAt = max(seedAt, n)
            save()
        }
    }

    private func save() {
        guard let data = try? JSONSerialization.data(withJSONObject: ["texts": texts, "seedAt": seedAt]) else { return }
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    func add(_ items: [[String]]) {
        queue.async { [self] in
            loadIfNeeded()
            var changed = false
            for item in items where item.count == 2 && !ids.contains(item[0]) {
                ids.insert(item[0])
                texts.append([item[0], String(item[1].prefix(1000))])
                changed = true
            }
            guard changed else { return }
            if texts.count > Self.limit {
                let drop = texts.count - Self.limit
                for item in texts.prefix(drop) { ids.remove(item[0]) }
                texts.removeFirst(drop)
            }
            save()
        }
    }
}
