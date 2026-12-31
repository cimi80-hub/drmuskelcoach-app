// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WatchBridge",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "WatchBridge", targets: ["WatchBridgePlugin"])
    ],
    dependencies: [
        .package(url: "https://github.com/ionic-team/capacitor-swift-pm.git", from: "8.0.0")
    ],
    targets: [
        .target(
            name: "WatchBridgePlugin",
            dependencies: [
                .product(name: "Capacitor", package: "capacitor-swift-pm"),
                .product(name: "Cordova", package: "capacitor-swift-pm")
            ],
            path: "ios/Sources/WatchBridgePlugin",
            linkerSettings: [.linkedFramework("HealthKit"), .linkedFramework("WatchConnectivity"), .linkedFramework("Speech"), .linkedFramework("CoreBluetooth")])
    ]
)
