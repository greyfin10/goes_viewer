// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "GOES19Viewer",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "GOES19Viewer",
            path: "Sources/GOES19Viewer"
        )
    ]
)
