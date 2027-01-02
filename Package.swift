// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "film",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Film", targets: ["Film"]),
        .library(name: "Film Command", targets: ["Film Command"]),
        .library(name: "Film Test Support", targets: ["Film Test Support"]),
    ],
    traits: [
        .trait(name: "Command", description: "Film Command: a film's proofs, sound, movie and review written from the command line")
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/motion", branch: "main", traits: ["Encoding", "FileSystem", "Metal", "Picture", "Timeline"]),
        .package(url: "https://github.com/rule-codes/picture", branch: "main", traits: ["CPU", "Coder", "Drawing", "Metal", "PNG", "FileCache"]),
        .package(url: "https://github.com/rule-codes/sound", branch: "main", traits: ["File", "Path"]),
        .package(url: "https://github.com/rule-codes/itu-r-bs-1770", branch: "main", traits: ["Signal"]),
        .package(url: "https://github.com/rule-codes/path", branch: "main"),
        .package(url: "https://github.com/rule-codes/rational", branch: "main"),
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/ieee-754", branch: "main"),
        .package(url: "https://github.com/rule-codes/raster", branch: "main"),
        .package(url: "https://github.com/rule-codes/shader", branch: "main", traits: ["Cardinal"]),
        .package(url: "https://github.com/rule-codes/signal", branch: "main"),
        .package(url: "https://github.com/rule-codes/timeline", branch: "main"),
        .package(url: "https://github.com/rule-codes/command", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-cache", branch: "main"),
        .package(url: "https://github.com/rule-codes/fingerprint", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main"),
        .package(url: "https://github.com/rule-codes/process", branch: "main"),
        .package(url: "https://github.com/rule-codes/formatter", branch: "main", traits: ["Number"]),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
    ],
    targets: [
        .target(
            name: "Film",
            dependencies: [
                .product(name: "Byte", package: "byte"),
                .product(name: "File Cache", package: "file-cache"),
                .product(name: "Fingerprint", package: "fingerprint"),
                .product(name: "Motion", package: "motion"),
                .product(name: "Motion Reel", package: "motion"),
                .product(name: "Picture", package: "picture"),
                .product(name: "Signal", package: "signal"),
                .product(name: "Timeline", package: "timeline"),
            ]
        ),
        .target(
            name: "Film Command",
            dependencies: [
                .target(name: "Film"),
                .product(name: "Motion Reel", package: "motion", condition: .when(traits: ["Command"])),
                .product(name: "Motion Reel Metal", package: "motion", condition: .when(platforms: [.macOS, .iOS, .tvOS, .visionOS], traits: ["Command"])),
                .product(name: "Motion", package: "motion", condition: .when(traits: ["Command"])),
                .product(name: "Motion Picture", package: "motion", condition: .when(traits: ["Command"])),
                .product(name: "Motion AVFoundation", package: "motion", condition: .when(platforms: [.macOS, .iOS, .tvOS, .visionOS], traits: ["Command"])),
                .product(name: "Picture", package: "picture", condition: .when(traits: ["Command"])),
                .product(name: "Picture PNG", package: "picture", condition: .when(traits: ["Command"])),
                .product(name: "Picture Store", package: "picture", condition: .when(traits: ["Command"])),
                .product(name: "Picture CPU", package: "picture", condition: .when(traits: ["Command"])),
                .product(name: "Picture Drawing", package: "picture", condition: .when(traits: ["Command"])),
                .product(name: "Picture Metal", package: "picture", condition: .when(platforms: [.macOS, .iOS, .tvOS, .visionOS], traits: ["Command"])),
                .product(name: "File Cache", package: "file-cache", condition: .when(traits: ["Command"])),
                .product(name: "Timeline", package: "timeline", condition: .when(traits: ["Command"])),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Process Current", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Formatter", package: "formatter", condition: .when(traits: ["Command"])),
                .product(name: "Signal", package: "signal", condition: .when(traits: ["Command"])),
                .product(name: "Sound File", package: "sound", condition: .when(traits: ["Command"])),
                .product(name: "Shader", package: "shader", condition: .when(traits: ["Command"])),
                .product(name: "Shader Metal", package: "shader", condition: .when(traits: ["Command"])),
                .product(name: "Rational", package: "rational", condition: .when(traits: ["Command"])),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "IEEE 754", package: "ieee-754", condition: .when(traits: ["Command"])),
                .product(name: "Raster", package: "raster", condition: .when(platforms: [.macOS, .iOS, .tvOS, .visionOS], traits: ["Command"])),
                .product(name: "Sound", package: "sound", condition: .when(traits: ["Command"])),
                .product(name: "Sound AVFoundation", package: "sound", condition: .when(platforms: [.macOS, .iOS, .tvOS, .visionOS], traits: ["Command"])),
                .product(name: "ITU R BS 1770 Signal", package: "itu-r-bs-1770", condition: .when(platforms: [.macOS, .iOS, .tvOS, .visionOS], traits: ["Command"])),
            ]
        ),
        .target(
            name: "Film Test Support",
            dependencies: [
                .target(name: "Film"),
                .product(name: "Motion", package: "motion"),
            ]
        ),
        .testTarget(
            name: "Film Tests",
            dependencies: [
                .target(name: "Film"),
                .target(name: "Film Test Support"),
                .product(name: "Motion", package: "motion"),
                .product(name: "Motion Reel", package: "motion"),
                .product(name: "Picture", package: "picture"),
                .product(name: "Timeline", package: "timeline"),
            ]
        ),
        .testTarget(
            name: "Film Command Tests",
            dependencies: [
                .product(name: "Path", package: "path"),
                .product(name: "Path Foundation Integration", package: "path"),
                .product(name: "Byte", package: "byte"),
                .product(name: "File Cache", package: "file-cache"),
                .product(name: "Motion", package: "motion"),
                .product(name: "Motion Reel", package: "motion"),
                .target(name: "Film"),
                .target(name: "Film Command"),
                .product(name: "Motion AVFoundation", package: "motion"),
                .product(name: "Picture", package: "picture"),
                .product(name: "Picture PNG", package: "picture", condition: .when(traits: ["Command"])),
                .product(name: "Picture Metal", package: "picture", condition: .when(platforms: [.macOS, .iOS, .tvOS, .visionOS])),
                .product(
                    name: "Command",
                    package: "command",
                    condition: .when(traits: ["Command"])
                ),
                .product(name: "Signal", package: "signal"),
                .product(
                    name: "Sound File",
                    package: "sound",
                    condition: .when(traits: ["Command"])
                ),
                .product(
                    name: "File System",
                    package: "file-system",
                    condition: .when(traits: ["Command"])
                ),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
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
