// swift-tools-version: 5.7
import PackageDescription

let package = Package(
    name: "SideLinkProtocol",
    platforms: [.macOS("12.3")],
    products: [.library(name: "SideLinkProtocol", targets: ["SideLinkProtocol"])],
    targets: [
        .target(name: "SideLinkProtocol", path: "Shared", exclude: ["SecureConnection.swift", "VideoRenderer.swift"], sources: ["WireProtocol.swift"]),
        .testTarget(name: "SideLinkProtocolTests", dependencies: ["SideLinkProtocol"], path: "Tests/Protocol")
    ]
)
