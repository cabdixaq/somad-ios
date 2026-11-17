import Foundation

/// SomAd Network SDK for iOS.
///
/// Two ways to connect:
/// - App key (simplest, from SomAd → Connect → Add app): no secret; SomAd accepts it only together with
///   this app's bundle ID, which the SDK sends for you.
///       SomAd.configure(.init(appKey: "pk_app_…", language: "so"))
/// - Your own backend proxy (most secure, see `@somad/sdk/server`): it holds the API secret and signs
///   requests to SomAd. Never put a SomAd API secret in an app.
///       SomAd.configure(.init(proxyURL: URL(string: "https://api.yourapp.so/somad")!, language: "so"))
///
///     bannerView.load(placementId: "PLACEMENT_ID")
public enum SomAd {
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
    }

    private struct ServeResponse: Decodable {
        let requestId: String
        let ad: Ad
        let sandbox: Bool
    }

    private static var config: Config?

    /// A random install id: anonymous, reset on reinstall, not the advertising identifier (no ATT prompt needed).
    static let deviceId: String = {
        let key = "so.somad.device_id"
        if let existing = UserDefaults.standard.string(forKey: key) { return existing }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()

    public static func configure(_ config: Config) {
        self.config = config
    }

    /// Request an ad; returns nil for no fill or any error.
    public static func loadAd(placementId: String) async -> Ad? {
        guard let config else {
            assertionFailure("Call SomAd.configure() first")
            return nil
        }
        var body: [String: String] = ["placementId": placementId, "deviceId": deviceId, "platform": "ios"]
        body["language"] = config.language ?? Locale.preferredLanguages.first
        body["region"] = config.region
        guard let result = try? await post(config, path: "serve", body: body), result.status == 200 else { return nil }
        return (try? JSONDecoder().decode(ServeResponse.self, from: result.data))?.ad
    }

    /// Report an event for a served ad (the banner view does this for impressions).
    public static func report(_ ad: Ad, type: String) {
        guard let config else { return }
        Task.detached { _ = try? await post(config, path: "events", body: ["trackingToken": ad.trackingToken, "type": type]) }
    }

    private static func post(_ config: Config, path: String, body: [String: String]) async throws -> (data: Data, status: Int) {
        var request = URLRequest(url: config.proxyURL.appendingPathComponent(path), timeoutInterval: config.timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        if let appKey = config.appKey {
            request.setValue(appKey, forHTTPHeaderField: "X-SomAd-App-Key")
            request.setValue(Bundle.main.bundleIdentifier ?? "", forHTTPHeaderField: "X-SomAd-App-Id")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}
