// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "nichols",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "UltimateBar", targets: ["Nichols"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/pointfreeco/swift-composable-architecture",
            from: "1.26.2"
        )
    ],
    targets: [
        .target(name: "NicholsKernel", path: "Sources/NicholsKernel"),
        .target(
            name: "NicholsScene",
            dependencies: [
                "NicholsKernel",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Sources/NicholsScene"
        ),
        .target(
            name: "NicholsNeeds",
            dependencies: [
                "NicholsKernel",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Sources/NicholsNeeds"
        ),
        .target(
            name: "NicholsFeeding",
            dependencies: [
                "NicholsKernel",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Sources/NicholsFeeding"
        ),
        .target(
            name: "NicholsRest",
            dependencies: [
                "NicholsKernel",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Sources/NicholsRest"
        ),
        .target(
            name: "NicholsIdentity",
            dependencies: [
                "NicholsKernel",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Sources/NicholsIdentity"
        ),
        .target(
            name: "NicholsPlay",
            dependencies: [
                "NicholsKernel",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Sources/NicholsPlay"
        ),
        .target(
            name: "NicholsAI",
            dependencies: [
                "NicholsKernel",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Sources/NicholsAI"
        ),
        .target(name: "NicholsPet", dependencies: ["NicholsKernel"], path: "Sources/NicholsPet"),
        .target(
            name: "NicholsTouchBar",
            dependencies: [
                "NicholsKernel", "NicholsPet", "NicholsTray",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Sources/NicholsTouchBar"
        ),
        // ObjC-only: the Control Strip registration works from Objective-C but not
        // from Swift on macOS 26 (ADR-030). Kept in its own target because SwiftPM
        // cannot mix languages in one target.
        .target(
            name: "NicholsTray",
            path: "Sources/NicholsTray",
            publicHeadersPath: "include",
            linkerSettings: [
                .unsafeFlags(["-F/System/Library/PrivateFrameworks", "-framework", "DFRFoundation"])
            ]
        ),
        .target(
            name: "NicholsAppFeature",
            dependencies: [
                "NicholsKernel", "NicholsNeeds", "NicholsFeeding",
                "NicholsRest", "NicholsIdentity", "NicholsPlay",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Sources/NicholsAppFeature"
        ),
        .executableTarget(
            name: "Nichols",
            dependencies: ["NicholsKernel", "NicholsAI", "NicholsPet", "NicholsTouchBar", "NicholsAppFeature", "NicholsScene"],
            path: "Sources/Nichols"
        ),
        .executableTarget(
            name: "SnapshotTool",
            dependencies: ["NicholsKernel", "NicholsPet", "NicholsTouchBar"],
            path: "Tools/SnapshotTool"
        ),
        .testTarget(name: "NicholsKernelTests", dependencies: ["NicholsKernel"], path: "Tests/NicholsKernelTests"),
        .testTarget(
            name: "NicholsNeedsTests",
            dependencies: [
                "NicholsNeeds",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Tests/NicholsNeedsTests"
        ),
        .testTarget(
            name: "NicholsFeedingTests",
            dependencies: [
                "NicholsFeeding",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Tests/NicholsFeedingTests"
        ),
        .testTarget(
            name: "NicholsRestTests",
            dependencies: [
                "NicholsRest",
                "NicholsNeeds",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Tests/NicholsRestTests"
        ),
        .testTarget(
            name: "NicholsIdentityTests",
            dependencies: [
                "NicholsIdentity",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Tests/NicholsIdentityTests"
        ),
        .testTarget(
            name: "NicholsPlayTests",
            dependencies: [
                "NicholsPlay",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Tests/NicholsPlayTests"
        ),
        .testTarget(
            name: "NicholsTouchBarTests",
            dependencies: [
                "NicholsTouchBar",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Tests/NicholsTouchBarTests"
        ),
        .testTarget(
            name: "NicholsAIModeTests",
            dependencies: ["NicholsAI", "NicholsKernel"],
            path: "Tests/NicholsAIModeTests"
        ),
        .testTarget(
            name: "NicholsPetTests",
            dependencies: ["NicholsPet", "NicholsKernel"],
            path: "Tests/NicholsPetTests"
        ),
        .testTarget(
            name: "NicholsSceneTests",
            dependencies: ["NicholsScene", "NicholsKernel"],
            path: "Tests/NicholsSceneTests"
        ),
        .testTarget(
            name: "NicholsCatalogTests",
            dependencies: ["NicholsKernel"],
            path: "Tests/NicholsCatalogTests"
        ),
        .testTarget(
            name: "NicholsAppFeatureTests",
            dependencies: [
                "NicholsAppFeature",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture")
            ],
            path: "Tests/NicholsAppFeatureTests"
        )
    ]
)
