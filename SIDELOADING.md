# Sideloading GlassPrint (Unsigned `.ipa` Guide)

Practical guide for installing GlassPrint's **unsigned `.ipa` packages** with popular 3rd-party iOS signers — with zero paid Apple Developer account required.

---

## Why GlassPrint Ships Unsigned IPAs Only

Producing an Apple-signed `.ipa` requires a paid **Apple Developer Program** membership (**$99/year**). To keep GlassPrint free and open to install on your own device without relying on a maintainer's paid certificate, [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) builds **unsigned Release `.ipa` packages** on `macos-26` (Xcode 26) with `CODE_SIGNING_ALLOWED=NO` and publishes them automatically to both immutable versioned releases (e.g., **`v2.2.0`**, build `6`, with versioned filenames like `GlassPrint-2.2.0-SideloadLite-Unsigned.ipa`) and the **`latest` GitHub Release** (plus 30-day workflow artifacts).

You re-sign the `.ipa` locally using your own free Apple ID, signing certificate (`.p12` + `.mobileprovision`), or TrollStore.

---

## Choosing the Right `.ipa` Variant

Every extension embedded inside an `.ipa` has its own bundle identifier and consumes an **App ID** when signed with an Apple ID. GlassPrint ships three variants so you only pay the App ID cost you actually need:

| Package | App IDs | Bundle Identifiers Included | What's Inside | Best For |
| :--- | :---: | :--- | :--- | :--- |
| **`GlassPrint-Unsigned.ipa`** | **3** | `com.glassprint.app`<br>`com.glassprint.app.ShareExtension`<br>`com.glassprint.app.ActionExtension` | Full app + **Share Extension** + **Print with GlassPrint** PDF/Text Action Extension | **TrollStore**, paid/enterprise certs (`.p12`), **LiveContainer**, or free **Sideloadly** with room to spare |
| **`GlassPrint-ActionOnly-Unsigned.ipa`** | **2** | `com.glassprint.app`<br>`com.glassprint.app.ActionExtension` | Main app + **Print with GlassPrint** PDF/Text Action Extension (`ShareExtension` removed) | **Sideloadly**, **SideStore**, or **AltStore** when you want PDF/text Share Sheet printing while saving 1 App ID |
| **`GlassPrint-SideloadLite-Unsigned.ipa`** | **1** | `com.glassprint.app` | Standalone app only (`PlugIns/` removed) | **SideStore**, **AltStore**, or **Sideloadly** on tight free Apple ID budgets, or any signer that struggles with extensions |

> [!TIP]
> **Missing the Share/Action extensions? Use in-app File Import!**
> If you choose **`GlassPrint-SideloadLite-Unsigned.ipa`** — or your 3rd-party signer strips the embedded `.appex` extensions — you can still print PDFs and text files (`.txt`, `.md`, `.csv`, `.log`, `.json`, `.rtf`, etc.) directly inside GlassPrint via **`Creative → Import PDF/Text`**.

> [!NOTE]
> **All `v2.2.0` (build `6`) features work unsigned with zero paid entitlements.**
> **Apple Shortcuts (`AppIntents`)**, **VisionKit Doc Scan**, **Custom Presets (JSON import/export)**, **Label Maker**, **New Games/Fun**, and **Batch Print Cart** all run cleanly on unsigned sideloaded **`GlassPrint-2.2.0-SideloadLite-Unsigned.ipa`** builds — no App Group or paid developer entitlement is required.

### App IDs, Entitlements & Keys at a Glance

- **Main App (`GlassPrint`)**: `com.glassprint.app` — URL scheme `glassprint://`
- **Share Extension (`GlassPrintShareExtension`)**: `com.glassprint.app.ShareExtension` (`com.apple.share-services`)
- **Action Extension (`GlassPrintActionExtension`)**: `com.glassprint.app.ActionExtension` (`com.apple.ui-services`, displayed as **Print with GlassPrint**)
- **App Group entitlement** (all 3 targets): `com.apple.security.application-groups` → `group.com.glassprint.shared`
- **MFi Bluetooth protocol** (all 3 `Info.plist` files): `UISupportedExternalAccessoryProtocols` → `com.epson.escpos`

---

## Tips by 3rd-Party Signer

### WSF Portal / Feather (`v2.2.0`, Build `6`)

- **Recommended download & import path:** Download the immutable versioned **`GlassPrint-2.2.0-SideloadLite-Unsigned.ipa`** directly in **Safari**, save it to **Files**, then open **Feather / WSF Portal** and tap **`+ → Import File`**. Avoid stale `latest` downloads or interrupted in-app URL fetches.
- **Replacing a broken older entry:** If a previous GlassPrint entry showed **`Identifier: Unknown`**, a blank name (`""`), or a white square icon, **swipe-delete that broken entry from your `Unsigned` library first** before importing `v2.2.0`.
- **What `v2.1.1+` fixes for WSF Portal / Feather:**
  - **Clean stripped Release archive** — built with `xcodebuild archive`, stripped cleanly, and free of coverage instrumentation (`__LLVM_COV`).
  - **Metadata-first ZIP ordering** — `Payload/GlassPrint.app/Info.plist`, `PkgInfo`, and `AppIcon*.png` are packaged before the main executable, with no Info-ZIP `UT`/`ux` extra fields and normalized `0755`/`0644` permissions.
  - **Standard uncrushed PNG icons** — 3-slot `universal`, `dark`, and `tinted` `AppIcon.appiconset` with standard `IHDR` PNG files (no `CgBI` crushing).
  - **Sideload settings persistence** — language, setup state, and saved favorites now reliably persist in `UserDefaults.standard` when the App Group entitlement is stripped or unavailable.
- **Keep Bluetooth MFi intact:** Leave `UISupportedExternalAccessoryProtocols` (`com.epson.escpos`) and `NSBluetoothAlwaysUsageDescription` untouched during signing.

### ESign / Feather / KSign / Scarlet (`.p12` + `.mobileprovision` certs)

- **Extensions (`PlugIns/*.appex`):** Keep the bundle extensions if your signing certificate and provisioning profile support multiple App IDs (or a wildcard profile that covers nested bundle IDs).
- **Keep `Info.plist` MFi keys intact:** Do **not** strip or overwrite `UISupportedExternalAccessoryProtocols` (`com.epson.escpos`), `NSBluetoothAlwaysUsageDescription`, `NSLocalNetworkUsageDescription`, or `NSBonjourServices` in your signer's plist editor/options.
- **App Group (`group.com.glassprint.shared`):**
  - If your `.p12` profile supports App Groups, make sure the signer **remaps/matches** `com.apple.security.application-groups` identically across the host app and any kept extensions (for example, matching the profile's own App Group ID if your signer rewrites bundle IDs).
  - If your signer strips App Groups or omits the entitlement, the **main app still launches and works normally** — [`App/SharedAppGroupStore.swift`](App/SharedAppGroupStore.swift) automatically falls back to `UserDefaults.standard`. However, **Share/Action extensions need a matching App Group** to see your saved printer endpoint, favorites, and settings from the main app.
- **If extensions fail to sign or crash on launch:** Remove the Share/Action extensions inside your signer (e.g., toggle off extensions / remove `PlugIns`) — or install **`GlassPrint-SideloadLite-Unsigned.ipa`** instead — and use **`Creative → Import PDF/Text`** in the app.
- **Bundle ID changes:** If you customize the bundle ID during signing, keep the `glassprint` URL scheme intact so extension-to-app handoffs continue to resolve.
- **Trust & Developer Mode:** On iOS 16+, make sure **Settings → Privacy & Security → Developer Mode** is enabled if required by your certificate type, and trust the enterprise/distribution profile under **Settings → General → VPN & Device Management**.

### Sideloadly

- **Entitlement handling:** Sideloadly automatically strips unsupported entitlements (such as `com.apple.security.application-groups`) cleanly during signing, so no manual plist editing is needed.
- **Recommended variant:** Free Apple IDs have strict **3-active-app / tight App ID limits** and a **7-day signing expiration** (remember: each embedded extension counts as its own App ID).
  - Pick **`GlassPrint-ActionOnly-Unsigned.ipa`** (**2 App IDs**) if you want the **Print with GlassPrint** PDF/text Share Sheet menu entry.
  - Pick **`GlassPrint-SideloadLite-Unsigned.ipa`** (**1 App ID**) if you want the fewest App IDs used and fastest, most reliable re-signing.
- **Keep `Info.plist` keys intact:** Avoid enabling aggressive plist-stripping tweaks that remove `UISupportedExternalAccessoryProtocols` or permission usage descriptions.
- **App Group note:** On a free Apple ID, Sideloadly strips `group.com.glassprint.shared`. The main app falls back safely to standard `UserDefaults`, while an extension may not see the main app's saved LAN printer — Bluetooth MFi still auto-detects connected `com.epson.escpos` accessories directly.
- **Refreshing:** Re-sign with Sideloadly (or enable Wi-Fi auto-refresh) every **7 days** before the free profile expires.

### SideStore / AltStore

- **Recommended variant:** Check how many App IDs you have left before importing:
  - Choose **`GlassPrint-SideloadLite-Unsigned.ipa`** (**1 App ID**) for the safest install on a free Apple ID — especially if you already have other apps consuming App IDs.
  - Choose **`GlassPrint-ActionOnly-Unsigned.ipa`** (**2 App IDs**) if you have at least 2 App IDs available and want **Print with GlassPrint** in the Share Sheet.
- **Extension prompt:** If SideStore or AltStore asks whether to **Keep App Extensions** or **Remove App Extensions**, choose **Remove App Extensions** whenever you are low on App IDs or hit a provisioning error, then use **`Creative → Import PDF/Text`** inside the main app.
- **App Group & refresh:** Both tools handle stripping/remapping App Groups automatically for free Apple IDs. Refresh the app before the **7-day** expiration (over Wi-Fi with SideStore or AltServer).

### TrollStore

- **Recommended variant:** Install **`GlassPrint-Unsigned.ipa`** directly!
- **Why it's the best experience:** TrollStore uses permanent signing (no 7-day refresh and no free Apple ID / App ID cap), preserves both **`GlassPrintShareExtension.appex`** and **`GlassPrintActionExtension.appex`**, keeps **`group.com.glassprint.shared`** working across all three targets, and leaves **`com.epson.escpos`** intact out of the box.

> **LiveContainer note:** If you run GlassPrint inside LiveContainer, **`GlassPrint-Unsigned.ipa`** or **`GlassPrint-SideloadLite-Unsigned.ipa`** can be imported directly; extensions do not run outside the container, so use **`Creative → Import PDF/Text`** for PDF and text files.

---

## Troubleshooting: Bluetooth MFi (`com.epson.escpos`) Stops Working After Re-Signing

If your paired Epson TM-m30 shows up in **iOS Settings → Bluetooth** or worked before re-signing, but GlassPrint no longer detects or connects to it over Bluetooth MFi, check these items in order:

1. **Verify `UISupportedExternalAccessoryProtocols` is still intact**
   - Open your re-signed `.ipa` and make sure `Info.plist` still declares:
     ```xml
     <key>UISupportedExternalAccessoryProtocols</key>
     <array>
         <string>com.epson.escpos</string>
     </array>
     ```
   - This key lives in [`App/Info.plist`](App/Info.plist) (and also in [`ShareExtension/Info.plist`](ShareExtension/Info.plist) and [`ActionExtension/Info.plist`](ActionExtension/Info.plist) if you keep extensions).
   - Without `com.epson.escpos`, iOS hides the TM-m30 from `EAAccessoryManager` and refuses to open an `EASession`.

2. **Verify `NSBluetoothAlwaysUsageDescription` is still intact**
   - Confirm `NSBluetoothAlwaysUsageDescription` is present and non-empty in `Info.plist`.
   - iOS requires this description string to prompt for and allow Bluetooth access.

3. **Check your signer's plist/patching options**
   - Some 3rd-party signers have toggles that rewrite, sanitize, or strip `Info.plist` entries during bundle-ID or permission edits.
   - Disable any option that drops "unused" `Info.plist` keys, or re-sign cleanly from the unmodified release `.ipa`.

4. **Confirm iOS Bluetooth pairing & app permission**
   - Make sure the TM-m30 is paired in **iOS Settings → Bluetooth** (or pair it via the main GlassPrint app's **All Printers** accessory picker — iOS does not allow the Bluetooth picker inside Share/Action extensions).
   - Confirm **iOS Settings → GlassPrint → Bluetooth** is switched **ON**.
   - Check that the TM-m30's Bluetooth interface is enabled and not currently held by another phone/tablet session.

5. **Inspect the re-signed `.ipa` directly (optional)**
   - On **macOS**:
     ```bash
     unzip -p /path/to/GlassPrint-resigned.ipa "Payload/GlassPrint.app/Info.plist" | plutil -p - | grep -A 3 -E "UISupportedExternalAccessoryProtocols|NSBluetoothAlwaysUsageDescription|NSLocalNetworkUsageDescription"
     ```
   - On **Linux or macOS** (Python 3):
     ```bash
     python3 - <<'EOF'
     import plistlib, zipfile
     with zipfile.ZipFile("/path/to/GlassPrint-resigned.ipa") as z:
         p = plistlib.loads(z.read("Payload/GlassPrint.app/Info.plist"))
     for k in ("UISupportedExternalAccessoryProtocols", "NSBluetoothAlwaysUsageDescription", "NSLocalNetworkUsageDescription", "NSBonjourServices"):
         print(f"{k}: {p.get(k)}")
     EOF
     ```

6. **Need to print right now? Use LAN / Wi-Fi TCP Port 9100**
   - Raw **LAN / Wi-Fi printing over TCP port `9100` requires zero special MFi entitlements** and does not depend on `UISupportedExternalAccessoryProtocols` or `com.epson.escpos`.
   - Just allow **Local Network** access when prompted (`NSLocalNetworkUsageDescription`), and enter your TM-m30's IP address on port `9100` (keep `NSBonjourServices` with `_pdl-datastream._tcp`, `_printer._tcp`, and `_http._tcp` intact if you also want automatic Bonjour discovery).

---

## Fallback If Your Signer Strips Share / Action Extensions

You do **not** need the Share Extension or Action Extension to print files:

- Open GlassPrint and go to **`Creative → Import PDF/Text`**.
- Pick any PDF or text file (`.txt`, `.md`, `.csv`, `.log`, `.json`, `.rtf`, etc.) from Files/iCloud Drive.
- Preview, choose dithering/paper width (**80mm** or **58mm**), and print directly from the main app.

If you *do* install a build with `GlassPrintActionExtension` (**Full** or **ActionOnly**), pin it for one-tap access: open any PDF/text file → **Share** → scroll to **Edit Actions…** → tap **+** next to **Print with GlassPrint**.

---

## Quick Post-Install Checklist

- [ ] **Local Network** enabled (**iOS Settings → GlassPrint → Local Network**) for Wi-Fi/LAN discovery and TCP/9100 printing.
- [ ] **Bluetooth** enabled (**iOS Settings → GlassPrint → Bluetooth**) for paired TM-m30 MFi printers.
- [ ] **Camera / Photos** enabled if you plan to capture or print photos.
- [ ] Run the guided **Setup Flow** (or **Quick Connect → Test Print**) to confirm live status and cut behavior.
- [ ] If using extensions on a `.p12` signer, verify the **App Group** (`group.com.glassprint.shared`) matches across all targets — otherwise fall back to **`Creative → Import PDF/Text`**.
