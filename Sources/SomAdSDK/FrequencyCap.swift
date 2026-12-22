import Foundation

/// Pop-ups per device per day and minutes between two, kept on the device (no server round trip).
struct FrequencyCap {
    private static let key = "so.somad.popup_shown_at"
    private static let day: TimeInterval = 24 * 60 * 60

    var defaults: UserDefaults = .standard
    var now: () -> Date = Date.init

    private func shown() -> [TimeInterval] {
        let dayAgo = now().timeIntervalSince1970 - Self.day
        return (defaults.array(forKey: Self.key) as? [TimeInterval] ?? []).filter { $0 > dayAgo }
    }

    func allows(maxPerDay: Int, minMinutesBetween: Int) -> Bool {
        let times = shown()
        if times.count >= maxPerDay { return false }
        guard let last = times.max() else { return true }
        return now().timeIntervalSince1970 - last >= Double(minMinutesBetween) * 60
    }

    func record() {
        defaults.set(Array((shown() + [now().timeIntervalSince1970]).suffix(48)), forKey: Self.key)
    }
}
