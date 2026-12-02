// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "CoolHead",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "coolhead", targets: ["coolhead"]),
        .executable(name: "CoolHeadApp", targets: ["CoolHeadApp"]),
        .library(name: "CoolHeadAppKit", targets: ["CoolHeadAppKit"]),
        .executable(name: "coolhead-chrome-host", targets: ["coolhead-chrome-host"]),
        .library(name: "CoolHeadCore", targets: ["CoolHeadCore"]),
    ],
    targets: [
        .target(name: "CoolHeadCore", dependencies: ["CoolHeadChromeLink"], linkerSettings: [.linkedFramework("IOKit")], plugins: ["Lists"]),
        // the host is listed so building coolhead builds it too, for the selftest to run (it isn't linked in)
        .executableTarget(name: "coolhead", dependencies: ["CoolHeadCore", "CoolHeadChromeLink", "coolhead-chrome-host"]),
        // the menu bar app's code, a library so that a build can start it with more added (BUILDING.md, Layout); its
        // folder keeps the app's name
        .target(name: "CoolHeadAppKit", dependencies: ["CoolHeadCore", "CoolHeadChromeLink"], path: "Sources/CoolHeadApp",
                linkerSettings: [.linkedFramework("ServiceManagement"), .linkedFramework("UserNotifications")],
                plugins: ["Lists"]),
        // the app itself: a launcher that starts that library as the free build, with nothing added
        .executableTarget(name: "CoolHeadApp", dependencies: ["CoolHeadAppKit"], path: "Sources/CoolHeadAppLauncher"),
        // the link with Cool Head for Chrome (Extension/chrome/PROTOCOL.md), a target of its own so the host below
        // stays small: it loads none of CoolHeadCore's frameworks (AppKit, IOKit, Network), only Foundation's
        .target(name: "CoolHeadChromeLink"),
        // Cool Head for Chrome's native messaging host, which build-app.sh puts in Contents/Helpers
        .executableTarget(name: "coolhead-chrome-host", dependencies: ["CoolHeadChromeLink"]),
        // writes the selftest's and the app's lists from the file names, while building (Plugins/Lists/Lists.swift)
        .plugin(name: "Lists", capability: .buildTool()),
    ]
)
