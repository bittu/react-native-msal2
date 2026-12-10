// swift-tools-version: 6.0
import PackageDescription

// Swift Package Manager support for React Native's SwiftPM autolinking
// (react-native >= 0.87). CocoaPods users are unaffected; see the podspec.
//
// The two React Native packages are resolved by the autolinker relative to
// build/generated/autolinking/libs/RNMSAL in the app, so the paths below are
// not relative to this file. MSAL is pinned to the same version as the podspec.
let package = Package(
    name: "RNMSAL",
    // MSAL's own SwiftPM manifest requires iOS 16.
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "RNMSAL", targets: ["RNMSAL"]),
    ],
    dependencies: [
        .package(name: "ReactNative", path: "../../../../xcframeworks"),
        .package(name: "React-GeneratedCode", path: "../../../ios"),
        .package(url: "https://github.com/AzureAD/microsoft-authentication-library-for-objc.git", exact: "2.9.0"),
    ],
    targets: [
        .target(
            name: "RNMSAL",
            dependencies: [
                .product(name: "ReactHeaders", package: "ReactNative"),
                .product(name: "ReactNativeHeaders", package: "ReactNative"),
                .product(name: "ReactNativeDependenciesHeaders", package: "ReactNative"),
                .product(name: "ReactAppHeaders", package: "React-GeneratedCode"),
                .product(name: "MSAL", package: "microsoft-authentication-library-for-objc"),
            ],
            path: "ios",
            exclude: ["RNMSAL.xcodeproj"],
            publicHeadersPath: ".",
            linkerSettings: [
                .linkedFramework("UIKit"),
                .linkedFramework("Foundation"),
            ]
        ),
    ]
)
