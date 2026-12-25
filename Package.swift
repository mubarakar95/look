// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Look", platforms: [.macOS(.v14)], targets: [
    .target(name: "GazeCore", resources: [.copy("Resources/words.txt"), .copy("Resources/eyes.bin")]),
    .executableTarget(name: "Look", dependencies: ["GazeCore"], resources: [.copy("Resources/hyperlegible.woff2"), .copy("Resources/FONT-LICENCE.txt")]),
    .executableTarget(name: "Check", dependencies: ["GazeCore"]),
])
