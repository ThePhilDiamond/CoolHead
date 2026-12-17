// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "CoolHead",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "coolhead", targets: ["coolhead"]),
        .executable(name: "CoolHeadApp", targets: ["CoolHeadApp"]),
        .library(name: "CoolHeadAppKit", targets: ["CoolHeadAppKit"]),
        .library(name: "CoolHeadCore", targets: ["CoolHeadCore"]),
    ],
    targets: [
        .target(name: "CoolHeadCore", linkerSettings: [.linkedFramework("IOKit")], plugins: ["Lists"]),
        .executableTarget(name: "coolhead", dependencies: ["CoolHeadCore"]),
        // the menu bar app's code, a library so that a build can start it with more added (BUILDING.md, Layout); its
        // folder keeps the app's name
        .target(name: "CoolHeadAppKit", dependencies: ["CoolHeadCore"], path: "Sources/CoolHeadApp",
                linkerSettings: [.linkedFramework("ServiceManagement"), .linkedFramework("UserNotifications")],
                plugins: ["Lists"]),
        // the app itself: a launcher that starts that library as the free build, with nothing added
        .executableTarget(name: "CoolHeadApp", dependencies: ["CoolHeadAppKit"], path: "Sources/CoolHeadAppLauncher"),
        // writes the selftest's and the app's lists from the file names, while building (Plugins/Lists/Lists.swift)
        .plugin(name: "Lists", capability: .buildTool()),
    ]
)
