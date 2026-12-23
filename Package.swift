// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "InterviewRubric",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "InterviewRubric", targets: ["InterviewRubric"]),
        // A command-line checker for your own scorecard files. Not an app.
        .executable(name: "rubric-check", targets: ["rubric-check"])
    ],
    targets: [
        .target(name: "InterviewRubric"),
        .executableTarget(name: "rubric-check", dependencies: ["InterviewRubric"]),
        .testTarget(name: "InterviewRubricTests", dependencies: ["InterviewRubric"])
    ]
)
