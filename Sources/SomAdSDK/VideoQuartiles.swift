import Foundation

/// Video quartile events, the same rule as the Android and React Native SDKs.
enum VideoQuartiles {
    /// Events reached at `time` (seconds) that were not reported yet, in order.
    static func reached(time: Double, duration: Double, reported: Set<String>) -> [String] {
        guard duration > 0, time.isFinite else { return [] }
        let share = time / duration
        return [(0.25, "video_q25"), (0.5, "video_q50"), (0.75, "video_q75")]
            .filter { share >= $0.0 && !reported.contains($0.1) }
            .map(\.1)
    }
}
