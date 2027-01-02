// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "FoodCheck",
    platforms: [.macOS("27.0")],
    dependencies: [.package(path: "../DispliniKit")],
    targets: [.executableTarget(name: "FoodCheck", dependencies: ["DispliniKit"])]
)
