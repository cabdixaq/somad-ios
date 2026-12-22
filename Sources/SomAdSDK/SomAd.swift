import Foundation

/// SomAd Network SDK for iOS.
///
/// Fastest (no code): add the package, then add one row to the app's Info.plist (Xcode → target →
/// Info → Custom iOS Target Properties):
///
///     SomAdAppKey  (String)  pk_app_…
///
/// SomAd starts by itself and shows a full-screen ad when the app opens (Skip after a few seconds),
/// following the ad settings in the SomAd dashboard (on/off, format, pop-ups per day, screens).
/// Optional rows: `SomAdAPIURL` (String), `SomAdLanguage` (String), `SomAdAutoPopup` (Boolean, NO
/// for banners only). Add a banner anywhere with `SomAdBannerView` and `await banner.load()`.
///
/// Configure in code instead (or as well):
/// - App key: no secret; SomAd accepts it only together with this app's bundle ID, which the SDK
///   sends for you.
///       SomAd.configure(.init(appKey: "pk_app_…", language: "so"))
/// - Your own backend proxy (see `@somad/sdk/server`): it holds the API secret and signs requests to
///   SomAd. Never put a SomAd API secret (sk_…) in an app.
///       SomAd.configure(.init(proxyURL: URL(string: "https://api.yourapp.so/somad")!, language: "so"))
public enum SomAd {
    public static let sdkVersion = "1.0.0"

    public struct Config {
        /// Your backend proxy base URL; the SDK POSTs to `<proxyURL>/serve` and `<proxyURL>/events`.
        public var proxyURL: URL
        public var language: String?
        /// Coarse region code (e.g. "banaadir") if your app knows it. Never a precise location.
        public var region: String?
        public var timeout: TimeInterval
        /// App key from SomAd → Connect (pk_app_…). No secret: SomAd checks it against this app's bundle ID.
        public var appKey: String?

        public init(proxyURL: URL, language: String? = nil, region: String? = nil, timeout: TimeInterval = 2) {
            self.proxyURL = proxyURL
            self.language = language
            self.region = region
            self.timeout = timeout
            self.appKey = nil
        }

        /// Connect with an app key: requests go straight to SomAd's public API (`<apiURL>/v1/app`).
        public init(appKey: String, language: String? = nil, region: String? = nil, timeout: TimeInterval = 2, apiURL: URL = URL(string: "https://api.somad.so")!) {
            self.proxyURL = apiURL.appendingPathComponent("v1/app")
            self.language = language
            self.region = region
            self.timeout = timeout
            self.appKey = appKey
        }
    }

    public struct Creative: Decodable {
        public let type: String
        public let url: URL
        public let width: Int
        public let height: Int
        public let durationMs: Int?
    }

    public struct Ad: Decodable {
        public let creative: Creative
        public let clickUrl: URL
        public let trackingToken: String
        public let format: String
        /// Served for a test key: a test ad, never paid out.
        public internal(set) var sandbox = false

        private enum CodingKeys: String, CodingKey { case creative, clickUrl, trackingToken, format }
    }

    /// The app's ad settings from the SomAd dashboard, as `GET /v1/app/config` returns them.
    public struct RemoteConfig: Decodable, Equatable {
        public var enabled = true
        /// "app_open", "banner" or "both".
        public var format = "banner"
        public var maxPerDay = 3
        public var minMinutesBetween = 30
        /// Screens that may show the pop-up (empty: any screen).
        public var screens: [String] = []
        public var skipAfterSeconds = 5
        public var popupSpotId: String?
        public var bannerSpotId: String?
        public var sandbox = false
        public var refreshSeconds = 300

        public var showsPopup: Bool { enabled && popupSpotId != nil && format != "banner" }
        public var showsBanners: Bool { enabled && format != "app_open" }

        /// Without an app key (proxy mode) or before SomAd answers: banners only, no pop-up.
        public static let `default` = RemoteConfig()

        init() {}

        private enum CodingKeys: String, CodingKey {
            case enabled, format, maxPerDay, minMinutesBetween, screens, skipAfterSeconds, popupSpotId, bannerSpotId, sandbox, refreshSeconds
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
            format = try c.decodeIfPresent(String.self, forKey: .format) ?? "app_open"
            maxPerDay = try c.decodeIfPresent(Int.self, forKey: .maxPerDay) ?? 3
            minMinutesBetween = try c.decodeIfPresent(Int.self, forKey: .minMinutesBetween) ?? 30
            screens = try c.decodeIfPresent([String].self, forKey: .screens) ?? []
            skipAfterSeconds = try c.decodeIfPresent(Int.self, forKey: .skipAfterSeconds) ?? 5
            popupSpotId = try c.decodeIfPresent(String.self, forKey: .popupSpotId)
            bannerSpotId = try c.decodeIfPresent(String.self, forKey: .bannerSpotId)
            sandbox = try c.decodeIfPresent(Bool.self, forKey: .sandbox) ?? false
            refreshSeconds = max(30, try c.decodeIfPresent(Int.self, forKey: .refreshSeconds) ?? 300)
        }
    }

    private struct ServeResponse: Decodable {
        let requestId: String
        let ad: Ad
        let sandbox: Bool
    }

    private static var config: Config?
    public static var isConfigured: Bool { config != nil }

    /// A random install id: anonymous, reset on reinstall, not the advertising identifier (no ATT prompt needed).
    static let deviceId: String = {
        let key = "so.somad.device_id"
        if let existing = UserDefaults.standard.string(forKey: key) { return existing }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()

    public static func configure(_ config: Config) {
        if let key = config.appKey, key.hasPrefix("sk_") {
            // A secret key in an app can be read by anyone who has the app. Refuse it.
            print("[SomAd] Never put a SomAd secret key (sk_…) in an app: use the app key (pk_app_…) from SomAd → Connect.")
            return
        }
        self.config = config
    }

    /// Request an ad; returns nil for no fill or any error.
    public static func loadAd(placementId: String) async -> Ad? {
        guard let config else {
            print("[SomAd] Add SomAdAppKey to Info.plist or call SomAd.configure() first")
            return nil
        }
        var body: [String: String] = ["placementId": placementId, "deviceId": deviceId, "platform": "ios"]
        body["language"] = config.language ?? Locale.preferredLanguages.first
        body["region"] = config.region
        guard let result = try? await request(config, method: "POST", path: "serve", body: body), result.status == 200,
              let served = try? JSONDecoder().decode(ServeResponse.self, from: result.data) else { return nil }
        var ad = served.ad
        ad.sandbox = served.sandbox
        return ad
    }

    /// Report an event for a served ad (the banner view and the pop-up do this for impressions).
    public static func report(_ ad: Ad, type: String) {
        guard let config else { return }
        Task.detached { _ = try? await request(config, method: "POST", path: "events", body: ["trackingToken": ad.trackingToken, "type": type]) }
    }

    // ---- Ad settings from the dashboard (cached; refreshed every `refreshSeconds`) ----

    @MainActor private static var remote: (value: RemoteConfig, fetchedAt: Date)?
    @MainActor private static var remoteInFlight: Task<RemoteConfig?, Never>?

    /// The app's ad settings. Never fails: on any error it returns the last good settings, or `.default`.
    @MainActor
    public static func remoteConfig() async -> RemoteConfig {
        guard let config, config.appKey != nil else { return .default }
        if let remote, Date().timeIntervalSince(remote.fetchedAt) < Double(remote.value.refreshSeconds) { return remote.value }
        let task = remoteInFlight ?? Task {
            guard let result = try? await request(config, method: "GET", path: "config", body: nil), result.status == 200 else { return nil }
            return try? JSONDecoder().decode(RemoteConfig.self, from: result.data)
        }
        remoteInFlight = task
        let fresh = await task.value
        remoteInFlight = nil
        if let fresh {
            remote = (fresh, Date())
            return fresh
        }
        return remote?.value ?? .default
    }

    // ---- Start from Info.plist (runs by itself when the app launches) ----

    @MainActor private static var started = false
    /// Set by `setScreen`: the pop-up's "screens" setting matches this name instead of the view controller's class.
    @MainActor static var screenName: String?

    /// Reads `SomAdAppKey` (and the optional rows) from Info.plist, configures SomAd and turns on the
    /// app-open pop-up. SomAd calls this by itself at launch; calling it again does nothing.
    @MainActor
    public static func start() {
        guard !started else { return }
        let info = Bundle.main.infoDictionary ?? [:]
        guard let key = (info["SomAdAppKey"] as? String)?.trimmingCharacters(in: .whitespaces), !key.isEmpty else {
            // No key in Info.plist: the app configures SomAd in code (or not at all).
            return
        }
        guard key.hasPrefix("pk_app_") else {
            print("[SomAd] SomAdAppKey must be the app key from SomAd → Connect (starts with pk_app_). Never a secret key.")
            return
        }
        started = true
        if config == nil {
            let api = (info["SomAdAPIURL"] as? String).flatMap(URL.init(string:)) ?? URL(string: "https://api.somad.so")!
            configure(.init(appKey: key, language: info["SomAdLanguage"] as? String, apiURL: api))
        }
        #if canImport(UIKit)
        if (info["SomAdAutoPopup"] as? Bool) ?? true { AppOpenAds.shared.install() }
        #endif
    }

    /// Names the current screen for the pop-up's "screens" setting (useful in SwiftUI, where view
    /// controller class names are not meaningful). Pass nil to go back to the class name.
    @MainActor
    public static func setScreen(_ name: String?) {
        screenName = name
        #if canImport(UIKit)
        AppOpenAds.shared.screenChanged()
        #endif
    }

    private static func request(_ config: Config, method: String, path: String, body: [String: String]?) async throws -> (data: Data, status: Int) {
        var request = URLRequest(url: config.proxyURL.appendingPathComponent(path), timeoutInterval: config.timeout)
        request.httpMethod = method
        if let appKey = config.appKey {
            request.setValue(appKey, forHTTPHeaderField: "X-SomAd-App-Key")
            request.setValue(Bundle.main.bundleIdentifier ?? "", forHTTPHeaderField: "X-SomAd-App-Id")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "content-type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}
