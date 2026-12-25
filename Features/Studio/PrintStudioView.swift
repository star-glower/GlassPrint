import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct PrintStudioView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    @Namespace private var glassNamespace

    @State private var isEditorExpanded: Bool = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let editorAnchorID = "studioEditorCard"
    private let previewAnchorID = "studioPreviewHero"

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        ZStack {
            AtmosphericCanvas()
                .ignoresSafeArea()

            ScrollViewReader { scrollProxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 20) {
                        paperWidthIndicator
                            .id(previewAnchorID)

                        ThermalPaperPreview(
                            paperWidth: appState.settings.paperWidth,
                            content: currentPreviewContent
                        )
                        .frame(maxWidth: .infinity)
                        .animation(.spring(response: 0.34, dampingFraction: 0.86), value: appState.settings.paperWidth)
                        .animation(.spring(response: 0.28, dampingFraction: 0.88), value: appState.selectedMode)

                        if isEditorExpanded {
                            editorCard(bindableState: Bindable(appState), scrollProxy: scrollProxy)
                                .id(editorAnchorID)
                                .transition(.opacity.combined(with: .move(edge: .bottom)))
                        } else {
                            editorCollapsedHint
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: isEditorExpanded) { _, expanded in
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        scrollProxy.scrollTo(expanded ? editorAnchorID : previewAnchorID, anchor: .top)
                    }
                }
            }

            if appState.showQuickConnectPopover {
                Color.black.opacity(0.24)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                            appState.showQuickConnectPopover = false
                        }
                    }
                    .accessibilityLabel(
                        L10n.pick(
                            en: "Dismiss printer quick connect",
                            de: "Schnellverbindung schließen",
                            ru: "Закрыть быстрое подключение",
                            language: lang
                        )
                    )
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            AdaptiveGlassContainer(spacing: 8) {
                StudioStatusHeaderView(
                    namespace: glassNamespace,
                    horizontalSizeClass: horizontalSizeClass
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 6)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AdaptiveGlassContainer(spacing: 10) {
                VStack(spacing: 8) {
                    StudioToastBannerView()

                    modeSwitcherBar

                    StudioActionTrayView(
                        isEditorExpanded: isEditorExpanded,
                        selectedModeTitle: appState.selectedMode.title(for: lang),
                        onToggleEditor: {
                            HapticEngine.impactLight()
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                isEditorExpanded.toggle()
                            }
                        }
                    )
                }
                .frame(maxWidth: 560)
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 10)
            }
        }
        .sheet(isPresented: $bindableState.showPrintersSheet) {
            PrintersDiscoverySheet()
        }
        .sheet(isPresented: $bindableState.showTroubleshooterSheet) {
            TroubleshooterSheet()
        }
        .sheet(isPresented: $bindableState.showSettingsSheet) {
            PrinterSettingsSheet()
        }
        .sheet(isPresented: $bindableState.showHistorySheet) {
            PrintHistorySheet()
        }
        .sheet(isPresented: $bindableState.showMacrosSheet) {
            QuickHardwareMacrosSheet()
        }
        .sheet(isPresented: $bindableState.showCartSheet) {
            PrintCartSheet()
        }
        .fullScreenCover(isPresented: $bindableState.showSetupFlow) {
            SetupFlowView()
        }
        .task(id: photoPreviewTaskID) {
            await ensurePhotoPreviewIfNeeded()
        }
    }

    private var paperWidthIndicator: some View {
        HStack(spacing: 6) {
            Image(systemName: "scroll")
                .font(.caption.weight(.medium))
            Text(appState.settings.paperWidth.displayName(for: lang))
                .font(.caption.weight(.medium))
            if appState.settings.autoCut {
                Text("·")
                Text(appState.settings.cutMode.displayName(for: lang))
                    .font(.caption)
            }
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color(.secondarySystemGroupedBackground).opacity(0.75), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            L10n.pick(
                en: "Paper format \(appState.settings.paperWidth.displayName(for: lang))",
                de: "Papierformat \(appState.settings.paperWidth.displayName(for: lang))",
                ru: "Формат бумаги \(appState.settings.paperWidth.displayName(for: lang))",
                language: lang
            )
        )
    }

    private var editorCollapsedHint: some View {
        Button {
            HapticEngine.impactLight()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                isEditorExpanded = true
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                Text(
                    L10n.pick(
                        en: "Edit \(appState.selectedMode.title(for: lang))",
                        de: "\(appState.selectedMode.title(for: lang)) bearbeiten",
                        ru: "Изменить: \(appState.selectedMode.title(for: lang))",
                        language: lang
                    )
                )
                    .font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint(
            L10n.pick(
                en: "Expands the editor for the current studio mode",
                de: "Öffnet den Editor für den aktuellen Modus",
                ru: "Открывает редактор текущего режима",
                language: lang
            )
        )
    }

    private func editorCard(bindableState: Bindable<AppState>, scrollProxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(editorTitle, systemImage: appState.selectedMode.systemImage)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                Button {
                    HapticEngine.impactLight()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                        isEditorExpanded = false
                    }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                        scrollProxy.scrollTo(previewAnchorID, anchor: .top)
                    }
                } label: {
                    Text(L10n.t(.done, lang))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    L10n.pick(
                        en: "Collapse editor",
                        de: "Editor schließen",
                        ru: "Свернуть редактор",
                        language: lang
                    )
                )
            }

            Divider()

            Group {
                switch appState.selectedMode {
                case .note:
                    QuickNoteEditorView(note: bindableState.quickNote)
                case .photo:
                    PhotoPrintEditorView(
                        model: bindableState.photoModel,
                        paperWidth: appState.settings.paperWidth
                    )
                case .qrLabel:
                    QRLabelEditorView(model: bindableState.qrLabelModel)
                case .templates:
                    TemplatesGalleryView(document: bindableState.templateDocument)
                case .creative:
                    CreativeHubView(
                        selectedTool: bindableState.selectedCreativeTool,
                        drawingModel: bindableState.drawingModel,
                        bannerDocument: bindableState.bannerDocument,
                        bannerBitmapPreview: bindableState.bannerBitmapPreview,
                        puzzleModel: bindableState.puzzleModel,
                        calendarFunModel: bindableState.calendarFunModel,
                        importedFileModel: bindableState.importedFileModel,
                        labelDocument: bindableState.labelDocument,
                        paperWidth: appState.settings.paperWidth,
                        onSaveBannerPreset: { appState.saveCurrentAsPreset() },
                        onSaveLabelPreset: { appState.saveCurrentAsPreset() }
                    )
                }
            }
        }
        .padding(16)
        .frame(maxWidth: 640)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.10), radius: 14, x: 0, y: 6)
    }

    private var modeSwitcherBar: some View {
        HStack(spacing: 2) {
            ForEach(StudioMode.allCases) { mode in
                let isSelected = appState.selectedMode == mode
                Button {
                    guard appState.selectedMode != mode else { return }
                    HapticEngine.impactLight()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        appState.selectedMode = mode
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                        Text(mode.title(for: lang))
                            .font(.caption2.weight(isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.horizontal, 2)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.accentColor.opacity(0.20))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 0.75)
                                )
                                .matchedGeometryEffect(id: "activeStudioTab", in: glassNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(mode.title(for: lang))
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(4)
        .adaptiveGlassEffect(.regular, in: Capsule(), interactive: false)
    }

    private var editorTitle: String {
        switch appState.selectedMode {
        case .note:
            return L10n.pick(en: "Quick Note", de: "Kurznotiz", ru: "Быстрая заметка", language: lang)
        case .photo:
            return L10n.pick(en: "Photo Dithering", de: "Foto-Rasterung", ru: "Дизеринг фото", language: lang)
        case .qrLabel:
            return L10n.pick(en: "QR & Barcode Label", de: "QR- & Barcode-Etikett", ru: "QR и штрихкод", language: lang)
        case .templates:
            return L10n.pick(en: "Receipt Templates", de: "Belegvorlagen", ru: "Шаблоны чеков", language: lang)
        case .creative:
            return L10n.pick(en: "Creative Studio", de: "Kreativ-Studio", ru: "Творческая студия", language: lang)
        }
    }

    private var currentPreviewContent: ThermalPreviewContent {
        switch appState.selectedMode {
        case .note:
            return .note(
                title: appState.quickNote.title,
                body: appState.quickNote.body,
                includeTimestamp: appState.quickNote.includeTimestamp
            )
        case .photo:
            let previewImage: UIImage?
            switch appState.photoModel.captureMode {
            case .single:
                previewImage = appState.photoModel.previewImage ?? appState.photoModel.sourceImage
            case .photobooth:
                previewImage = appState.photoModel.previewImage
                    ?? appState.photoModel.photoboothImages.first
                    ?? appState.photoModel.sourceImage
            case .docScan:
                previewImage = appState.photoModel.docScanPreviewImage ?? appState.photoModel.docScanSourceImage
            }
            return .photo(
                image: previewImage,
                caption: appState.photoModel.caption,
                showBorderFrame: appState.photoModel.showBorderFrame
            )
        case .qrLabel:
            return .qrLabel(
                headline: appState.qrLabelModel.headline,
                subtitle: appState.qrLabelModel.subtitle,
                qrPayload: appState.qrLabelModel.resolvedQRPayload,
                barcodePayload: appState.qrLabelModel.resolvedBarcodePayload,
                barcodeSymbology: appState.qrLabelModel.barcodeSymbology,
                footer: appState.qrLabelModel.footer
            )
        case .templates:
            return .template(appState.templateDocument)
        case .creative:
            return creativePreviewContent
        }
    }

    private var creativePreviewContent: ThermalPreviewContent {
        let paperWidth = appState.settings.paperWidth

        switch appState.selectedCreativeTool {
        case .draw:
            return .drawing(
                image: appState.drawingModel.previewImage,
                title: appState.drawingModel.title
            )
        case .banner:
            return .banner(
                document: appState.bannerDocument,
                bitmapImage: appState.bannerBitmapPreview
            )
        case .puzzle:
            return .puzzle(
                puzzle: appState.puzzleModel.currentPuzzle,
                includeSolution: appState.puzzleModel.includeSolution
            )
        case .calendarFun:
            return calendarFunPreviewContent(paperWidth: paperWidth)
        case .fileImport:
            let file = appState.importedFileModel
            let isPDF = file.kind == .pdf
            let pageSummary: String
            if isPDF, file.pdfPageCount > 0 {
                if file.startPage == file.endPage {
                    pageSummary = L10n.pick(
                        en: "Page \(file.startPage) of \(file.pdfPageCount)",
                        de: "Seite \(file.startPage) von \(file.pdfPageCount)",
                        ru: "Стр. \(file.startPage) из \(file.pdfPageCount)",
                        language: lang
                    )
                } else {
                    pageSummary = L10n.pick(
                        en: "Pages \(file.startPage)–\(file.endPage) of \(file.pdfPageCount)",
                        de: "Seiten \(file.startPage)–\(file.endPage) von \(file.pdfPageCount)",
                        ru: "Стр. \(file.startPage)–\(file.endPage) из \(file.pdfPageCount)",
                        language: lang
                    )
                }
            } else if file.kind == .text {
                let lineCount = file.textContent.isEmpty
                    ? 0
                    : file.textContent.split(separator: "\n", omittingEmptySubsequences: false).count
                pageSummary = L10n.pick(
                    en: "\(lineCount) \(lineCount == 1 ? "line" : "lines") · \(file.textContent.count) chars",
                    de: "\(lineCount) \(lineCount == 1 ? "Zeile" : "Zeilen") · \(file.textContent.count) Zeichen",
                    ru: "\(lineCount) стр. · \(file.textContent.count) симв.",
                    language: lang
                )
            } else {
                pageSummary = L10n.pick(
                    en: "No file selected",
                    de: "Keine Datei gewählt",
                    ru: "Файл не выбран",
                    language: lang
                )
            }
            let emptyFileTitle = L10n.pick(
                en: "No file selected",
                de: "Keine Datei gewählt",
                ru: "Файл не выбран",
                language: lang
            )
            return .importedFile(
                fileName: file.fileName.isEmpty ? emptyFileTitle : file.fileName,
                isPDF: isPDF,
                previewImage: file.previewImage,
                textContent: file.textContent,
                pageSummary: pageSummary
            )
        case .labels:
            return .label(appState.labelDocument)
        }
    }

    private func calendarFunPreviewContent(paperWidth: PaperWidth) -> ThermalPreviewContent {
        let model = appState.calendarFunModel
        let columns = paperWidth.charactersPerLineFontA

        switch model.kind {
        case .monthCalendar:
            var lines = ThermalCalendarEngine.calendarLines(
                year: model.year,
                month: model.month,
                highlightDay: nil,
                paperWidth: paperWidth,
                language: lang
            )
            if model.includeNotesLines {
                let rule = String(repeating: "_", count: max(12, columns - 2))
                lines.append("")
                lines.append(L10n.pick(en: "NOTES:", de: "NOTIZEN:", ru: "ЗАМЕТКИ:", language: lang))
                lines.append(rule)
                lines.append(rule)
            }
            let monthName = Self.monthSymbol(for: model.month, language: lang)
            return .calendarFun(
                lines: lines,
                title: model.calendarTitle.isEmpty ? "\(monthName.uppercased()) \(model.year)" : model.calendarTitle,
                subtitle: "\(monthName) \(model.year)"
            )
        case .weeklyPlanner:
            return .calendarFun(
                lines: ThermalCalendarEngine.weeklyPlannerLines(
                    weekTitle: model.weekTitle,
                    paperWidth: paperWidth,
                    language: lang
                ),
                title: model.weekTitle.isEmpty
                    ? L10n.pick(en: "WEEKLY PLANNER", de: "WOCHENPLANER", ru: "ПЛАН НЕДЕЛИ", language: lang)
                    : model.weekTitle,
                subtitle: L10n.pick(
                    en: "Mon–Sun Checklist",
                    de: "Mo–So Checkliste",
                    ru: "Чек-лист Пн–Вс",
                    language: lang
                )
            )
        case .billSplitter:
            let breakdown = ThermalCalendarEngine.computeBillSplit(model.billSplit)
            let safePeople = max(1, model.billSplit.peopleCount)
            var lines: [String] = [
                TextLayoutEngine.formatColumns(
                    left: L10n.pick(en: "Subtotal", de: "Zwischensumme", ru: "Подытог", language: lang),
                    right: Self.currencyString(breakdown.subtotal, language: lang),
                    totalColumns: columns
                ),
                TextLayoutEngine.formatColumns(
                    left: L10n.pick(
                        en: "Tip (\(Int(max(0, model.billSplit.tipPercent).rounded()))%)",
                        de: "Trinkgeld (\(Int(max(0, model.billSplit.tipPercent).rounded()))%)",
                        ru: "Чаевые (\(Int(max(0, model.billSplit.tipPercent).rounded()))%)",
                        language: lang
                    ),
                    right: Self.currencyString(breakdown.tipAmount, language: lang),
                    totalColumns: columns
                ),
                TextLayoutEngine.horizontalRule(columns: columns),
                TextLayoutEngine.formatColumns(
                    left: L10n.pick(en: "TOTAL", de: "GESAMT", ru: "ИТОГО", language: lang),
                    right: Self.currencyString(breakdown.total, language: lang),
                    totalColumns: columns
                ),
                TextLayoutEngine.formatColumns(
                    left: L10n.pick(en: "Split", de: "Aufteilung", ru: "Деление", language: lang),
                    right: L10n.pick(
                        en: "\(safePeople) \(safePeople == 1 ? "person" : "people")",
                        de: "\(safePeople) \(safePeople == 1 ? "Person" : "Personen")",
                        ru: "\(safePeople) чел.",
                        language: lang
                    ),
                    totalColumns: columns
                ),
                TextLayoutEngine.formatColumns(
                    left: L10n.pick(en: "PER PERSON", de: "PRO PERSON", ru: "С ЧЕЛОВЕКА", language: lang),
                    right: Self.currencyString(breakdown.perPerson, language: lang),
                    totalColumns: columns
                )
            ]
            let payer = model.billSplit.pickedPayerName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !payer.isEmpty {
                lines.append(TextLayoutEngine.horizontalRule(columns: columns))
                lines.append(
                    L10n.pick(
                        en: "Picked to pay: \(payer)",
                        de: "Zahlt heute: \(payer)",
                        ru: "Платит: \(payer)",
                        language: lang
                    )
                )
            }
            return .calendarFun(
                lines: lines,
                title: model.billSplit.title.isEmpty
                    ? L10n.pick(en: "BILL SPLIT", de: "RECHNUNG TEILEN", ru: "СЧЁТ НА КОМПАНИЮ", language: lang)
                    : model.billSplit.title,
                subtitle: L10n.pick(
                    en: "Tip & Split Receipt",
                    de: "Trinkgeld- & Teilungsbeleg",
                    ru: "Расчёт чаевых и счёта",
                    language: lang
                )
            )
        case .fortuneSlip:
            let fortune = model.currentFortune
            var lines = TextLayoutEngine.wrap("\"\(fortune.quote)\"", maxColumns: columns)
            if !fortune.author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("")
                lines.append("- \(fortune.author)")
            }
            if !fortune.luckyNumbers.isEmpty {
                lines.append(TextLayoutEngine.horizontalRule(columns: columns))
                let nums = fortune.luckyNumbers.map(String.init).joined(separator: "  ")
                lines.append(
                    L10n.pick(
                        en: "Lucky: \(nums)",
                        de: "Glückszahlen: \(nums)",
                        ru: "Счастливые числа: \(nums)",
                        language: lang
                    )
                )
            }
            return .calendarFun(
                lines: lines,
                title: L10n.pick(en: "FORTUNE SLIP", de: "GLÜCKSZETTEL", ru: "ПРЕДСКАЗАНИЕ", language: lang),
                subtitle: fortune.mood
            )
        case .triviaCard:
            return .trivia(model.triviaCard, includeAnswerFold: model.includeAnswerFold)
        case .wouldYouRather:
            return .wouldYouRather(model.wouldYouRather)
        }
    }

    private static let monthNamesByLanguage: [AppLanguage: [String]] = {
        var map: [AppLanguage: [String]] = [:]
        for language in AppLanguage.allCases {
            var calendar = Calendar(identifier: .gregorian)
            calendar.locale = Locale(identifier: language.localeIdentifier)
            map[language] = calendar.standaloneMonthSymbols
        }
        return map
    }()

    private static func monthSymbol(for month: Int, language: AppLanguage) -> String {
        let clamped = min(12, max(1, month))
        if let names = monthNamesByLanguage[language], names.indices.contains(clamped - 1) {
            return names[clamped - 1]
        }
        return "\(clamped)"
    }

    private static func currencyString(_ amount: Double, language: AppLanguage) -> String {
        let formatted = String(format: "%.2f", amount)
        let symbol = ThermalCalendarEngine.currencySymbol(for: language)
        switch language {
        case .english:
            return "\(symbol)\(formatted)"
        case .german, .russian:
            return "\(formatted) \(symbol)"
        }
    }

    private var photoPreviewTaskID: String {
        let sourceID = appState.photoModel.sourceImage.map { String(describing: ObjectIdentifier($0)) } ?? "none"
        let hasPreview = appState.photoModel.previewImage != nil
        return "\(sourceID)-\(hasPreview)-\(appState.settings.paperWidth.rawValue)-\(appState.photoModel.ditheringAlgorithm.rawValue)-\(appState.photoModel.captureMode.rawValue)"
    }

    private func ensurePhotoPreviewIfNeeded() async {
        guard appState.photoModel.captureMode == .single,
              let source = appState.photoModel.sourceImage,
              appState.photoModel.previewImage == nil else {
            return
        }

        let paperWidth = appState.settings.paperWidth
        let algorithm = appState.photoModel.ditheringAlgorithm
        var adjustments = appState.photoModel.adjustments
        adjustments.gamma *= appState.settings.printDarkness.gammaValue
        let expectedID = ObjectIdentifier(source)

        let preview = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let bitmap = UIImageRasterBridge.makeDitheredBitmap(
                from: source,
                paperWidth: paperWidth,
                algorithm: algorithm,
                options: adjustments
            ) else {
                return nil
            }
            return UIImageRasterBridge.makePreviewImage(from: bitmap)
        }.value

        guard !Task.isCancelled,
              let preview,
              appState.photoModel.sourceImage.map(ObjectIdentifier.init) == expectedID,
              appState.photoModel.previewImage == nil else {
            return
        }

        appState.photoModel.previewImage = preview
    }
}

private struct StudioStatusHeaderView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    let namespace: Namespace.ID
    let horizontalSizeClass: UserInterfaceSizeClass?

    var body: some View {
        VStack(alignment: .center, spacing: 8) {
            if appState.showQuickConnectPopover {
                QuickConnectPopoverView(namespace: namespace)
                    .frame(maxWidth: horizontalSizeClass == .regular ? 460 : .infinity)
                    .transition(.scale(scale: 0.96, anchor: .top).combined(with: .opacity))
            } else {
                HStack(spacing: horizontalSizeClass == .compact ? 5 : 6) {
                    GlassStatusPill(
                        printerName: appState.activeEndpoint?.name ?? L10n.t(.notConnected, lang),
                        transportType: appState.activeEndpoint?.transportType,
                        health: appState.healthStatus,
                        isConnecting: isConnecting,
                        namespace: namespace,
                        onTap: {
                            HapticEngine.impactLight()
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                                appState.showQuickConnectPopover = true
                            }
                        }
                    )

                    Spacer(minLength: 2)

                    cartHeaderButton

                    headerIconButton(
                        systemImage: "clock.arrow.circlepath",
                        accessibilityLabel: L10n.t(.history, lang)
                    ) {
                        HapticEngine.impactLight()
                        appState.showHistorySheet = true
                    }

                    headerIconButton(
                        systemImage: "bolt.fill",
                        accessibilityLabel: L10n.t(.macros, lang)
                    ) {
                        HapticEngine.impactLight()
                        appState.showMacrosSheet = true
                    }

                    headerIconButton(
                        systemImage: "gearshape.fill",
                        accessibilityLabel: L10n.t(.settings, lang)
                    ) {
                        HapticEngine.impactLight()
                        appState.showSettingsSheet = true
                    }
                }
                .transition(.opacity)
            }
        }
    }

    private var iconButtonSize: CGFloat {
        horizontalSizeClass == .compact ? 36 : 40
    }

    private var iconFontSize: CGFloat {
        horizontalSizeClass == .compact ? 14 : 15
    }

    private var cartHeaderButton: some View {
        let count = appState.cartItems.count
        return Button {
            HapticEngine.impactLight()
            appState.showCartSheet = true
        } label: {
            Image(systemName: count > 0 ? "cart.fill" : "cart")
                .font(.system(size: iconFontSize, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: iconButtonSize, height: iconButtonSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .adaptiveGlassEffect(.regular, in: Circle(), interactive: true)
        .overlay(alignment: .topTrailing) {
            if count > 0 {
                Text(count > 99 ? "99+" : "\(count)")
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(Color.accentColor, in: Capsule())
                    .offset(x: 3, y: -3)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityLabel(
            count == 0
                ? L10n.t(.cart, lang)
                : L10n.pick(
                    en: "\(L10n.t(.cart, lang)), \(count) \(count == 1 ? "item" : "items")",
                    de: "\(L10n.t(.cart, lang)), \(count) \(count == 1 ? "Auftrag" : "Aufträge")",
                    ru: "\(L10n.t(.cart, lang)), \(count) поз.",
                    language: lang
                )
        )
    }

    private func headerIconButton(
        systemImage: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: iconFontSize, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: iconButtonSize, height: iconButtonSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .adaptiveGlassEffect(.regular, in: Circle(), interactive: true)
        .accessibilityLabel(accessibilityLabel)
    }

    private var isConnecting: Bool {
        if case .connecting = appState.connectionState {
            return true
        }
        return false
    }
}

private struct StudioToastBannerView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang

    var body: some View {
        if let errorMessage = appState.lastErrorMessage {
            toastPill(
                message: errorMessage,
                systemImage: "exclamationmark.triangle.fill",
                tint: .red
            ) {
                appState.lastErrorMessage = nil
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let statusMessage = appState.statusToastMessage {
            toastPill(
                message: statusMessage,
                systemImage: "checkmark.circle.fill",
                tint: .green
            ) {
                appState.statusToastMessage = nil
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func toastPill(
        message: String,
        systemImage: String,
        tint: Color,
        onDismiss: @escaping () -> Void
    ) -> some View {
        Button(action: onDismiss) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                Text(message)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 520)
        .adaptiveGlassEffect(.regular, in: Capsule(), tint: tint.opacity(0.14), interactive: true)
        .accessibilityLabel(
            L10n.pick(
                en: "\(message). Tap to dismiss.",
                de: "\(message). Tippen zum Schließen.",
                ru: "\(message). Нажмите, чтобы закрыть.",
                language: lang
            )
        )
    }
}

private struct StudioActionTrayView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    let isEditorExpanded: Bool
    let selectedModeTitle: String
    let onToggleEditor: () -> Void

    var body: some View {
        let isBusy = appState.isPrinting || appState.isPrintingCart

        HStack(spacing: 6) {
            Button(action: onToggleEditor) {
                Label(
                    isEditorExpanded
                        ? L10n.pick(en: "Preview", de: "Vorschau", ru: "Превью", language: lang)
                        : L10n.pick(en: "Edit", de: "Bearbeiten", ru: "Правка", language: lang),
                    systemImage: isEditorExpanded ? "eye" : "square.and.pencil"
                )
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.76)
                .frame(minHeight: 24)
            }
            .adaptiveGlassButton(prominent: false)
            .accessibilityLabel(
                isEditorExpanded
                    ? L10n.pick(
                        en: "Hide editor and focus preview",
                        de: "Editor schließen und Vorschau zeigen",
                        ru: "Скрыть редактор и открыть превью",
                        language: lang
                    )
                    : L10n.pick(
                        en: "Edit \(selectedModeTitle)",
                        de: "\(selectedModeTitle) bearbeiten",
                        ru: "Изменить: \(selectedModeTitle)",
                        language: lang
                    )
            )

            Menu {
                ForEach(1...10, id: \.self) { count in
                    Button {
                        HapticEngine.impactLight()
                        appState.printCopies = count
                    } label: {
                        HStack {
                            Text(
                                count == 1
                                    ? L10n.pick(en: "1 copy", de: "1 Kopie", ru: "1 копия", language: lang)
                                    : L10n.pick(en: "\(count) copies", de: "\(count) Kopien", ru: "\(count) копий", language: lang)
                            )
                            if appState.printCopies == count {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Text("\(appState.printCopies)×")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 10)
                    .frame(minWidth: 40, minHeight: 44)
                    .contentShape(Capsule())
                    .adaptiveGlassEffect(.regular, in: Capsule(), interactive: false)
            }
            .disabled(isBusy)
            .opacity(isBusy ? 0.48 : 1.0)
            .accessibilityLabel(
                L10n.pick(
                    en: "Print copies: \(appState.printCopies)",
                    de: "Kopien: \(appState.printCopies)",
                    ru: "Копий: \(appState.printCopies)",
                    language: lang
                )
            )

            Button {
                HapticEngine.impactMedium()
                Task {
                    await appState.printCurrentStudioDocument()
                }
            } label: {
                Group {
                    if appState.isPrinting {
                        HStack(spacing: 6) {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .controlSize(.small)
                                .tint(.white)
                            Text(printProgressLabel)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .lineLimit(1)
                        }
                    } else {
                        Label(
                            appState.printCopies > 1
                                ? "\(L10n.t(.print, lang)) ×\(appState.printCopies)"
                                : L10n.t(.print, lang),
                            systemImage: "printer.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 24)
            }
            .adaptiveGlassButton(prominent: true, tint: .blue)
            .disabled(isBusy)
            .accessibilityLabel(
                appState.isPrinting
                    ? L10n.pick(
                        en: "Printing \(printProgressLabel)",
                        de: "Drucke \(printProgressLabel)",
                        ru: "Печать \(printProgressLabel)",
                        language: lang
                    )
                    : L10n.pick(
                        en: "Print current document",
                        de: "Aktuelles Dokument drucken",
                        ru: "Печать текущего документа",
                        language: lang
                    )
            )

            Button {
                HapticEngine.impactLight()
                Task {
                    await appState.addCurrentDocumentToCart()
                }
            } label: {
                Image(systemName: "cart.badge.plus")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 22, height: 24)
            }
            .adaptiveGlassButton(prominent: false)
            .accessibilityLabel(L10n.t(.addToCart, lang))

            Button {
                HapticEngine.impactLight()
                Task {
                    await appState.feedAndCut()
                }
            } label: {
                Image(systemName: "scissors")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 22, height: 24)
            }
            .adaptiveGlassButton(prominent: false)
            .disabled(isBusy)
            .accessibilityLabel(L10n.t(.feedAndCut, lang))
        }
    }

    private var printProgressLabel: String {
        guard let progress = appState.activeJobProgress, progress.totalBytes > 0 else {
            return L10n.t(.printing, lang)
        }
        let percentage = min(100, max(0, Int((progress.fractionCompleted * 100.0).rounded())))
        return "\(percentage)%"
    }
}
