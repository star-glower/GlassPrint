import PDFKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

private let maxPrintablePDFPages = 20
private let maxImportBytes = 50 * 1024 * 1024

private struct PDFRenderKey: Equatable, Sendable {
    let fileRevision: Int
    let fileName: String
    let pdfByteCount: Int
    let startPage: Int
    let paperWidth: PaperWidth
}

private struct PDFPreviewKey: Equatable, Sendable {
    let renderKey: PDFRenderKey
    let dithering: DitheringAlgorithm
}

private struct LoadedFileResult: Sendable {
    enum Kind: Sendable {
        case pdf(pageCount: Int)
        case text(isRTF: Bool)
    }

    let fileName: String
    let data: Data
    let kind: Kind
}

private enum FileImportError: LocalizedError, Equatable, Sendable {
    case fileTooLarge(limitMB: Int)
    case emptyFile
    case invalidPDF
    case lockedPDF
    case unreadableText

    var errorDescription: String? {
        localizedMessage(for: .english)
    }

    func localizedMessage(for language: AppLanguage) -> String {
        switch self {
        case .fileTooLarge(let limitMB):
            return L10n.pick(
                en: "This file exceeds the \(limitMB) MB import limit for thermal printing.",
                de: "Diese Datei überschreitet das Importlimit von \(limitMB) MB für den Thermodruck.",
                ru: "Размер файла превышает лимит \(limitMB) МБ для термопечати.",
                language: language
            )
        case .emptyFile:
            return L10n.pick(
                en: "The selected file is empty.",
                de: "Die ausgewählte Datei ist leer.",
                ru: "Выбранный файл пуст.",
                language: language
            )
        case .invalidPDF:
            return L10n.pick(
                en: "The selected PDF could not be opened or has no printable pages.",
                de: "Das ausgewählte PDF konnte nicht geöffnet werden oder enthält keine druckbaren Seiten.",
                ru: "Не удалось открыть выбранный PDF или в нём нет страниц для печати.",
                language: language
            )
        case .lockedPDF:
            return L10n.pick(
                en: "This PDF is password-protected. Unlock it before importing.",
                de: "Dieses PDF ist passwortgeschützt. Entsperre es vor dem Import.",
                ru: "Этот PDF защищён паролем. Разблокируйте его перед импортом.",
                language: language
            )
        case .unreadableText:
            return L10n.pick(
                en: "Could not decode readable text from the selected file.",
                de: "Aus der ausgewählten Datei konnte kein lesbarer Text gelesen werden.",
                ru: "Не удалось распознать читаемый текст из выбранного файла.",
                language: language
            )
        }
    }
}

private enum FileImportBannerError: Equatable, Sendable {
    case fileError(FileImportError)
    case openFailed(String)

    func message(for language: AppLanguage) -> String {
        switch self {
        case .fileError(let error):
            return error.localizedMessage(for: language)
        case .openFailed(let detail):
            return L10n.pick(
                en: "Could not open file: \(detail)",
                de: "Datei konnte nicht geöffnet werden: \(detail)",
                ru: "Не удалось открыть файл: \(detail)",
                language: language
            )
        }
    }
}

public struct FileImportEditorView: View {
    @Environment(\.appLanguage) private var lang
    @Binding private var model: ImportedFileModel
    private let paperWidth: PaperWidth

    @State private var showFileImporter = false
    @State private var isLoadingFile = false
    @State private var isRenderingPreview = false
    @State private var errorBanner: FileImportBannerError?
    @State private var fileRevision = 0
    @State private var importToken = 0
    @State private var cachedPDFKey: PDFRenderKey?
    @State private var cachedPDFGrayscale: GrayscaleImage?

    private static let supportedContentTypes: [UTType] = [
        .pdf,
        .plainText,
        .utf8PlainText,
        .text,
        .rtf,
        .json,
        .commaSeparatedText
    ]

    private static let pdfDitheringOrder: [DitheringAlgorithm] = [
        .threshold,
        .atkinson,
        .floydSteinberg,
        .bayer4x4,
        .sierraLite
    ]

    public init(model: Binding<ImportedFileModel>, paperWidth: PaperWidth) {
        self._model = model
        self.paperWidth = paperWidth
    }

    private var hasLoadedFile: Bool {
        model.kind != nil
    }

    private var maxSelectablePage: Int {
        max(1, min(max(1, model.pdfPageCount), maxPrintablePDFPages))
    }

    private var clampedStartPage: Int {
        max(1, min(model.startPage, maxSelectablePage))
    }

    private var clampedEndPage: Int {
        max(clampedStartPage, min(model.endPage, maxSelectablePage))
    }

    private var currentPDFPreviewKey: PDFPreviewKey? {
        guard model.kind == .pdf, let pdfData = model.pdfData, !pdfData.isEmpty else {
            return nil
        }
        return PDFPreviewKey(
            renderKey: PDFRenderKey(
                fileRevision: fileRevision,
                fileName: model.fileName,
                pdfByteCount: pdfData.count,
                startPage: clampedStartPage,
                paperWidth: paperWidth
            ),
            dithering: model.dithering
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            sourceCard

            if let errorBanner {
                inlineErrorBanner(errorBanner.message(for: lang))
            }

            if hasLoadedFile {
                fileSummaryCard

                if model.kind == .pdf {
                    pdfPageRangeCard
                    pdfDitheringCard
                } else if model.kind == .text {
                    textOptionsCard
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: Self.supportedContentTypes,
            allowsMultipleSelection: false
        ) { result in
            handleFileImportResult(result)
        }
        .task(id: currentPDFPreviewKey) {
            await recomputePDFPreviewIfNeeded()
        }
    }

    // MARK: - Cards

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    HapticEngine.impactLight()
                    errorBanner = nil
                    showFileImporter = true
                } label: {
                    HStack(spacing: 6) {
                        if isLoadingFile {
                            ProgressView()
                                .controlSize(.small)
                                .tint(.white)
                        } else {
                            Image(systemName: "doc.badge.plus")
                        }
                        Text(
                            L10n.pick(
                                en: "Choose PDF or Text File",
                                de: "PDF- oder Textdatei wählen",
                                ru: "Выбрать PDF или текст",
                                language: lang
                            )
                        )
                        .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .padding(.horizontal, 14)
                    .background(Color.accentColor, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isLoadingFile)

                if hasLoadedFile {
                    Button(role: .destructive) {
                        clearImportedFile()
                    } label: {
                        Label(L10n.t(.clear, lang), systemImage: "trash")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.red)
                            .padding(.vertical, 11)
                            .padding(.horizontal, 14)
                            .background(Color.red.opacity(0.12), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoadingFile)
                    .accessibilityLabel(
                        L10n.pick(
                            en: "Clear imported file",
                            de: "Importierte Datei entfernen",
                            ru: "Очистить импортированный файл",
                            language: lang
                        )
                    )
                }
            }

            if !hasLoadedFile {
                Text(
                    L10n.pick(
                        en: "Import .pdf, .txt, .md, .rtf, .json, or .csv files straight from Files or iCloud Drive — ideal when Share extensions are unavailable.",
                        de: "Importiere .pdf-, .txt-, .md-, .rtf-, .json- oder .csv-Dateien direkt aus Dateien oder iCloud Drive — ideal, falls Share-Erweiterungen nicht verfügbar sind.",
                        ru: "Импортируйте файлы .pdf, .txt, .md, .rtf, .json или .csv напрямую из «Файлов» или iCloud Drive — удобно, если расширения «Поделиться» недоступны.",
                        language: lang
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    private var fileSummaryCard: some View {
        HStack(spacing: 12) {
            summaryThumbnail

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(fileTypeBadgeText)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(fileTypeTint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(fileTypeTint.opacity(0.14), in: Capsule())

                    if isRenderingPreview {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }

                Text(
                    model.fileName.isEmpty
                        ? L10n.pick(
                            en: "Imported File",
                            de: "Importierte Datei",
                            ru: "Импортированный файл",
                            language: lang
                        )
                        : model.fileName
                )
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.middle)

                Text(summarySubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(cardSurface)
    }

    @ViewBuilder
    private var summaryThumbnail: some View {
        Group {
            if model.kind == .pdf, let previewImage = model.previewImage {
                Image(uiImage: previewImage)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(3)
                    .background(Color.white)
            } else {
                Image(systemName: model.kind == .pdf ? "doc.richtext" : "doc.text")
                    .font(.title3)
                    .foregroundStyle(fileTypeTint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(fileTypeTint.opacity(0.12))
            }
        }
        .frame(width: 58, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var pdfPageRangeCard: some View {
        let selectedCount = clampedEndPage - clampedStartPage + 1

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(
                    L10n.pick(
                        en: "PDF Page Range",
                        de: "PDF-Seitenbereich",
                        ru: "Диапазон страниц PDF",
                        language: lang
                    )
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                Text(
                    selectedCount == 1
                        ? L10n.pick(
                            en: "Page \(clampedStartPage)",
                            de: "Seite \(clampedStartPage)",
                            ru: "Стр. \(clampedStartPage)",
                            language: lang
                        )
                        : L10n.pick(
                            en: "Pages \(clampedStartPage)–\(clampedEndPage)",
                            de: "Seiten \(clampedStartPage)–\(clampedEndPage)",
                            ru: "Стр. \(clampedStartPage)–\(clampedEndPage)",
                            language: lang
                        )
                )
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
            }

            Stepper(
                L10n.pick(
                    en: "Start Page: \(clampedStartPage)",
                    de: "Startseite: \(clampedStartPage)",
                    ru: "Начальная стр.: \(clampedStartPage)",
                    language: lang
                ),
                value: startPageBinding,
                in: 1...maxSelectablePage
            )
            .font(.subheadline)

            Stepper(
                L10n.pick(
                    en: "End Page: \(clampedEndPage)",
                    de: "Endseite: \(clampedEndPage)",
                    ru: "Конечная стр.: \(clampedEndPage)",
                    language: lang
                ),
                value: endPageBinding,
                in: clampedStartPage...maxSelectablePage
            )
            .font(.subheadline)

            VStack(alignment: .leading, spacing: 3) {
                Text(
                    L10n.pick(
                        en: "Previewing page \(clampedStartPage) of \(max(1, model.pdfPageCount)) at \(paperWidth.dotWidth) dots wide.",
                        de: "Vorschau von Seite \(clampedStartPage) von \(max(1, model.pdfPageCount)) bei \(paperWidth.dotWidth) Punkten Breite.",
                        ru: "Предпросмотр стр. \(clampedStartPage) из \(max(1, model.pdfPageCount)) при ширине \(paperWidth.dotWidth) точек.",
                        language: lang
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)

                if model.pdfPageCount > maxPrintablePDFPages {
                    Text(
                        L10n.pick(
                            en: "Direct printing is capped at the first \(maxPrintablePDFPages) pages to protect the printer buffer.",
                            de: "Der Direktdruck ist auf die ersten \(maxPrintablePDFPages) Seiten begrenzt, um den Druckerpuffer zu schützen.",
                            ru: "Прямая печать ограничена первыми \(maxPrintablePDFPages) страницами для защиты буфера принтера.",
                            language: lang
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.orange)
                }
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    private var pdfDitheringCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(
                L10n.pick(
                    en: "Dithering Algorithm",
                    de: "Rasterungsverfahren",
                    ru: "Алгоритм дизеринга",
                    language: lang
                )
            )
            .font(.subheadline.weight(.semibold))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.pdfDitheringOrder) { algorithm in
                        let isSelected = model.dithering == algorithm
                        Button {
                            guard model.dithering != algorithm else { return }
                            HapticEngine.impactLight()
                            model.dithering = algorithm
                        } label: {
                            Text(algorithm.displayName(for: lang))
                                .font(.caption.weight(isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    isSelected ? Color.accentColor : Color(.tertiarySystemFill),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            isSelected ? Color.clear : Color.primary.opacity(0.08),
                                            lineWidth: 0.75
                                        )
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }

            Text(ditheringHint(for: model.dithering, language: lang))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(cardSurface)
    }

    private var textOptionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(
                L10n.pick(
                    en: "Text Print Options",
                    de: "Textdruck-Optionen",
                    ru: "Параметры печати текста",
                    language: lang
                )
            )
            .font(.subheadline.weight(.semibold))

            Toggle(isOn: $model.includeHeader) {
                Label(
                    L10n.pick(
                        en: "Print Filename Header",
                        de: "Dateinamen als Kopfzeile drucken",
                        ru: "Печатать имя файла в заголовке",
                        language: lang
                    ),
                    systemImage: "text.badge.star"
                )
                .font(.subheadline)
            }
            .onChange(of: model.includeHeader) { _, _ in
                HapticEngine.impactLight()
            }

            Toggle(isOn: $model.includeTimestamp) {
                Label(
                    L10n.pick(
                        en: "Include Timestamp",
                        de: "Zeitstempel einfügen",
                        ru: "Добавить дату и время",
                        language: lang
                    ),
                    systemImage: "clock"
                )
                .font(.subheadline)
            }
            .onChange(of: model.includeTimestamp) { _, _ in
                HapticEngine.impactLight()
            }

            Divider()

            Text(
                L10n.pick(
                    en: "Wraps to \(paperWidth.charactersPerLineFontA) columns/line on \(paperWidth.millimeterWidth)mm paper (Font A).",
                    de: "Umbruch bei \(paperWidth.charactersPerLineFontA) Zeichen/Zeile auf \(paperWidth.millimeterWidth)mm Papier (Schrift A).",
                    ru: "Перенос по \(paperWidth.charactersPerLineFontA) симв./строку на бумаге \(paperWidth.millimeterWidth) мм (Шрифт A).",
                    language: lang
                )
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            if !model.textContent.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(
                        L10n.pick(
                            en: "EXCERPT",
                            de: "AUSZUG",
                            ru: "ФРАГМЕНТ",
                            language: lang
                        )
                    )
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                    Text(textExcerpt)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(8)
                        .padding(10)
                        .background(
                            Color(.tertiarySystemFill),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                }
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    private func inlineErrorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.14))
        )
    }

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(.tertiarySystemGroupedBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }

    // MARK: - Bindings & Display Helpers

    private var startPageBinding: Binding<Int> {
        Binding(
            get: { clampedStartPage },
            set: { newValue in
                let clamped = max(1, min(newValue, maxSelectablePage))
                guard clamped != model.startPage else { return }
                HapticEngine.impactLight()
                model.startPage = clamped
                if model.endPage < clamped {
                    model.endPage = clamped
                } else if model.endPage > maxSelectablePage {
                    model.endPage = maxSelectablePage
                }
            }
        )
    }

    private var endPageBinding: Binding<Int> {
        Binding(
            get: { clampedEndPage },
            set: { newValue in
                let clamped = max(clampedStartPage, min(newValue, maxSelectablePage))
                guard clamped != model.endPage else { return }
                HapticEngine.impactLight()
                model.endPage = clamped
            }
        )
    }

    private var fileTypeBadgeText: String {
        switch model.kind {
        case .pdf:
            return "PDF"
        case .text:
            return L10n.pick(en: "TEXT", de: "TEXT", ru: "ТЕКСТ", language: lang)
        case nil:
            return L10n.pick(en: "FILE", de: "DATEI", ru: "ФАЙЛ", language: lang)
        }
    }

    private var fileTypeTint: Color {
        switch model.kind {
        case .pdf:
            return .red
        case .text:
            return .blue
        case nil:
            return .secondary
        }
    }

    private var summarySubtitle: String {
        switch model.kind {
        case .pdf:
            let total = max(0, model.pdfPageCount)
            let algoName = model.dithering.displayName(for: lang)
            return L10n.pick(
                en: "\(total) \(total == 1 ? "page" : "pages") • Printing \(clampedStartPage)–\(clampedEndPage) • \(algoName)",
                de: "\(total) \(total == 1 ? "Seite" : "Seiten") • Drucke \(clampedStartPage)–\(clampedEndPage) • \(algoName)",
                ru: "\(total) \(russianPlural(total, one: "страница", few: "страницы", many: "страниц")) • Печать \(clampedStartPage)–\(clampedEndPage) • \(algoName)",
                language: lang
            )
        case .text:
            let stats = textStatistics(for: model.textContent)
            return L10n.pick(
                en: "\(stats.lines) \(stats.lines == 1 ? "line" : "lines") • \(stats.characters) \(stats.characters == 1 ? "char" : "chars")",
                de: "\(stats.lines) \(stats.lines == 1 ? "Zeile" : "Zeilen") • \(stats.characters) Zeichen",
                ru: "\(stats.lines) \(russianPlural(stats.lines, one: "строка", few: "строки", many: "строк")) • \(stats.characters) \(russianPlural(stats.characters, one: "символ", few: "символа", many: "символов"))",
                language: lang
            )
        case nil:
            return ""
        }
    }

    private func russianPlural(_ count: Int, one: String, few: String, many: String) -> String {
        let absCount = abs(count)
        let mod100 = absCount % 100
        if (11...14).contains(mod100) {
            return many
        }
        switch absCount % 10 {
        case 1:
            return one
        case 2...4:
            return few
        default:
            return many
        }
    }

    private var textExcerpt: String {
        let lines = model.textContent.components(separatedBy: .newlines)
        let prefix = lines.prefix(8).joined(separator: "\n")
        return prefix.isEmpty ? model.textContent : prefix
    }

    private func textStatistics(for text: String) -> (lines: Int, characters: Int) {
        let lines = text.isEmpty ? 0 : text.components(separatedBy: .newlines).count
        return (lines, text.count)
    }

    private func ditheringHint(for algorithm: DitheringAlgorithm, language: AppLanguage) -> String {
        switch algorithm {
        case .threshold:
            return L10n.pick(
                en: "Crisp black-and-white cutoff — best for clean PDF text, forms, and invoices.",
                de: "Scharfer Schwarz-Weiß-Schwellenwert — ideal für PDF-Text, Formulare und Rechnungen.",
                ru: "Чёткий чёрно-белый порог — лучше всего для текста, бланков и счетов в PDF.",
                language: language
            )
        case .atkinson:
            return L10n.pick(
                en: "High-contrast thermal halftone ideal for mixed documents, badges, and line art.",
                de: "Kontrastreiches Thermoraster — ideal für gemischte Dokumente, Ausweise und Strichgrafiken.",
                ru: "Контрастный терморастр — отлично подходит для смешанных документов, бейджей и графики.",
                language: language
            )
        case .floydSteinberg:
            return L10n.pick(
                en: "Smooth error diffusion suited for scanned photos and shaded PDF graphics.",
                de: "Weiche Fehlerdiffusion — geeignet für gescannte Fotos und schattierte PDF-Grafiken.",
                ru: "Плавное рассеивание ошибок — для отсканированных фото и графики с полутонами.",
                language: language
            )
        case .bayer4x4:
            return L10n.pick(
                en: "Classic ordered halftone grid with fast, crisp retro texture.",
                de: "Klassisches geordnetes Raster mit schneller, klarer Retro-Textur.",
                ru: "Классическая упорядоченная сетка с быстрой и чёткой ретро-текстурой.",
                language: language
            )
        case .sierraLite:
            return L10n.pick(
                en: "Light, clean error diffusion balancing smooth shading with sharp text edges.",
                de: "Leichte, saubere Fehlerdiffusion mit guter Balance aus Graustufen und scharfer Schrift.",
                ru: "Лёгкое рассеивание ошибок: баланс плавных теней и чётких краёв текста.",
                language: language
            )
        }
    }

    // MARK: - File Import & Decoding

    private func handleFileImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            Task {
                await importFile(from: url)
            }
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError {
                return
            }
            errorBanner = .openFailed(error.localizedDescription)
            HapticEngine.error()
        }
    }

    private func importFile(from url: URL) async {
        isLoadingFile = true
        errorBanner = nil
        importToken += 1
        let expectedToken = importToken

        do {
            let loaded = try await Task.detached(priority: .userInitiated) {
                try Self.readAndInspectFile(at: url)
            }.value

            guard expectedToken == importToken else { return }

            switch loaded.kind {
            case .pdf(let pageCount):
                let cap = max(1, min(pageCount, maxPrintablePDFPages))
                fileRevision += 1
                cachedPDFKey = nil
                cachedPDFGrayscale = nil
                model.kind = .pdf
                model.fileName = loaded.fileName
                model.textContent = ""
                model.pdfData = loaded.data
                model.pdfPageCount = pageCount
                model.startPage = 1
                model.endPage = cap
                model.previewImage = nil
                isLoadingFile = false
                HapticEngine.success()

            case .text(let isRTF):
                guard let decoded = Self.decodeTextData(loaded.data, isRTF: isRTF) else {
                    throw FileImportError.unreadableText
                }
                let cleaned = decoded.hasPrefix("\u{FEFF}") ? String(decoded.dropFirst()) : decoded
                guard !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw FileImportError.unreadableText
                }
                fileRevision += 1
                cachedPDFKey = nil
                cachedPDFGrayscale = nil
                model.kind = .text
                model.fileName = loaded.fileName
                model.textContent = cleaned
                model.pdfData = nil
                model.pdfPageCount = 0
                model.startPage = 1
                model.endPage = 1
                model.previewImage = nil
                isLoadingFile = false
                isRenderingPreview = false
                HapticEngine.success()
            }
        } catch {
            guard expectedToken == importToken else { return }
            isLoadingFile = false
            if let fileError = error as? FileImportError {
                errorBanner = .fileError(fileError)
            } else {
                errorBanner = .openFailed(error.localizedDescription)
            }
            HapticEngine.error()
        }
    }

    private func clearImportedFile() {
        HapticEngine.impactLight()
        importToken += 1
        fileRevision += 1
        cachedPDFKey = nil
        cachedPDFGrayscale = nil
        errorBanner = nil
        isLoadingFile = false
        isRenderingPreview = false
        model.kind = nil
        model.fileName = ""
        model.textContent = ""
        model.pdfData = nil
        model.pdfPageCount = 0
        model.startPage = 1
        model.endPage = 1
        model.previewImage = nil
    }

    private nonisolated static func readAndInspectFile(at url: URL) throws -> LoadedFileResult {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
           let fileSize = values.fileSize,
           fileSize > maxImportBytes {
            throw FileImportError.fileTooLarge(limitMB: maxImportBytes / (1024 * 1024))
        }

        let data = try Data(contentsOf: url)
        guard !data.isEmpty else {
            throw FileImportError.emptyFile
        }
        if data.count > maxImportBytes {
            throw FileImportError.fileTooLarge(limitMB: maxImportBytes / (1024 * 1024))
        }

        let ext = url.pathExtension.lowercased()
        let contentType = UTType(filenameExtension: ext)
        let isPDF = ext == "pdf"
            || contentType?.conforms(to: .pdf) == true
            || data.starts(with: "%PDF-".utf8)

        let fallbackName = isPDF ? "Imported Document.pdf" : "Imported File.txt"
        let fileName = url.lastPathComponent.isEmpty ? fallbackName : url.lastPathComponent

        if isPDF {
            guard let document = PDFDocument(data: data) else {
                throw FileImportError.invalidPDF
            }
            if document.isLocked {
                throw FileImportError.lockedPDF
            }
            guard document.pageCount > 0 else {
                throw FileImportError.invalidPDF
            }
            return LoadedFileResult(
                fileName: fileName,
                data: data,
                kind: .pdf(pageCount: document.pageCount)
            )
        }

        let isRTF = ext == "rtf"
            || contentType?.conforms(to: .rtf) == true
            || data.starts(with: "{\\rtf".utf8)

        return LoadedFileResult(
            fileName: fileName,
            data: data,
            kind: .text(isRTF: isRTF)
        )
    }

    private static func decodeTextData(_ data: Data, isRTF: Bool) -> String? {
        if isRTF,
           let attributed = try? NSAttributedString(
               data: data,
               options: [.documentType: NSAttributedString.DocumentType.rtf],
               documentAttributes: nil
           ) {
            return attributed.string
        }
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        return String(data: data, encoding: .isoLatin1)
    }

    // MARK: - Live PDF Preview Rendering

    private func recomputePDFPreviewIfNeeded() async {
        guard let key = currentPDFPreviewKey, let pdfData = model.pdfData else {
            isRenderingPreview = false
            return
        }

        isRenderingPreview = true

        // Short debounce avoids redundant renders during rapid stepper taps.
        do {
            try await Task.sleep(for: .milliseconds(25))
        } catch {
            return
        }
        guard !Task.isCancelled else { return }

        let renderKey = key.renderKey
        let targetWidth = renderKey.paperWidth
        let targetPage = renderKey.startPage
        let algorithm = key.dithering
        let existingGrayscale: GrayscaleImage? = (cachedPDFKey == renderKey) ? cachedPDFGrayscale : nil

        let result = await Task.detached(priority: .userInitiated) { () -> (GrayscaleImage?, UIImage?) in
            guard !Task.isCancelled else { return (nil, nil) }

            let grayscale: GrayscaleImage?
            if let existingGrayscale {
                grayscale = existingGrayscale
            } else {
                let pages = UIImageRasterBridge.renderPDFPages(
                    from: pdfData,
                    paperWidth: targetWidth,
                    maxPages: targetPage
                )
                let targetIndex = targetPage - 1
                grayscale = pages.indices.contains(targetIndex) ? pages[targetIndex] : pages.last
            }

            guard !Task.isCancelled, let grayscale else {
                return (nil, nil)
            }

            let bitmap = DitheringEngine.dither(grayscale, algorithm: algorithm)
            guard !Task.isCancelled else {
                return (grayscale, nil)
            }

            let preview = UIImageRasterBridge.makePreviewImage(from: bitmap)
            return (grayscale, preview)
        }.value

        guard !Task.isCancelled, currentPDFPreviewKey == key else {
            return
        }

        if let grayscale = result.0 {
            cachedPDFKey = renderKey
            cachedPDFGrayscale = grayscale
        }
        model.previewImage = result.1
        isRenderingPreview = false
    }
}
