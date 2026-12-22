#if canImport(UIKit)
import UIKit

/// The app-open pop-up: when the app starts, or comes back after at least `returnAfter` in the
/// background, SomAd shows one full-screen ad on the first screen that may show it, following the
/// app's ad settings (on/off, format, pop-ups per day, minutes between pop-ups, screens).
@MainActor
final class AppOpenAds {
    static let shared = AppOpenAds()

    /// Coming back sooner than this (e.g. after a quick look at another app) is not a new "open".
    private let returnAfter: TimeInterval = 30
    /// How long one open waits for a screen that may show the pop-up.
    private let screenWait: TimeInterval = 120

    private var installed = false
    /// An open happened and no pop-up was shown for it yet.
    private var pending = false
    private var openedAt = Date()
    private var working = false
    private var backgroundSince: Date?
    private let cap = FrequencyCap()

    private init() {}

    func install() {
        guard !installed else { return }
        installed = true
        markOpen() // the app just launched: that's an app open
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in AppOpenAds.shared.backgroundSince = Date() }
        }
        center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                let me = AppOpenAds.shared
                if let since = me.backgroundSince, Date().timeIntervalSince(since) >= me.returnAfter { me.markOpen() }
                me.backgroundSince = nil
            }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in AppOpenAds.shared.run() }
        }
        Task { _ = await SomAd.remoteConfig() } // warm the settings while the first screen draws
        if UIApplication.shared.applicationState == .active { run() }
    }

    func screenChanged() {
        if pending { run() }
    }

    private func markOpen() {
        pending = true
        openedAt = Date()
    }

    private func run() {
        guard pending, !working else { return }
        working = true
        Task { await attempt() }
    }

    private func attempt() async {
        defer { working = false }
        let config = await SomAd.remoteConfig()
        guard config.showsPopup, let spot = config.popupSpotId else { pending = false; return }
        guard cap.allows(maxPerDay: config.maxPerDay, minMinutesBetween: config.minMinutesBetween) else { pending = false; return }

        // Wait (during this visit) for a screen that may show the pop-up.
        var host: UIViewController?
        while pending, Date().timeIntervalSince(openedAt) < screenWait {
            guard UIApplication.shared.applicationState == .active else { return } // try again when the app is active
            if let top = Self.topViewController(), top.viewIfLoaded?.window != nil, !(top is SomAdPopupViewController),
               !top.isBeingPresented, !top.isBeingDismissed,
               config.screens.isEmpty || config.screens.contains(SomAd.screenName ?? String(describing: type(of: top))) {
                host = top
                break
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        guard let host else { pending = false; return }

        guard let ad = await SomAd.loadAd(placementId: spot), let media = await Self.media(for: ad),
              host.viewIfLoaded?.window != nil, host.presentedViewController == nil,
              UIApplication.shared.applicationState == .active else {
            pending = false // no fill: wait for the next open
            return
        }
        pending = false
        let popup = SomAdPopupViewController(ad: ad, media: media, skipAfterSeconds: config.skipAfterSeconds)
        host.present(popup, animated: true)
        cap.record()
    }

    /// Images are downloaded first (the pop-up opens only once they're ready); videos stream.
    private static func media(for ad: SomAd.Ad) async -> SomAdPopupViewController.Media? {
        switch ad.creative.type {
        case "video":
            return .video(ad.creative.url)
        case "image":
            guard let download = try? await URLSession.shared.data(from: ad.creative.url), let image = UIImage(data: download.0) else { return nil }
            return .image(image)
        default:
            return nil
        }
    }

    /// The view controller on top of the key window, looking through navigation and tab controllers.
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.filter { $0.activationState == .foregroundActive }
        let windows = (active.isEmpty ? scenes : active).flatMap(\.windows)
        var top = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController
        while let current = top {
            if let presented = current.presentedViewController {
                top = presented
            } else if let nav = current as? UINavigationController, let visible = nav.visibleViewController, visible !== nav {
                top = visible
            } else if let tabs = current as? UITabBarController, let selected = tabs.selectedViewController {
                top = selected
            } else {
                break
            }
        }
        return top
    }
}
#endif
