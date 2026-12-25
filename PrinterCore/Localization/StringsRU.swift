import Foundation

/// Russian (`Русский`) localization table and TM-m30 (M335B / 112) troubleshooting guides.
public enum StringsRU {
    public static let table: [L10nKey: String] = [
        // Common actions (10)
        .done: "Готово",
        .cancel: "Отмена",
        .close: "Закрыть",
        .clear: "Очистить",
        .delete: "Удалить",
        .save: "Сохранить",
        .reset: "Сбросить",
        .skip: "Пропустить",
        .back: "Назад",
        .continueAction: "Продолжить",

        // Printing & navigation (11)
        .print: "Печать",
        .printing: "Печать…",
        .reprint: "Повторить",
        .feedAndCut: "Протяжка и отрез",
        .settings: "Настройки",
        .setupFlow: "Мастер настройки",
        .troubleshoot: "Диагностика",
        .allPrinters: "Все принтеры",
        .history: "История",
        .macros: "Макросы",
        .paste: "Вставить",

        // Studio modes (5)
        .modeNote: "Заметка",
        .modePhoto: "Фото",
        .modeQRLabel: "QR-метка",
        .modeTemplates: "Шаблоны",
        .modeCreative: "Творчество",

        // Creative tools (6)
        .toolDraw: "Рисовать",
        .toolBanner: "Баннер",
        .toolPuzzles: "Головоломки",
        .toolCalendar: "Календарь",
        .toolFiles: "Файлы",
        .toolLabels: "Этикетки",

        // Language & onboarding (7)
        .languageTitle: "Язык",
        .languageSubtitle: "Выберите язык интерфейса и термопечати",
        .chooseLanguage: "Выберите язык",
        .startPrinting: "Начать печать",
        .alreadyConnectedTitle: "Принтер уже подключён",
        .chooseDifferentPrinter: "Выбрать другой принтер",
        .continueWithConnected: "Продолжить с этим принтером",

        // Connection & health statuses (9)
        .notConnected: "Не подключён",
        .connecting: "Подключение…",
        .statusOnline: "В сети",
        .statusPaperNearEnd: "Мало бумаги",
        .statusPaperOut: "Нет бумаги",
        .statusCoverOpen: "Открыта крышка",
        .statusError: "Ошибка",
        .statusOffline: "Не в сети",
        .statusDisconnected: "Отключён",

        // Share extension actions (2)
        .printImmediately: "Печатать сразу",
        .openInStudio: "Открыть в студии",

        // v2.2 Print Cart, Presets, Doc Scan & Shortcuts (6)
        .cart: "Корзина",
        .addToCart: "В корзину",
        .myPresets: "Мои пресеты",
        .savePreset: "Сохранить пресет",
        .docScan: "Скан документа",
        .shortcuts: "Команды"
    ]

    public static let selfTestSteps: [LocalizedTroubleshootingStep] = [
        LocalizedTroubleshootingStep(
            id: 1,
            title: "Выключите TM-m30",
            detail: "Выключите Epson TM-m30 (M335B / 112) кнопкой питания на передней панели и дождитесь, пока погаснут все индикаторы.",
            icon: "power"
        ),
        LocalizedTroubleshootingStep(
            id: 2,
            title: "Удерживайте Feed при включении",
            detail: "Зажмите кнопку подачи бумаги (Feed) на передней панели, затем нажмите и отпустите кнопку питания, продолжая удерживать Feed.",
            icon: "hand.tap.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 3,
            title: "Отпустите для печати самотестирования",
            detail: "Отпустите кнопку Feed сразу после начала печати. Лист самотестирования содержит версию прошивки, тип интерфейса, адрес Bluetooth и режим работы.",
            icon: "doc.text.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 4,
            title: "Нажмите Feed ещё раз для сетевого листа",
            detail: "Пока принтер ожидает после печати листа самотестирования, нажмите Feed ещё раз, чтобы распечатать сетевой статус (IP-адрес, маску подсети, шлюз и DHCP).",
            icon: "network"
        )
    ]

    public static let statusSheetSteps: [LocalizedTroubleshootingStep] = [
        LocalizedTroubleshootingStep(
            id: 1,
            title: "Проверьте питание и рулон бумаги",
            detail: "Убедитесь, что TM-m30 включён, в него загружена термобумага 80 мм или 58 мм, а крышка плотно закрыта.",
            icon: "checkmark.circle.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 2,
            title: "Удерживайте заднюю кнопку SW 3 секунды",
            detail: "Снимите заднюю крышку кабелей, найдите утопленную кнопку SW рядом с разъёмами Ethernet/USB и с помощью ручки или скрепки зажмите её примерно на 3 секунды, затем отпустите. Не удерживайте дольше 10 секунд, чтобы не сбросить настройки.",
            icon: "pin.circle.fill"
        ),
        LocalizedTroubleshootingStep(
            id: 3,
            title: "Считайте IP-адрес и режим Bluetooth",
            detail: "На распечатанном листе состояния найдите текущий IP-адрес Ethernet/Wi-Fi, маску подсети, шлюз и режим сопряжения Bluetooth, чтобы указать их в GlassPrint.",
            icon: "printer.fill"
        )
    ]
}
