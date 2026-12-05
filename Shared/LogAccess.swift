import Foundation

struct LogAccess: Sendable {
    static let dailyLimit = 5
    static let historyDays = 7

    let premium: Bool

    func firstVisibleDay(at now: Date, zone: TimeZone) -> String {
        let calendar = LogTime.calendar(zone)
        let earliest = calendar.date(byAdding: .day, value: 1 - Self.historyDays, to: now) ?? now
        return LogTime.day(earliest, zone: zone)
    }

    func visibleRecords(_ entries: [LogRecord], at now: Date, zone: TimeZone) -> [LogRecord] {
        guard !premium else { return entries }
        let earliest = firstVisibleDay(at: now, zone: zone)
        return entries.filter { $0.day >= earliest }
    }
}

enum PremiumFeature: String, CaseIterable, Sendable {
    case history, charts, csv, handoffText, handoffImage, milestoneImage
    case theme, reminders, homeWidgets, lockWidgets, presetShare, presetImport
}

struct PremiumSamples {
    private let defaults: UserDefaults
    private static let key = "premium.usedSamples"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func hasUsed(_ feature: PremiumFeature) -> Bool {
        defaults.stringArray(forKey: Self.key)?.contains(feature.rawValue) == true
    }

    func setUsed(_ used: Bool, for feature: PremiumFeature) {
        var values = Set(defaults.stringArray(forKey: Self.key) ?? [])
        if used { values.insert(feature.rawValue) } else { values.remove(feature.rawValue) }
        defaults.set(values.sorted(), forKey: Self.key)
    }

    func reset() { defaults.removeObject(forKey: Self.key) }
}
