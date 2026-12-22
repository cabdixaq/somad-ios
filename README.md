# SomAd Network SDK for iOS

Show SomAd Network ads in your iPhone app: a full-screen pop-up when the app opens (with a Skip
button after 5 seconds) and optional banners. What the app shows, how often and on which screens
follows the **Ad settings** in the SomAd dashboard, so changing them needs no new release.

Swift Package Manager, iOS 15 or newer, UIKit or SwiftUI.

## Connect in two steps

1. **Add the package.** In Xcode, choose File → Add Package Dependencies…, enter

   ```
   https://github.com/cabdixaq/somad-ios
   ```

   choose "Up to Next Major Version" from `1.0.0`, and add **SomAdSDK** to your app target.

2. **Add your app key.** In Xcode → your target → Info → Custom iOS Target Properties, add a row:

   | Key | Type | Value |
   | --- | --- | --- |
   | `SomAdAppKey` | String | `pk_app_…` (from SomAd → Website & apps) |

That's all. SomAd starts by itself when the app launches. No code is needed.

The key starts with `pk_`: it is public and only works together with your app's bundle ID. Never put
a SomAd secret key (`sk_…`) in an app. The SDK refuses one.

## Optional

| Info.plist row | Type | What it does |
| --- | --- | --- |
| `SomAdLanguage` | String | Language for ads, e.g. `so` (default: the phone's language) |
| `SomAdAutoPopup` | Boolean | `NO` turns the automatic pop-up off (banners only) |
| `SomAdAPIURL` | String | Only if SomAd gave you a different API address |

**Banner:**

```swift
import SomAdSDK

let banner = SomAdBannerView()
// add it to your layout, then:
Task { await banner.load() } // no ad spot ID needed; stays hidden when there is no ad
```

**Screens setting:** in Ad settings you can limit the pop-up to some screens. The SDK compares those
names with the view controller's class name (e.g. `HomeViewController`). In SwiftUI, name the screen
yourself:

```swift
.onAppear { SomAd.setScreen("Home") }
```

**Configure in code instead** (for example, to use your own backend proxy):

```swift
SomAd.configure(.init(appKey: "pk_app_…", language: "so"))
SomAd.start() // only needed when you use code instead of the Info.plist row
```

## Privacy

The SDK sends a random install ID (reset when the app is reinstalled), the bundle ID, the language
and the ad events. It never reads the advertising identifier (no tracking prompt), contacts, location,
phone number or account data.

Image and video ads. A video counts as viewed after 2 seconds of playing, and reports its quartiles and completion. It plays with your app's audio settings.
