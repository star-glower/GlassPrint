import Foundation

/// German (`Deutsch`) localization table and Epson TM-m30 (M335B / 112) hardware guidance.
public enum StringsDE {
    public static let table: [L10nKey: String] = [
        // Common actions
        .done: "Fertig",
        .cancel: "Abbrechen",
        .close: "Schließen",
        .clear: "Leeren",
        .delete: "Löschen",
        .save: "Speichern",
        .reset: "Zurücksetzen",
        .skip: "Überspringen",
        .back: "Zurück",
        .continueAction: "Weiter",
        .print: "Drucken",
        .printing: "Wird gedruckt…",
        .reprint: "Erneut drucken",
        .feedAndCut: "Vorschub & Schnitt",

        // Navigation & chrome
        .settings: "Einstellungen",
        .setupFlow: "Einrichtung",
        .troubleshoot: "Fehlerbehebung",
        .allPrinters: "Alle Drucker",
        .history: "Verlauf",
        .macros: "Makros",
        .paste: "Einsetzen",

        // Studio modes
        .modeNote: "Notiz",
        .modePhoto: "Foto",
        .modeQRLabel: "QR-Etikett",
        .modeTemplates: "Vorlagen",
        .modeCreative: "Kreativ",

        // Creative tools
        .toolDraw: "Zeichnen",
        .toolBanner: "Banner",
        .toolPuzzles: "Rätsel",
        .toolCalendar: "Kalender",
        .toolFiles: "Dateien",
        .toolLabels: "Etiketten",

        // Print cart, presets, document scan & shortcuts
        .cart: "Druckkorb",
        .addToCart: "In den Druckkorb",
        .myPresets: "Meine Presets",
        .savePreset: "Preset speichern",
        .docScan: "Dokumentenscan",
        .shortcuts: "Kurzbefehle",

        // Language & onboarding
        .languageTitle: "Sprache",
        .languageSubtitle: "Wähle die Sprache für App und Thermodruck.",
        .chooseLanguage: "Sprache wählen",
        .startPrinting: "Drucken starten",
        .alreadyConnectedTitle: "Drucker bereits verbunden",
        .chooseDifferentPrinter: "Anderen Drucker wählen",
        .continueWithConnected: "Mit verbundenem Drucker fortfahren",

        // Connection & health status
        .notConnected: "Nicht verbunden",
        .connecting: "Verbinde…",
        .statusOnline: "Online",
        .statusPaperNearEnd: "Papier fast leer",
        .statusPaperOut: "Kein Papier",
        .statusCoverOpen: "Abdeckung offen",
        .statusError: "Druckerfehler",
        .statusOffline: "Offline",
        .statusDisconnected: "Getrennt",

        // Share extension & quick actions
        .printImmediately: "Sofort drucken",
        .openInStudio: "Im Studio öffnen"
    ]

    public static let selfTestSteps: [LocalizedTroubleshootingStep] = [
        LocalizedTroubleshootingStep(
            id: 1,
            title: "TM-m30 ausschalten",
            detail: "Schalte deinen Epson TM-m30 (M335B / 112) über den vorderen Netzschalter aus und warte, bis alle Status-LEDs erloschen sind.",
            icon: "power"
        ),
        LocalizedTroubleshootingStep(
            id: 2,
            title: "Feed beim Einschalten halten",
            detail: "Halte die vordere Feed-Taste gedrückt und drücke dann kurz den Netzschalter, während du Feed weiter gedrückt hältst.",
            icon: "hand.tap.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 3,
            title: "Für Selbsttest loslassen",
            detail: "Lasse die Feed-Taste los, sobald der Druck beginnt. Der Selbsttest-Beleg zeigt Firmware-Version, Schnittstellentyp, Bluetooth-Adresse und Betriebsmodus.",
            icon: "doc.text.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 4,
            title: "Feed erneut drücken für Netzwerkstatus",
            detail: "Drücke die Feed-Taste nach dem Selbsttest noch einmal, um das Netzwerkstatusblatt zu drucken (IP-Adresse, Subnetzmaske, Gateway und DHCP-Status).",
            icon: "network"
        )
    ]

    public static let statusSheetSteps: [LocalizedTroubleshootingStep] = [
        LocalizedTroubleshootingStep(
            id: 1,
            title: "Strom & Papierrolle prüfen",
            detail: "Lasse den TM-m30 eingeschaltet, mit eingelegtem 80-mm- oder 58-mm-Thermopapier und fest verschlossener Abdeckung.",
            icon: "checkmark.circle.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 2,
            title: "Hintere SW-Taste 3 Sekunden halten",
            detail: "Entferne bei Bedarf die hintere Kabelabdeckung und halte die versenkte SW-Taste neben den Ethernet-/USB-Anschlüssen mit einem Stift oder einer Büroklammer ca. 3 Sekunden gedrückt, dann loslassen. Nicht länger als 10 Sekunden halten, um kein Zurücksetzen auszulösen.",
            icon: "pin.circle.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 3,
            title: "IP- & Bluetooth-Modus ablesen",
            detail: "Entnimm das gedruckte Statusblatt mit der aktuellen Ethernet-/WLAN-IP-Adresse, Subnetzmaske, dem Gateway und dem Bluetooth-Kopplungsmodus und gib die Werte in GlassPrint ein.",
            icon: "printer.fill"
        )
    ]
}
