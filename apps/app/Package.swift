// swift-tools-version: 6.2
import PackageDescription

let approachableConcurrency: [SwiftSetting] = [
  .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
  .enableUpcomingFeature("InferIsolatedConformances"),
]

var targets: [Target] = [
  .target(name: "KeepMySoundCore", swiftSettings: approachableConcurrency),
  .testTarget(name: "KeepMySoundCoreTests", dependencies: ["KeepMySoundCore"], swiftSettings: approachableConcurrency),
]

#if os(macOS)
targets.append(
  .executableTarget(
    name: "KeepMySound",
    dependencies: ["KeepMySoundCore"],
    swiftSettings: approachableConcurrency + [.defaultIsolation(MainActor.self)]))
#endif

let package = Package(
  name: "KeepMySound",
  platforms: [.macOS(.v13)],
  targets: targets
)
