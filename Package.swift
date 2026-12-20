// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "Pegboard",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/tomasf/Cadova.git", from: "1.0.0"),
    ],
    targets: [
        // The pegboard holders. Cadova needs C++ interop on every target that imports it.
        .target(
            name: "Pegboard",
            dependencies: ["Cadova"],
            swiftSettings: [.interoperabilityMode(.Cxx)]
        ),
        // Web customizer: `swift package generate-customizer --product Customizer` builds this to
        // WebAssembly, so the models run in the browser with no server.
        .executableTarget(
            name: "Customizer",
            dependencies: ["Pegboard", "Cadova"],
            swiftSettings: [.interoperabilityMode(.Cxx)]
        ),
        .testTarget(
            name: "PegboardTests",
            dependencies: ["Pegboard", "Cadova"],
            swiftSettings: [.interoperabilityMode(.Cxx)]
        ),
    ]
)
