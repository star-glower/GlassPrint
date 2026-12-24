# GlassPrint

Native SwiftUI thermal receipt printing studio for the **Epson TM-m30 (Model M335B, variant 112)** — built with **pure ESC/POS** over raw TCP/9100 and Bluetooth MFi (`ExternalAccessory`), with **zero proprietary vendor SDKs**.

Designed for **iOS 26 Liquid Glass** with graceful `#available(iOS 26.0, *)` fallbacks on **iOS 18+**, strict **Swift 6 concurrency**, a guided **4-step Setup Flow**, an iOS **Share Extension**, and a **"Print with GlassPrint"** Share Sheet **Action Extension** for PDF & text files.

---

## Architecture Overview

```text
GlassPrint/
├── Package.swift                 # Cross-platform SwiftPM package (GlassPrintCore + tests)
├── project.yml                   # XcodeGen specification (App, Share Extension, Tests)
├── GlassPrint.xcodeproj/         # Generated Xcode project
├── PrinterCore/
│   ├── ESCPOS/                   # Pure Foundation ESC/POS engine (Linux + iOS)
│   │   ├── ESCPOSConstants.swift
│   │   ├── DitheringEngine.swift       # Atkinson, Floyd-Steinberg, Threshold
│   │   ├── RasterEncoder.swift         # Band-sliced GS v 0 raster output
│   │   ├── UIImageRasterBridge.swift   # UIKit / PDFKit / ImageRenderer bridge (#if canImport(UIKit))
│   │   ├── QRAndBarcodeBuilder.swift   # Native GS ( k QR & GS k barcodes (Code128 {B, EAN-13, UPC-A, Code39)
│   │   ├── TextLayoutEngine.swift      # Wrapping, columns, Markdown-lite, CP437/WPC1252/CP858/UTF-8
│   │   ├── ESCPOSBuilder.swift
│   │   ├── ESCPOSStatusParser.swift    # Real-time DLE EOT 1..4 parser (fixed-bit validation)
│   │   └── ReceiptTemplateEngine.swift # To-Do, Kitchen Ticket, Wi-Fi Guest Card, Blank Receipt
│   └── Transport/
│       ├── PrinterModels.swift
│       ├── PrinterTransportProtocol.swift
│       ├── MockPrinterTransport.swift  # Simulator mock with selectable health states
│       ├── TCPNetworkTransport.swift   # Network.framework raw TCP port 9100
│       ├── ExternalAccessoryTransport.swift # Bluetooth MFi (com.epson.escpos) on dedicated RunLoop thread
│       ├── PrinterDiscoveryService.swift    # Bonjour + bounded subnet scan + favorites
│       ├── PrinterDiagnosticsService.swift  # Live diagnostics + TM-m30 self-test guides
│       └── PrinterConnectionManager.swift   # Actor coordinating transports & serialized status polling
├── DesignSystem/LiquidGlass/     # Adaptive iOS 26 Liquid Glass + iOS 18 material fallbacks
├── Features/
│   ├── Onboarding/               # Guided 4-step Setup Flow (auto-detects connected TM-m30)
│   ├── Studio/                   # Print Studio, Note/Photo/QR/Template editors
│   ├── Discovery/                # Morphing Quick Connect popover, Discovery & Troubleshooter sheets
│   └── Settings/                 # Paper width, cut mode, dithering, code page, cash drawer
├── App/                          # GlassPrintApp, AppState, SharedAppGroupStore, HapticEngine, Assets
├── ShareExtension/               # Direct-print Share Sheet extension & SharedItemExtractor
├── ActionExtension/              # "Print with GlassPrint" Share Sheet Action menu (PDF & text files)
└── Tests/                        # Deterministic XCTest suite (runs on Linux SwiftPM and Xcode)
```

---

## Epson TM-m30 (M335B) Setup

### Paper & Hardware Defaults
- **80mm roll:** 576 dots (72 bytes/row), 48 chars/line (Font A), 64 chars/line (Font B)
- **58mm roll:** 420 dots (53 bytes/row), 35 chars/line (Font A), 46 chars/line (Font B)
- **Auto-cutter:** Partial cut (`GS V 66 0`) by default; configurable to Full cut (`GS V 65 0`)
- **Cash drawer:** `ESC p` Pin 2 or Pin 5

### Option A — LAN / Wi-Fi (TCP Port 9100)
1. Connect the TM-m30 to the same local network as your iPhone or iPad.
2. Allow **Local Network** access when GlassPrint prompts.
3. GlassPrint automatically browses Bonjour services (`_pdl-datastream._tcp`, `_printer._tcp`, `_http._tcp`) and also provides a bounded **Wi-Fi Subnet Scan** and **Manual IP & Port** entry (default port `9100`).

### Option B — Bluetooth MFi (`com.epson.escpos`)
1. Pair the printer in **iOS Settings → Bluetooth → TM-m30** (or trigger the in-app accessory picker inside **All Printers**).
2. Ensure the printer has Bluetooth interface enabled and is in pairing/discoverable mode.
3. GlassPrint opens an `EASession` using protocol `com.epson.escpos` on a dedicated `RunLoop` thread with paced chunked writes (`512–1024 B`) so large dithered images never overflow the printer buffer.

### Finding IP Address & Bluetooth Mode (Self-Test / Status Sheet)
- **Hardware Self-Test:** Power **OFF** → hold the **Feed** button while powering **ON** → release when printing starts. Press **Feed** once more to print the **Network Status Sheet** (IP address, subnet mask, gateway, DHCP).
- **Network Status Sheet Shortcut:** While powered **ON**, press and hold the rear **SW / Reset** button for ~3 seconds.

### Guided 4-Step Setup Flow
On first launch (and anytime via **Quick Connect → Setup Flow** or **Settings → Run Printer Setup Flow**), GlassPrint walks through:
1. **Welcome & Live Detection** — Automatically detects an already-connected Epson TM-m30 (Bluetooth MFi, saved LAN, or Simulator Mock) and shows live health status before you tap a button.
2. **Connect & Verify** — Pair Bluetooth MFi (`com.epson.escpos`), browse Bonjour / scan Wi-Fi subnet / enter IP:9100, and check live `DLE EOT 1..4` status or open the Troubleshooter.
3. **Paper Width, Cutter & Test Receipt** — Pick 80mm or 58mm, auto-cut mode, extra feed lines, dithering default, and print a test receipt.
4. **Share Sheet Menu Setup & Ready** — Pin **Print with GlassPrint** in the iOS Share Sheet actions list for one-tap PDF & text printing.

### Share Sheet Menu ("Print with GlassPrint")
GlassPrint ships both a **Share Extension** (`com.apple.share-services`) and an **Action Extension** (`com.apple.ui-services`, titled **Print with GlassPrint**) so PDFs and text files (`.txt`, `.md`, `.csv`, `.log`, `.json`, `.rtf`, etc.) can be printed straight from Files, Safari, Mail, or Notes:
1. Open a PDF or text file and tap **Share**.
2. Scroll down the actions list and select **Print with GlassPrint** *(tip: tap **Edit Actions… → + Print with GlassPrint** to pin it to your favorites)*.
3. GlassPrint auto-detects your connected TM-m30 (Bluetooth MFi first, then last saved / favorite LAN printer, then Simulator Mock), lets you pick PDF page range/dithering or text filename header/timestamp & 80mm/58mm width, and prints immediately or hands off to **GlassPrint Studio**.

### Simulator Testing
Enable **Simulator Mock Printer** in **All Printers** to test all flows and simulate `Online`, `Paper Near End`, `Paper Out`, `Cover Open`, `Error`, and `Offline` badges without hardware attached.

---

## Building & Sideloading the IPA via GitHub Actions

Because producing an Apple-signed `.ipa` requires a paid Apple Developer Program license (\$99/yr), the workflow [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) automatically builds **unsigned `.ipa` packages** on `macos-26` (Xcode 26) and publishes them to the **`latest` GitHub Release** (and as workflow artifacts for 30 days):

- **`GlassPrint-Unsigned.ipa`** — Full app + Share Extension + **Print with GlassPrint** PDF/Text Share Sheet Action Extension (**3 App IDs**; best for **Sideloadly**, **TrollStore**, **LiveContainer**, or paid signing).
- **`GlassPrint-ActionOnly-Unsigned.ipa`** — App + **Print with GlassPrint** PDF/Text Share Sheet Action Extension only (**2 App IDs**; best for free Apple ID sideloaders wanting the PDF/text share menu entry while saving an App ID).
- **`GlassPrint-SideloadLite-Unsigned.ipa`** — Standalone app without extensions (**1 App ID**; guaranteed to install with a free Apple ID via **AltStore** or **SideStore**).

If you ever add Apple Developer signing secrets (`BUILD_CERTIFICATE_BASE64`, `BUILD_PROVISION_PROFILE_BASE64`, `EXPORT_OPTIONS_PLIST_BASE64`, and optional `P12_PASSWORD`), the same workflow will also build and upload `GlassPrint-Signed.ipa`.

---

## Building on macOS (Xcode 26 & XcodeGen)

Open `GlassPrint.xcodeproj` directly in **Xcode 26** (or regenerate it anytime after editing `project.yml`):

```bash
# Optional: regenerate Xcode project from project.yml
brew install xcodegen
xcodegen generate

# Build for iOS Simulator
xcodebuild \
  -project GlassPrint.xcodeproj \
  -scheme GlassPrint \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  build

# Run unit tests
xcodebuild \
  -project GlassPrint.xcodeproj \
  -scheme GlassPrint \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  test
```

> **Signing & App Group:** Set your **Development Team** on `GlassPrint` (`com.glassprint.app`), `GlassPrintShareExtension` (`com.glassprint.app.ShareExtension`), and `GlassPrintActionExtension` (`com.glassprint.app.ActionExtension`), and confirm the App Group `group.com.glassprint.shared` is enabled for all three targets before deploying to a physical device. Add a `1024x1024` icon PNG to `App/Assets.xcassets/AppIcon.appiconset/` before archiving for release.

---

## Running Core Tests on Linux (SwiftPM)

`GlassPrintCore` is pure Foundation and builds under **Swift 6 strict concurrency** on Linux without UIKit or Network.framework:

```bash
swift build
swift build -c release
swift test
```

The exact same `Tests/` files compile inside both `GlassPrintCoreTests` (Linux SwiftPM) and `GlassPrintTests` (Xcode).
