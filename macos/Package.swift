// swift-tools-version: 6.0
import PackageDescription
let package = Package(name:"ClickLive", platforms:[.macOS(.v15)],
 dependencies:[.package(url:"https://github.com/vapor/vapor.git",from:"4.115.0")],
 targets:[.executableTarget(name:"ClickLive",dependencies:[.product(name:"Vapor",package:"vapor")]),.testTarget(name:"Tests",dependencies:["ClickLive"])],swiftLanguageModes:[.v5])
