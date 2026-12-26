// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DispliniKit",
    platforms: [.iOS(.v18), .macOS(.v15), .watchOS(.v11)],
    products: [.library(name: "DispliniKit", targets: ["DispliniKit"])],
    targets: [
        .target(name: "DispliniKit"),
        .testTarget(name: "DispliniKitTests", dependencies: ["DispliniKit"]),
    ]
)
