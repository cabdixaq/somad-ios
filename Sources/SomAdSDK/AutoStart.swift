import Foundation

/// Called at launch by the SomAdBootstrap target (Objective-C `+load`), so an app only needs the
/// package and the `SomAdAppKey` row in Info.plist. Without that row this does nothing.
@objc(SomAdAutoStart)
public final class SomAdAutoStart: NSObject {
    @objc public static func startFromInfoPlist() {
        Task { @MainActor in SomAd.start() }
    }
}
