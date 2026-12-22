import XCTest
@testable import SomAdSDK

final class SomAdSDKTests: XCTestCase {
    func testRemoteConfigDecodesWithDefaults() throws {
        let full = try JSONDecoder().decode(SomAd.RemoteConfig.self, from: Data("""
        {"enabled":true,"format":"both","maxPerDay":2,"minMinutesBetween":10,"screens":["HomeViewController"],
         "skipAfterSeconds":5,"popupSpotId":"0193f0e2-0000-7000-8000-000000000001","bannerSpotId":null,"sandbox":true,"refreshSeconds":5}
        """.utf8))
        XCTAssertTrue(full.showsPopup)
        XCTAssertTrue(full.showsBanners)
        XCTAssertEqual(full.screens, ["HomeViewController"])
        XCTAssertEqual(full.refreshSeconds, 30, "refresh is never faster than 30 s")

        let empty = try JSONDecoder().decode(SomAd.RemoteConfig.self, from: Data("{}".utf8))
        XCTAssertEqual(empty.format, "app_open")
        XCTAssertFalse(empty.showsPopup, "no pop-up spot, no pop-up")

        var bannerOnly = full
        bannerOnly.format = "banner"
        XCTAssertFalse(bannerOnly.showsPopup)
        var off = full
        off.enabled = false
        XCTAssertFalse(off.showsPopup)
        XCTAssertFalse(off.showsBanners)

        XCTAssertFalse(SomAd.RemoteConfig.default.showsPopup, "without settings: banners only")
        XCTAssertTrue(SomAd.RemoteConfig.default.showsBanners)
    }

    func testFrequencyCap() {
        let defaults = UserDefaults(suiteName: "somad-tests-\(UUID().uuidString)")!
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        let cap = FrequencyCap(defaults: defaults, now: { now })
        XCTAssertTrue(cap.allows(maxPerDay: 2, minMinutesBetween: 30))
        cap.record()
        XCTAssertFalse(cap.allows(maxPerDay: 2, minMinutesBetween: 30), "too soon")
        now += 31 * 60
        XCTAssertTrue(cap.allows(maxPerDay: 2, minMinutesBetween: 30))
        cap.record()
        now += 60 * 60
        XCTAssertFalse(cap.allows(maxPerDay: 2, minMinutesBetween: 30), "two today")
        now += 24 * 60 * 60
        XCTAssertTrue(cap.allows(maxPerDay: 2, minMinutesBetween: 30), "a rolling day later")
    }

    func testSecretKeysAreRefused() {
        SomAd.configure(.init(appKey: "sk_live_abcdefgh1234"))
        XCTAssertFalse(SomAd.isConfigured)
    }

    func testAutoStartIsReachableFromObjectiveC() {
        // The +load hook finds the Swift side by name; both classes must be linked in.
        XCTAssertNotNil(NSClassFromString("SomAdBootstrap"))
        let starter: AnyClass? = NSClassFromString("SomAdAutoStart")
        XCTAssertNotNil(starter)
        XCTAssertTrue((starter as? NSObject.Type)?.responds(to: NSSelectorFromString("startFromInfoPlist")) == true)
    }

    func testVideoQuartiles() {
        var reported = Set<String>()
        XCTAssertEqual(VideoQuartiles.reached(time: 1, duration: 0, reported: reported), [])
        XCTAssertEqual(VideoQuartiles.reached(time: 5.1, duration: 10, reported: reported), ["video_q25", "video_q50"])
        reported.formUnion(["video_q25", "video_q50"])
        XCTAssertEqual(VideoQuartiles.reached(time: 6, duration: 10, reported: reported), [])
        XCTAssertEqual(VideoQuartiles.reached(time: 10, duration: 10, reported: reported), ["video_q75"])
        XCTAssertEqual(VideoQuartiles.reached(time: .nan, duration: 10, reported: []), [])
    }
}
