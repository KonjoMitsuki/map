// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MopedCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "MopedCore", targets: ["MopedCore"])],
    targets: [
        .systemLibrary(name: "CSQLite", pkgConfig: "sqlite3",
                       providers: [.apt(["libsqlite3-dev"])]),
        .target(name: "MopedCore", dependencies: [
            .target(name: "CSQLite", condition: .when(platforms: [.linux]))
        ]),
        .testTarget(name: "MopedCoreTests", dependencies: ["MopedCore"])
    ]
)
