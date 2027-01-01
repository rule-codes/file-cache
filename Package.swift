// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "file-cache",
    platforms: [.macOS(.v27), .iOS(.v27), .tvOS(.v27), .watchOS(.v27), .visionOS(.v27)],
    products: [
        .library(name: "File Cache", targets: ["File Cache"]),
        .plugin(name: "File Cache Edition", targets: ["File Cache Edition"]),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/addition", branch: "main"),
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main"),
        .package(url: "https://github.com/rule-codes/nist-fips-180", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-1950", branch: "main"),
        .package(url: "https://github.com/rule-codes/lock", branch: "main"),
        .package(url: "https://github.com/rule-codes/thread", branch: "main"),
        .package(url: "https://github.com/rule-codes/environment", branch: "main"),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
    ],
    targets: [
        .target(
            name: "File Cache",
            dependencies: [
                .product(name: "Addition", package: "addition"),
                .product(name: "Byte", package: "byte"),
                .product(name: "File System", package: "file-system"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180"),
                .product(name: "IETF RFC 1950", package: "ietf-rfc-1950"),
                .product(name: "Lock", package: "lock"),
                .product(name: "Thread", package: "thread"),
                .product(name: "Environment", package: "environment"),
            ]
        ),
        .target(
            name: "File Cache Edition Build",
            dependencies: [
                .target(name: "File Cache"),
                .product(name: "Byte", package: "byte"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180"),
            ]
        ),
        .executableTarget(
            name: "File Cache Edition Tool",
            dependencies: [
                .target(name: "File Cache"),
                .target(name: "File Cache Edition Build"),
            ]
        ),
        .plugin(
            name: "File Cache Edition",
            capability: .buildTool(),
            dependencies: [.target(name: "File Cache Edition Tool")],
            path: "Sources/File Cache Edition"
        ),
        .testTarget(
            name: "File Cache Tests",
            dependencies: [
                .target(name: "File Cache"),
                .target(name: "File Cache Edition Build"),
                .product(name: "Byte", package: "byte"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180"),
                .product(name: "File System Test Support", package: "file-system"),
                .product(name: "Thread", package: "thread"),
                .product(name: "Environment", package: "environment"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ],
            plugins: [.plugin(name: "File Cache Edition")]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
