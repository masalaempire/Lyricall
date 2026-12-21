// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LyricCore",
    platforms: [.macOS(.v26)],
    products: [.library(name: "LyricCore", targets: ["LyricCore"])],
    targets: [
        .target(name: "CYaml", path: "Vendor/CYaml", exclude: ["CMakeLists.txt"],
                cSettings: [.define("YAML_DECLARE_STATIC")]),
        .target(name: "Yams", dependencies: ["CYaml"], path: "Vendor/Yams",
                exclude: ["CMakeLists.txt"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "LyricCore", dependencies: ["Yams"]),
        .testTarget(name: "LyricCoreTests", dependencies: ["LyricCore"])
    ]
)
