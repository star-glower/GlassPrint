import Foundation

/// English (`en`) string table and Epson TM-m30 (M335B) troubleshooting steps.
public enum StringsEN {
    public static let table: [L10nKey: String] = [
        .done: "Done",
        .cancel: "Cancel",
        .close: "Close",
        .clear: "Clear",
        .delete: "Delete",
        .save: "Save",
        .reset: "Reset",
        .skip: "Skip",
        .back: "Back",
        .continueAction: "Continue",
        .print: "Print",
        .printing: "Printing…",
        .reprint: "Reprint",
        .feedAndCut: "Feed & Cut",
        .settings: "Settings",
        .setupFlow: "Setup Flow",
        .troubleshoot: "Troubleshoot",
        .allPrinters: "All Printers",
        .history: "History",
        .macros: "Macros",
        .paste: "Paste",

        .modeNote: "Note",
        .modePhoto: "Photo",
        .modeQRLabel: "QR/Label",
        .modeTemplates: "Templates",
        .modeCreative: "Creative",

        .toolDraw: "Draw",
        .toolBanner: "Banner",
        .toolPuzzles: "Puzzles",
        .toolCalendar: "Calendar",
        .toolFiles: "Files",
        .toolLabels: "Labels",

        .languageTitle: "Language",
        .languageSubtitle: "Choose your interface and thermal printing language",
        .chooseLanguage: "Choose Language",
        .startPrinting: "Start Printing",
        .alreadyConnectedTitle: "Already Connected",
        .chooseDifferentPrinter: "Choose Different Printer",
        .continueWithConnected: "Continue with Connected Printer",

        .notConnected: "Not Connected",
        .connecting: "Connecting…",
        .statusOnline: "Online",
        .statusPaperNearEnd: "Paper Low",
        .statusPaperOut: "Paper Out",
        .statusCoverOpen: "Cover Open",
        .statusError: "Printer Error",
        .statusOffline: "Offline",
        .statusDisconnected: "Disconnected",

        .printImmediately: "Print Immediately",
        .openInStudio: "Open in Studio",

        .cart: "Cart",
        .addToCart: "Add to Cart",
        .myPresets: "My Presets",
        .savePreset: "Save Preset",
        .docScan: "Doc Scan",
        .shortcuts: "Shortcuts"
    ]

    public static let selfTestSteps: [LocalizedTroubleshootingStep] = [
        LocalizedTroubleshootingStep(
            id: 1,
            title: "Power OFF the TM-m30",
            detail: "Turn off your Epson TM-m30 (M335B / 112) using the front power button and wait until all status LEDs turn off.",
            icon: "power"
        ),
        LocalizedTroubleshootingStep(
            id: 2,
            title: "Hold Feed While Powering ON",
            detail: "Press and hold the front Feed button, then press and release the Power button while continuing to hold Feed.",
            icon: "hand.tap.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 3,
            title: "Release to Print Self-Test",
            detail: "Release the Feed button as soon as printing starts. The Self-Test sheet lists firmware version, interface type, Bluetooth address, and mode.",
            icon: "doc.text.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 4,
            title: "Press Feed Once More for Network Sheet",
            detail: "While the printer waits after the Self-Test, press the Feed button once more to print the Network Status Sheet (IP address, subnet mask, gateway, and DHCP state).",
            icon: "network"
        )
    ]

    public static let statusSheetSteps: [LocalizedTroubleshootingStep] = [
        LocalizedTroubleshootingStep(
            id: 1,
            title: "Confirm Power & Paper Roll",
            detail: "Leave the TM-m30 powered ON with 80mm or 58mm thermal paper loaded and the cover latched firmly closed.",
            icon: "checkmark.circle.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 2,
            title: "Hold Rear SW Button for 3 Seconds",
            detail: "Remove the rear cable cover if attached and locate the recessed SW button beside the Ethernet/USB ports. Press and hold it with a pen tip or paperclip for about 3 seconds, then release — do not hold longer than 10 seconds to avoid resetting settings.",
            icon: "pin.circle.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 3,
            title: "Read IP & Bluetooth Mode Sheet",
            detail: "Collect the printed Status Sheet showing the current Ethernet/Wi-Fi IP address, subnet mask, gateway, and Bluetooth pairing mode so you can enter it in GlassPrint.",
            icon: "printer.fill"
        )
    ]
}
