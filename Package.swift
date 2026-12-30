// swift-tools-version:6.2
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]
let package = Package(
    name: "FamilyRecorder",
    platforms: [.macOS(.v26), .iOS(.v26)],
    targets: [
        .target(name: "RecorderCore", swiftSettings: v5),
        // the whole app but its window: an iPhone app can use these two as well
        .target(name: "RecorderUI", dependencies: ["RecorderCore"], swiftSettings: v5),
        .executableTarget(name: "FamilyRecorder", dependencies: ["RecorderCore", "RecorderUI"], swiftSettings: v5),
        // runs the real recording, transcribing and sending code on a sound file, against a test copy of the site
        .executableTarget(name: "check", dependencies: ["RecorderCore"], swiftSettings: v5),
    ]
)
