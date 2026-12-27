// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AssistantCheck",
    platforms: [.macOS(.v26)],
    dependencies: [.package(path: "../DispliniKit")],
    targets: [.executableTarget(name: "AssistantCheck", dependencies: ["DispliniKit"])]
)
