# GlassPrint

> Made by **StarGlower** ([`@star-glower`](https://github.com/star-glower))

Native SwiftUI thermal receipt printing studio for the **Epson TM-m30 (Model M335B, variant 112)** — built with **pure ESC/POS** over raw TCP/9100 and Bluetooth MFi (`ExternalAccessory`), with **zero proprietary vendor SDKs**.

Designed for **iOS 26 Liquid Glass** with graceful `#available(iOS 26.0, *)` fallbacks on **iOS 18+**, strict **Swift 6 concurrency**, a guided **4-step Setup Flow**, an iOS **Share Extension**, and a **"Print with GlassPrint"** Share Sheet **Action Extension** for PDF & text files.

---

## Architecture Overview

```text
GlassPrint/
├── Package.swift                 # Cross-platform SwiftPM package (GlassPrintCore + tests)
├── project.yml                   # XcodeGen specification (App, Share & Action Extensions, Tests)
├── SIDELOADING.md                # Unsigned IPA & 3rd-party signer guide (ESign, Feather, Sideloadly, TrollStore)
├── GlassPrint.xcodeproj/         # Generated Xcode project
├── PrinterCore/
│   ├── ESCPOS/                   # Pure Foundation ESC/POS engine (Linux + iOS)
│   │   ├── ESCPOSConstants.swift       # Paper widths, 5 dithering modes, PrintDarkness gamma
│   │   ├── DitheringEngine.swift       # Atkinson, Floyd-Steinberg, Bayer 4×4, Sierra Lite, Threshold + gamma/rotate
│   │   ├── RasterEncoder.swift         # Band-sliced GS v 0 raster output
│   │   ├── UIImageRasterBridge.swift   # UIKit / PDFKit / Photobooth / ImageRenderer bridge (#if canImport(UIKit))
│   │   ├── QRAndBarcodeBuilder.swift   # GS ( k QR (Wi-Fi, URL, Text, vCard 3.0) & GS k barcodes
│   │   ├── TextLayoutEngine.swift      # Wrapping, columns, Markdown-lite, CP437/WPC1252/CP858/PC866/UTF-8
│   │   ├── ESCPOSBuilder.swift         # Single & multi-copy ESC/POS builder (1...10 copies)
│   │   ├── ESCPOSStatusParser.swift    # Real-time DLE EOT 1..4 parser (fixed-bit validation)
│   │   ├── ReceiptTemplateEngine.swift # 10 built-in receipt templates + drawing/photobooth/test slips
│   │   ├── ThermalPuzzleEngine.swift   # Sudoku, Word Search, Maze, Battleship, Dots & Boxes, Tic-Tac-Toe, Cryptogram
│   │   ├── ThermalCalendarEngine.swift # Monthly calendar, weekly planner, bill split, fortunes, trivia & conversation slips
│   │   ├── ThermalBannerEngine.swift   # Rotated oversized thermal banners
│   │   └── ThermalLabelEngine.swift    # Storage Box, Fridge Expiry, Name Badge & Tear-Off Tickets
│   ├── Localization/             # English, German & Russian UI + thermal strings (L10n, EN/DE/RU)
│   ├── Storage/                  # CustomPresetStore, PrintCartStore, GlassPrintDeepLink, ClipboardDetector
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
│   ├── Studio/                   # Print Studio, Note/Photo/QR/Template editors, DocumentScannerView & Quick Hardware Macros
│   ├── Creative/                 # Creative Suite: Draw, Banner, Puzzles, Calendar, Label Maker & Files import
│   ├── Cart/                     # Batch Print Cart sheet (reorder, copy count, Cut-Each / Continuous Roll)
│   ├── History/                  # Print History sheet (last 25 jobs, search & one-tap reprint)
│   ├── Discovery/                # Morphing Quick Connect popover, Discovery & Troubleshooter sheets
│   └── Settings/                 # Paper width, cut mode, dithering, Print Darkness, code page, cash drawer
├── App/                          # GlassPrintApp, GlassPrintShortcuts, AppState, PrintHistoryStore, ClipboardPrintHelper, SharedAppGroupStore, HapticEngine, Assets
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

### Languages & Thermal Character Encoding (v2.1)
GlassPrint supports **English**, **Deutsch (German)**, and **Русский (Russian)** across the entire Studio, Creative Suite, Setup Flow, Settings, Troubleshooter, Print History, Quick Hardware Macros, and Share/Action extensions:
- **Live language switcher:** Choose your language on **Setup Step 1**, in **Settings → Language**, or via the compact globe menu inside the **Share / Action Extension**. Switching updates UI copy, locale-aware dates, default notes/banners, Word Search grids, calendar/planner labels, and fortune slips immediately.
- **Smart thermal code pages:**
  - **Russian (`RU`):** automatically switches to **PC866 Cyrillic** (`ESC t 17`, unless you already selected **UTF-8**) so Cyrillic text prints accurately on the TM-m30 M335B.
  - **German (`DE`) & English (`EN`):** uses **WPC1252** (`ESC t 16`) for crisp umlauts (`ä ö ü Ä Ö Ü ß`), `€`, and Western punctuation (switching back automatically from PC866).
  - **UTF-8 (`FS ( C`):** supported anytime in **Settings → Code Page** for mixed-script receipts.

### What's New in GlassPrint v2.2
- **Custom Presets (JSON Import/Export):** Save any receipt or studio configuration as a reusable preset, pin favorites, rename, duplicate, and export/import JSON collections cleanly (with automatic UUID deduplication on import).
- **Batch Print Cart:** Queue multiple jobs from Studio, reorder or adjust copies (`1×–10×`), and print them all in one batch using **Cut After Each** or **Continuous Roll** (dotted separators with a single trailing cut). Includes live progress plus Pause/Retry/Skip error recovery.
- **Label Maker (`Creative → Labels`):** 4 purpose-built thermal label templates — **Storage Box** (with QR & fragile/this-side-up icons), **Fridge Expiry** (`bestByDate` + allergens), **Name Badge** (double-size + QR), and **Tear-Off Tickets** (sequential `#001..#020` serials with `8<` cut guides).
- **VisionKit Document Scanner:** Capture paper receipts and documents straight into Studio with uneven-shadow normalization, contrast boost, and sharpen filtering before thermal dithering.
- **6 New Games & Fun Slips:** **Battleship** (two-player grids + `8<` tear-off), **Dots & Boxes**, **Tic-Tac-Toe 6-pack**, **Cryptograms** (EN/DE/RU zero fixed points + solution key), **Trivia Cards** (fold-to-reveal answers), and **Would You Rather / Conversation Prompts**.
- **Apple Shortcuts & `glassprint://` Automations:** Native `AppIntents` plus deep links (`share`, `setup`, `feed`, `note`, `qr`, `banner`, `fortune`, `puzzle`) with optional `autoprint`, `queue`, and `timestamp` parameters (auto-print gated safely behind Settings).

### What's New in GlassPrint v2
- **Creative Suite (`Creative` tab):**
  - **Draw** — Freehand doodle canvas exported directly as a crisp thermal bitmap.
  - **Banner** — Oversized sideways thermal banners rotated cleanly onto the paper roll.
  - **Puzzles** — Printable Sudoku, Word Search, and Maze slips with optional solution sections.
  - **Calendar & Fun** — Monthly calendar, weekly planner, bill split calculator, and fortune slips.
  - **Files** — In-app PDF & text/RTF file importer (`.pdf`, `.txt`, `.md`, `.csv`, `.json`, `.rtf`, etc.) with page range and dithering controls — great even when sideloading the extension-free IPA.
- **10 Built-In Receipt Templates** — Ready-to-print presets for todos, tickets, Wi-Fi cards, receipts, and more.
- **5 Dithering Algorithms & Print Darkness** — `Atkinson`, `Floyd-Steinberg`, `Bayer 4×4`, `Sierra Lite`, and `Threshold`, plus `PrintDarkness` gamma presets (`Light`, `Normal`, `Dark`, `Extra Crisp`) for photos, PDFs, and drawings.
- **Photo & QR Upgrades** — Photobooth strip mode with optional sprocket borders and **vCard 3.0 Contact QR** codes.
- **Print History** — Automatically stores the last 25 jobs in Application Support with search, metadata, swipe-to-delete, and one-tap **Reprint** (works even without App Group entitlements).
- **Quick Hardware Macros** — One-tap feed 3/6 lines, partial/full cut, feed & cut, width calibration ruler, test page, cash drawer kick, quick darkness selector, and multi-copy printing (`1×–10×`).
- **Clipboard Paste** — Quickly import copied images, URLs, or text directly into Studio via **Paste from Clipboard**.

### Simulator Testing
Enable **Simulator Mock Printer** in **All Printers** to test all flows and simulate `Online`, `Paper Near End`, `Paper Out`, `Cover Open`, `Error`, and `Offline` badges without hardware attached.

---

## Building & Sideloading Unsigned IPAs via GitHub Actions

The workflow [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) builds **unsigned `.ipa` packages** on `macos-26` (Xcode 26) and publishes them to the **`latest` GitHub Release** (and as workflow artifacts for 30 days) — ready for your preferred 3rd-party iOS signer:

- **`GlassPrint-Unsigned.ipa`** — Full app + Share Extension + **Print with GlassPrint** PDF/Text Share Sheet Action Extension (**3 App IDs**; best for **TrollStore**, **LiveContainer**, or signers supporting extensions).
- **`GlassPrint-ActionOnly-Unsigned.ipa`** — App + **Print with GlassPrint** PDF/Text Share Sheet Action Extension only (**2 App IDs**; saves 1 App ID while keeping the PDF/text share menu entry).
- **`GlassPrint-SideloadLite-Unsigned.ipa`** — Standalone app without extensions (**1 App ID**; best for free Apple IDs or signers that strip extensions — use **Creative → Files** for PDF/text printing).

For detailed **ESign, Feather, KSign, Scarlet, Sideloadly, SideStore, AltStore, and TrollStore** tips (including keeping Bluetooth MFi `com.epson.escpos` working after re-signing), read [**`SIDELOADING.md`**](SIDELOADING.md).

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

> **Signing & App Group:** Set your **Development Team** on `GlassPrint` (`com.glassprint.app`), `GlassPrintShareExtension` (`com.glassprint.app.ShareExtension`), and `GlassPrintActionExtension` (`com.glassprint.app.ActionExtension`), and confirm the App Group `group.com.glassprint.shared` is enabled for all three targets before deploying to a physical device.

---

## Running Core Tests on Linux (SwiftPM)

`GlassPrintCore` is pure Foundation and builds under **Swift 6 strict concurrency** on Linux without UIKit or Network.framework:

```bash
swift build
swift build -c release
swift test
```

The exact same `Tests/` files compile inside both `GlassPrintCoreTests` (Linux SwiftPM) and `GlassPrintTests` (Xcode).

---

## Credits

Made by **StarGlower** ([`@star-glower`](https://github.com/star-glower)).
