#if canImport(UIKit)
import UIKit

/// Full-screen image ad with an "Ad" badge and a Skip button that unlocks after `skipAfterSeconds`
/// ("Ka gudub 5s" … then "Ka gudub · Skip ›"). The impression counts once the ad has been on screen
/// for 1 second while the app is active; a tap on the image opens the click URL (SomAd records the
/// click and redirects to the advertiser).
final class SomAdPopupViewController: UIViewController {
    private let ad: SomAd.Ad
    private let image: UIImage
    private let skipAfterSeconds: Int
    private let skip = UIButton(type: .system)
    private var opened: Date?
    private var timer: Timer?
    private var counted = false

    init(ad: SomAd.Ad, image: UIImage, skipAfterSeconds: Int) {
        self.ad = ad
        self.image = image
        self.skipAfterSeconds = min(max(skipAfterSeconds, 0), 30)
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.92)
        isModalInPresentation = true

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true
        imageView.accessibilityLabel = "Advertisement"
        imageView.accessibilityTraits = .link
        imageView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        imageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imageView)

        let badge = PaddedLabel()
        badge.text = ad.sandbox ? "Test ad" : "Ad"
        badge.font = .systemFont(ofSize: 12, weight: .semibold)
        badge.textColor = .white
        badge.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        badge.layer.cornerRadius = 4
        badge.clipsToBounds = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(badge)

        skip.setTitleColor(.white, for: .normal)
        skip.setTitleColor(UIColor.white.withAlphaComponent(0.7), for: .disabled)
        skip.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        skip.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        skip.layer.cornerRadius = 18
        skip.contentEdgeInsets = UIEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        skip.accessibilityLabel = "Skip ad"
        skip.addTarget(self, action: #selector(close), for: .touchUpInside)
        skip.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(skip)

        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            imageView.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            imageView.topAnchor.constraint(equalTo: skip.bottomAnchor, constant: 12),
            imageView.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),
            badge.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            badge.centerYAnchor.constraint(equalTo: skip.centerYAnchor),
            skip.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            skip.topAnchor.constraint(equalTo: safe.topAnchor, constant: 12),
            skip.heightAnchor.constraint(greaterThanOrEqualToConstant: 36),
        ])
        updateSkip()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if opened == nil { opened = Date() }
        timer?.invalidate()
        timer = Timer.scheduledTimer(timeInterval: 0.25, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.invalidate()
        timer = nil
    }

    private var elapsed: TimeInterval { opened.map { Date().timeIntervalSince($0) } ?? 0 }

    @objc private func tick() {
        if !counted, elapsed >= 1, UIApplication.shared.applicationState == .active, view.window != nil {
            counted = true
            SomAd.report(ad, type: "impression")
        }
        updateSkip()
    }

    private func updateSkip() {
        let left = Int((Double(skipAfterSeconds) - elapsed).rounded(.up))
        if left > 0 {
            skip.isEnabled = false
            skip.setTitle("Ka gudub \(left)s", for: .disabled)
        } else {
            skip.isEnabled = true
            skip.setTitle("Ka gudub · Skip ›", for: .normal)
        }
    }

    @objc private func tapped() {
        UIApplication.shared.open(ad.clickUrl)
    }

    @objc private func close() {
        guard elapsed >= Double(skipAfterSeconds) else { return }
        timer?.invalidate()
        dismiss(animated: true)
    }
}

private final class PaddedLabel: UILabel {
    private let insets = UIEdgeInsets(top: 3, left: 6, bottom: 3, right: 6)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right, height: size.height + insets.top + insets.bottom)
    }
}
#endif
