// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "swift-fondix",
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.0.0"),
        .package(url: "https://github.com/davecom/SwiftGraph.git", from: "4.0.0"),
        .package(url: "https://github.com/xiaoli-white/swift-abstract.git", from: "1.0.0"),
        .package(url: "https://github.com/xiaoli-white/swift-better-diagnostic.git", from: "1.1.2"),
        .package(url: "https://github.com/xiaoli-white/llvm-swift-binding", from: "1.0.6"),
        .package(url: "https://github.com/LuizZak/swift-z3.git", branch: "master"),
    ],
    targets: [
        .target(
            name: "FondixCore",
            dependencies: [
                .product(name: "SwiftBetterDiagnostic", package: "swift-better-diagnostic"),
                .product(name: "SwiftAbstract", package: "swift-abstract"),
            ]
        ),
        .target(
            name: "FondixSyntax",
            dependencies: ["FondixCore"]
        ),
        .target(
            name: "FondixSemantics",
            dependencies: ["FondixCore"]
        ),
        .target(
            name: "FondixOperator",
            dependencies: [
                "FondixCore",
                .product(name: "SwiftGraph", package: "SwiftGraph"),
                .product(name: "SwiftBetterDiagnostic", package: "swift-better-diagnostic"),
            ]
        ),
        .target(
            name: "FondixProof",
            dependencies: ["FondixCore"]
        ),
        .target(
            name: "FondixFIRGen",
            dependencies: ["FondixCore"]
        ),
        .target(
            name: "FondixFIRPass",
            dependencies: ["FondixCore"]
        ),
        .target(
            name: "FondixCodeGen",
            dependencies: [
                "FondixCore",
                .product(name: "LLVMSwiftBinding", package: "llvm-swift-binding"),
            ]
        ),
        .target(
            name: "FondixPackageManager",
            dependencies: [
                "FondixCore", "FondixDriver",
                .product(name: "SwiftGraph", package: "SwiftGraph"),
            ]
        ),
        .target(
            name: "FondixDriver",
            dependencies: [
                "FondixSyntax", "FondixSemantics", "FondixOperator", "FondixFIRGen", "FondixFIRPass",
                "FondixCodeGen",
                .product(name: "LLVMSwiftBinding", package: "llvm-swift-binding"),
                .product(name: "SwiftBetterDiagnostic", package: "swift-better-diagnostic"),
            ]
        ),
        .executableTarget(
            name: "FondixExample",
            dependencies: ["FondixDriver"]
        ),
        .executableTarget(
            name: "fondix",
            dependencies: [
                "FondixPackageManager",
                "FondixDriver",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .executableTarget(
            name: "fondixc",
            dependencies: [
                "FondixDriver",
                "FondixPackageManager",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "FondixSyntaxTests",
            dependencies: [
                "FondixSyntax", "FondixCore",
                .product(name: "SwiftBetterDiagnostic", package: "swift-better-diagnostic"),
            ]
        ),
        .testTarget(
            name: "FondixCoreTests",
            dependencies: [
                "FondixCore", "FondixSyntax", "FondixSemantics", "FondixOperator",
                .product(name: "SwiftBetterDiagnostic", package: "swift-better-diagnostic"),
            ]
        ),
        .testTarget(
            name: "FondixSemanticTests",
            dependencies: [
                "FondixOperator", "FondixSemantics", "FondixSyntax", "FondixCore",
                .product(name: "SwiftBetterDiagnostic", package: "swift-better-diagnostic"),
            ]
        ),
        .testTarget(
            name: "FondixOperatorTests",
            dependencies: [
                "FondixOperator", "FondixSyntax", "FondixCore", "FondixSemantics",
                .product(name: "SwiftBetterDiagnostic", package: "swift-better-diagnostic"),
            ]
        ),
        .testTarget(
            name: "FondixDriverTests",
            dependencies: ["fondix", "FondixDriver"]
        ),
        .testTarget(
            name: "FondixPackageManagerTests",
            dependencies: ["FondixPackageManager", "FondixDriver", "FondixCore"]
        ),
        .testTarget(
            name: "FondixFIRGenTests",
            dependencies: [
                "FondixFIRGen", "FondixSyntax", "FondixSemantics", "FondixOperator", "FondixCore",
                .product(name: "SwiftBetterDiagnostic", package: "swift-better-diagnostic"),
            ]
        ),
        .testTarget(
            name: "FondixCodeGenTests",
            dependencies: [
                "FondixDriver", "FondixCodeGen", "FondixFIRGen", "FondixCore",
            ]
        ),
        .testTarget(
            name: "FondixFIRPassTests",
            dependencies: [
                "FondixFIRPass", "FondixFIRGen", "FondixSyntax", "FondixSemantics", "FondixOperator",
                "FondixCore",
                .product(name: "SwiftBetterDiagnostic", package: "swift-better-diagnostic"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
