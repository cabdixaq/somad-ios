// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SomAdSDK",
    platforms: [.iOS(.v14)],
    products: [.library(name: "SomAdSDK", targets: ["SomAdSDK"])],
    targets: [.target(name: "SomAdSDK")]
)
