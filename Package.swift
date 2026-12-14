// swift-tools-version: 6.0
import PackageDescription

var products: [Product] = [.library(name: "NotesOnCore", targets: ["NotesOnCore"])]
var dependencies: [Package.Dependency] = []
var targets: [Target] = [
    .target(name: "NotesOnCore"),
    .testTarget(name: "NotesOnCoreTests", dependencies: ["NotesOnCore"])
]

// Keep the entire dependency graph local on non-Apple build hosts.
#if os(macOS) || os(iOS)
dependencies.append(.package(url: "https://github.com/argmaxinc/WhisperKit", from: "0.9.0"))
products.append(.library(name: "NotesOnApp", targets: ["NotesOnApp"]))
targets.append(.target(name: "NotesOnApp", dependencies: [
    "NotesOnCore", .product(name: "WhisperKit", package: "WhisperKit")
]))
#if os(macOS)
products.append(.executable(name: "NotesOnDevice", targets: ["NotesOnDevice"]))
targets.append(.executableTarget(
    name: "NotesOnDevice", dependencies: ["NotesOnApp"], path: "App",
    exclude: ["Info.plist", "NotesOn-Device.entitlements"]
))
#endif
#endif

let package = Package(
    name: "NotesOnDevice",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: products,
    dependencies: dependencies,
    targets: targets
)
