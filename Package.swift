// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "file-cache",
    platforms: [.macOS(.v27), .iOS(.v27), .tvOS(.v27), .watchOS(.v27), .visionOS(.v27)],
    products: [.library(name: "File Cache", targets: ["File Cache"])],
    dependencies: [
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main"),
        .package(url: "https://github.com/rule-codes/fips-180-4", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-1950", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-9945", branch: "main"),
        .package(url: "https://github.com/rule-codes/lock", branch: "main"),
        .package(url: "https://github.com/rule-codes/threads", branch: "main"),
        .package(url: "https://github.com/rule-codes/environment", branch: "main"),
    ],
    targets: [
        .target(
            name: "File Cache",
            dependencies: [
                .product(name: "Byte", package: "byte"),
                .product(name: "File System", package: "file-system"),
                .product(name: "FIPS 180-4 Digest", package: "fips-180-4"),
                .product(name: "RFC 1950", package: "ietf-rfc-1950"),
                .product(name: "Lock", package: "lock"),
                .product(name: "Thread Pool", package: "threads"),
                .product(name: "Environment Core", package: "environment"),
                .product(name: "Environment", package: "environment"),
                .product(
                    name: "ISO 9945 Kernel Time",
                    package: "iso-9945",
                    condition: .when(platforms: [.macOS, .iOS, .tvOS, .watchOS, .visionOS, .linux])
                ),
            ]
        ),
        .testTarget(
            name: "File Cache Tests",
            dependencies: [
                .target(name: "File Cache"),
                .product(name: "Byte", package: "byte"),
                .product(name: "FIPS 180-4", package: "fips-180-4"),
                .product(name: "File System Test Support", package: "file-system"),
                .product(name: "Thread Pool", package: "threads"),
                .product(name: "Environment Core", package: "environment"),
                .product(name: "Environment", package: "environment"),
            ]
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
