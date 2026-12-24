// swift-tools-version:5.9
// Пакет нужен только для тестов логики (swift test). Само приложение собирает FreeSpace.xcodeproj.
import PackageDescription

let package = Package(
    name: "FreeSpaceCore",
    targets: [
        .target(name: "FreeSpaceCore", path: "FreeSpace/Core"),
        .testTarget(name: "FreeSpaceCoreTests", dependencies: ["FreeSpaceCore"])
    ]
)
