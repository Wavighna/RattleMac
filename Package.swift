// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "RattleMac",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Rattle", targets: ["Rattle"])],
    targets: [
        .executableTarget(name: "Rattle", resources: [.copy("Resources/sleep_guard.js")]),
        .testTarget(name: "RattleTests", dependencies: ["Rattle"])
    ]
)
