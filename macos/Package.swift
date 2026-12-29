// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "ClickLive", platforms: [.macOS(.v15)],
  dependencies: [
    .package(url: "https://github.com/vapor/vapor.git", from: "4.115.0"),
    .package(url: "https://github.com/apple/swift-certificates.git", from: "1.23.1"),
    .package(url: "https://github.com/apple/swift-crypto.git", from: "5.4.0"),
  ],
  targets: [
    .executableTarget(name: "ClickLive", dependencies: [
      .product(name: "Vapor", package: "vapor"),
      .product(name: "X509", package: "swift-certificates"),
      .product(name: "Crypto", package: "swift-crypto"),
    ]),
    .testTarget(name: "Tests", dependencies: ["ClickLive"]),
  ], swiftLanguageModes: [.v5])
