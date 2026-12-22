// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SomAdSDK",
    platforms: [.iOS(.v15)],
    products: [.library(name: "SomAdSDK", targets: ["SomAdSDK"])],
    targets: [
        // Starts SomAd at launch from Info.plist (Objective-C +load; Swift has no such hook).
        .target(name: "SomAdBootstrap", linkerSettings: [.linkedFramework("Foundation")]),
        .target(name: "SomAdSDK", dependencies: ["SomAdBootstrap"]),
        .testTarget(name: "SomAdSDKTests", dependencies: ["SomAdSDK"]),
    ]
)
