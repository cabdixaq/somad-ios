#if canImport(UIKit)
import AVFoundation
import UIKit

/// Full-screen ad (image or video) with an "Ad" badge and a Skip button that unlocks after
/// `skipAfterSeconds` ("Ka gudub 5s" … then "Ka gudub · Skip ›"). The impression counts once the ad
/// has been on screen for 1 second while the app is active (video: 2 seconds while playing, then its
/// quartiles and completion). A tap on the ad opens the click URL (SomAd records the click and
/// redirects to the advertiser). A video that can't play closes at once, with nothing counted.
final class SomAdPopupViewController: UIViewController {
    enum Media {
        case image(UIImage)
        case video(URL)
    }

    private let ad: SomAd.Ad
    private let media: Media
    private let skipAfterSeconds: Int
    private let skip = UIButton(type: .system)
    private var opened: Date?
    private var timer: Timer?
    private var counted = false
    private var player: AVPlayer?
    private var reported = Set<String>()
    private var finished = false

    init(ad: SomAd.Ad, media: Media, skipAfterSeconds: Int) {
        self.ad = ad
        self.media = media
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

        let mediaView: UIView
        switch media {
        case .image(let image):
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFit
            mediaView = imageView
        case .video(let url):
            let item = AVPlayerItem(url: url)
            let player = AVPlayer(playerItem: item)
            player.actionAtItemEnd = .pause
            let playerView = PlayerView()
            playerView.playerLayer.player = player
            playerView.playerLayer.videoGravity = .resizeAspect
            self.player = player
            NotificationCenter.default.addObserver(self, selector: #selector(videoEnded), name: .AVPlayerItemDidPlayToEndTime, object: item)
            mediaView = playerView
        }
        mediaView.isUserInteractionEnabled = true
        mediaView.accessibilityLabel = "Advertisement"
        mediaView.accessibilityTraits = .link
        mediaView.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        mediaView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(mediaView)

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
            mediaView.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            mediaView.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -12),
            mediaView.topAnchor.constraint(equalTo: skip.bottomAnchor, constant: 12),
            mediaView.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),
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
        player?.play()
        timer?.invalidate()
        timer = Timer.scheduledTimer(timeInterval: 0.25, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.invalidate()
        timer = nil
        player?.pause()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private var elapsed: TimeInterval { opened.map { Date().timeIntervalSince($0) } ?? 0 }

    @objc private func tick() {
        if let player, let item = player.currentItem {
            if item.status == .failed, !counted {
                finish() // could not play: close now, nothing counted
                return
            }
            let playing = player.timeControlStatus == .playing
            if !counted, playing, elapsed >= 2, UIApplication.shared.applicationState == .active, view.window != nil {
                counted = true
                SomAd.report(ad, type: "impression")
            }
            if counted, item.duration.isNumeric {
                for type in VideoQuartiles.reached(time: player.currentTime().seconds, duration: item.duration.seconds, reported: reported) {
                    reported.insert(type)
                    SomAd.report(ad, type: type)
                }
            }
        } else if !counted, elapsed >= 1, UIApplication.shared.applicationState == .active, view.window != nil {
            counted = true
            SomAd.report(ad, type: "impression")
        }
        updateSkip()
    }

    @objc private func videoEnded() {
        guard counted, !reported.contains("video_complete") else { return }
        reported.insert("video_complete")
        SomAd.report(ad, type: "video_complete")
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
        finish()
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        timer?.invalidate()
        player?.pause()
        dismiss(animated: true)
    }
}

private final class PlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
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
