import Foundation

class DictionaryStore {
    static let shared = DictionaryStore()
    private var mappings: [String: String] = [:]
    private var regexCache: [String: NSRegularExpression] = [:]
    private let fileURL: URL

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("OpenWhispr", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("dictionary.json")
        load()
    }

    var entries: [String: String] { mappings }

    func add(original: String, corrected: String) {
        let key = original.lowercased()
        guard key != corrected.lowercased() else { return }
        mappings[key] = corrected
        regexCache[key] = makeRegex(for: key)
        save()
        print("[Dictionary] Learned: \"\(original)\" → \"\(corrected)\"")
    }

    func remove(original: String) {
        let key = original.lowercased()
        mappings.removeValue(forKey: key)
        regexCache.removeValue(forKey: key)
        save()
    }

    func apply(to text: String) -> String {
        guard !mappings.isEmpty else { return text }
        var result = text
        for (key, corrected) in mappings {
            guard let regex = regexCache[key] else { continue }
            result = regex.stringByReplacingMatches(
                in: result,
                range: NSRange(result.startIndex..., in: result),
                withTemplate: corrected
            )
        }
        return result
    }

    private func makeRegex(for key: String) -> NSRegularExpression? {
        let pattern = "\\b\(NSRegularExpression.escapedPattern(for: key))\\b"
        return try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let dict = try? JSONDecoder().decode([String: String].self, from: data) else { return }
        mappings = dict
        regexCache = mappings.keys.reduce(into: [:]) { cache, key in
            cache[key] = makeRegex(for: key)
        }
        print("[Dictionary] Loaded \(mappings.count) entries")
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(mappings) else { return }
        try? data.write(to: fileURL)
    }
}
