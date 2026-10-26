import Foundation

struct DictationEntry: Codable, Identifiable {
    let id: UUID
    let text: String
    let date: Date
    let durationSeconds: Double
    let appBundleID: String?  // nil for entries saved before FP2

    init(text: String, durationSeconds: Double, appBundleID: String? = nil) {
        self.id = UUID()
        self.text = text
        self.date = Date()
        self.durationSeconds = durationSeconds
        self.appBundleID = appBundleID
    }

    var wordCount: Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }
}

// Lifetime usage totals for one calendar day. Counts only — never transcript text —
// so stats survive deleting or clearing history.
struct DayStats: Codable {
    var words: Int = 0
    var seconds: Double = 0
    var dictations: Int = 0
    var appWords: [String: Int] = [:]
}

class HistoryStore: ObservableObject {
    @Published var entries: [DictationEntry] = []
    @Published private(set) var dailyStats: [String: DayStats] = [:]  // key: "yyyy-MM-dd", local time

    private let fileURL: URL
    private let statsURL: URL

    static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("OpenWhispr")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("history.json")
        statsURL = dir.appendingPathComponent("stats.json")
        load()
        loadStats()
    }

    func add(text: String, durationSeconds: Double, appBundleID: String? = nil) {
        let entry = DictationEntry(text: text, durationSeconds: durationSeconds, appBundleID: appBundleID)
        entries.insert(entry, at: 0)
        // Keep last 500
        if entries.count > 500 {
            entries = Array(entries.prefix(500))
        }
        save()
        record(entry)
        saveStats()
    }

    func clear() {
        entries = []
        save()
    }

    func delete(_ entry: DictationEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            entries = try JSONDecoder().decode([DictationEntry].self, from: data)
        } catch {
            print("Failed to load history: \(error)")
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(entries)
            try data.write(to: fileURL)
        } catch {
            print("Failed to save history: \(error)")
        }
    }

    // MARK: - Daily stats

    private func record(_ entry: DictationEntry) {
        let key = Self.dayKeyFormatter.string(from: entry.date)
        var day = dailyStats[key] ?? DayStats()
        day.words += entry.wordCount
        day.seconds += entry.durationSeconds
        day.dictations += 1
        if let app = entry.appBundleID {
            day.appWords[app, default: 0] += entry.wordCount
        }
        dailyStats[key] = day
    }

    private func loadStats() {
        if let data = try? Data(contentsOf: statsURL),
           let stats = try? JSONDecoder().decode([String: DayStats].self, from: data) {
            dailyStats = stats
            return
        }
        // First run with stats: backfill from the history we already have
        for entry in entries.reversed() {
            record(entry)
        }
        saveStats()
    }

    private func saveStats() {
        do {
            let data = try JSONEncoder().encode(dailyStats)
            try data.write(to: statsURL)
        } catch {
            print("Failed to save stats: \(error)")
        }
    }
}
