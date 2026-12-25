// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GlassPrint",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "GlassPrintCore",
            targets: ["GlassPrintCore"]
        )
    ],
    targets: [
        .target(
            name: "GlassPrintCore",
            path: "PrinterCore",
            exclude: [
                "Transport/TCPNetworkTransport.swift",
                "Transport/ExternalAccessoryTransport.swift",
                "Transport/PrinterDiscoveryService.swift",
                "Transport/PrinterDiagnosticsService.swift",
                "Transport/PrinterConnectionManager.swift"
            ],
            sources: [
                "ESCPOS/ESCPOSConstants.swift",
                "ESCPOS/DitheringEngine.swift",
                "ESCPOS/RasterEncoder.swift",
                "ESCPOS/UIImageRasterBridge.swift",
                "ESCPOS/QRAndBarcodeBuilder.swift",
                "ESCPOS/TextLayoutEngine.swift",
                "ESCPOS/ESCPOSBuilder.swift",
                "ESCPOS/ESCPOSStatusParser.swift",
                "ESCPOS/ReceiptTemplateEngine.swift",
                "ESCPOS/ThermalPuzzleEngine.swift",
                "ESCPOS/ThermalCalendarEngine.swift",
                "ESCPOS/ThermalBannerEngine.swift",
                "ESCPOS/ThermalLabelEngine.swift",
                "Localization/L10n.swift",
                "Localization/StringsEN.swift",
                "Localization/StringsDE.swift",
                "Localization/StringsRU.swift",
                "Storage/CustomPresetStore.swift",
                "Storage/PrintCartStore.swift",
                "Storage/GlassPrintDeepLink.swift",
                "Storage/ClipboardDetector.swift",
                "Transport/PrinterModels.swift",
                "Transport/PrinterTransportProtocol.swift",
                "Transport/MockPrinterTransport.swift"
            ]
        ),
        .testTarget(
            name: "GlassPrintCoreTests",
            dependencies: ["GlassPrintCore"],
            path: "Tests"
        )
    ],
    swiftLanguageModes: [.v6]
)
