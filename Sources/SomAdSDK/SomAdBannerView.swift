#if canImport(UIKit)
import UIKit

/// An image ad (banner or interstitial). Counts the impression only once it is viewable (IAB/MRC:
/// at least 50% on screen for 1 continuous second) and opens the click URL on tap. Video creatives
/// are treated as no fill here: play them in your own player and call `SomAd.report` for quartiles.
public final class SomAdBannerView: UIView {
    private let imageView = UIImageView()
    private let badge = UILabel()
    private var ad: SomAd.Ad?
    private var visibleSince: CFTimeInterval?
    private var counted = false
    private var timer: Timer?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        isHidden = true
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true
        imageView.accessibilityLabel = "Advertisement"
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        badge.text = " Ad "
        badge.font = .systemFont(ofSize: 10, weight: .semibold)
        badge.textColor = .white
        badge.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        badge.frame.origin = CGPoint(x: 4, y: 4)
        badge.sizeToFit()
        addSubview(badge)
        imageView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    /// Load and show an ad. Without `placementId` it uses the app's banner spot and follows the ad
    /// settings in the SomAd dashboard (no banner when the format is "app_open" or ads are off).
    /// The view stays hidden on no fill.
    @MainActor
    @discardableResult
    public func load(placementId: String? = nil) async -> Bool {
        var spot = placementId
        if spot == nil {
            let config = await SomAd.remoteConfig()
            guard config.showsBanners else { return false }
            spot = config.bannerSpotId
        }
        guard let spot, let ad = await SomAd.loadAd(placementId: spot), ad.creative.type == "image",
              let download = try? await URLSession.shared.data(from: ad.creative.url),
              let image = UIImage(data: download.0) else { return false }
        self.ad = ad
        badge.text = ad.sandbox ? " Test ad " : " Ad "
        badge.sizeToFit()
        counted = false
        visibleSince = nil
        imageView.image = image
        isHidden = false
        timer?.invalidate()
        timer = Timer.scheduledTimer(timeInterval: 0.2, target: self, selector: #selector(checkViewability), userInfo: nil, repeats: true)
        return true
    }

    /// Fraction of the view currently on screen (0–1).
    private func visibleRatio() -> CGFloat {
        guard let window, !isHidden, alpha > 0.01, bounds.width > 0, bounds.height > 0,
              UIApplication.shared.applicationState == .active else { return 0 }
        let frameInWindow = convert(bounds, to: window)
        let visible = frameInWindow.intersection(window.bounds)
        guard !visible.isNull else { return 0 }
        return (visible.width * visible.height) / (bounds.width * bounds.height)
    }

    @objc private func checkViewability() {
        guard let ad, !counted else { return }
        let now = CACurrentMediaTime()
        if visibleRatio() >= 0.5 {
            if visibleSince == nil { visibleSince = now }
            if let since = visibleSince, now - since >= 1 {
                counted = true
                timer?.invalidate()
                SomAd.report(ad, type: "impression")
            }
        } else {
            visibleSince = nil
        }
    }

    @objc private func tapped() {
        // SomAd records the click and redirects to the advertiser.
        guard let ad else { return }
        UIApplication.shared.open(ad.clickUrl)
    }

    public override func removeFromSuperview() {
        timer?.invalidate()
        super.removeFromSuperview()
    }
}
#endif
