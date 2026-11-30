// swift-tools-version:5.9
//
// 纯逻辑层验证包 —— Core 目录只依赖 Foundation，不碰 UIKit/SwiftUI，
// 所以可以在 Windows / Linux 的 Swift 工具链上 `swift test` 直接跑。
// 用途：没有 Mac 的时候先把解析器、解密、直链推导这些最容易出错的逻辑验完，
// UI 层再交给云编译。
//
//   安装 Swift for Windows: https://swift.org/download/#windows
//   然后在本目录执行:  swift test
//
import PackageDescription

let package = Package(
    name: "YuanqiCore",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "YuanqiCore", targets: ["YuanqiCore"])
    ],
    targets: [
        .target(
            name: "YuanqiCore",
            path: "YuanqiWallpaper/Core"
        ),
        .testTarget(
            name: "YuanqiCoreTests",
            dependencies: ["YuanqiCore"],
            path: "Tests/YuanqiCoreTests"
        ),
    ]
)
