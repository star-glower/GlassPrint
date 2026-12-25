import PhotosUI
import SwiftUI
import UIKit

public struct PhotoPrintEditorView: View {
    @Environment(\.appLanguage) private var lang
    @Binding private var model: PhotoPrintModel
    private let paperWidth: PaperWidth

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedPhotoboothItems: [PhotosPickerItem] = []
    @State private var selectedDocScanPhotoItem: PhotosPickerItem?
    @State private var showCameraSheet = false
    @State private var showDocumentScannerSheet = false
    @State private var showCameraUnavailableAlert = false
    @State private var isProcessing = false
    @State private var loadErrorMessage: String?
    @State private var cachedGrayscale: GrayscaleImage?
    @State private var cachedGrayscaleKey: GrayscaleCacheKey?
    @State private var cachedDocScanGrayscale: GrayscaleImage?
    @State private var cachedDocScanGrayscaleKey: GrayscaleCacheKey?

    private static let maxPhotoboothFrames = 4

    private static let photoboothDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy · MM · dd"
        return formatter
    }()

    public init(model: Binding<PhotoPrintModel>, paperWidth: PaperWidth) {
        self._model = model
        self.paperWidth = paperWidth
    }

    private struct GrayscaleCacheKey: Equatable {
        let sourceID: ObjectIdentifier
        let paperWidth: PaperWidth
    }

    private struct RecomputeKey: Equatable {
        let captureMode: PhotoCaptureMode
        let sourceID: ObjectIdentifier?
        let photoboothIDs: [ObjectIdentifier]
        let docScanID: ObjectIdentifier?
        let docScanOptions: DocumentScanOptions
        let showSprockets: Bool
        let stripTitle: String
        let paperWidth: PaperWidth
        let algorithm: DitheringAlgorithm
        let adjustments: ImageAdjustmentOptions
    }

    private var recomputeKey: RecomputeKey {
        RecomputeKey(
            captureMode: model.captureMode,
            sourceID: model.captureMode == .single ? model.sourceImage.map(ObjectIdentifier.init) : nil,
            photoboothIDs: model.captureMode == .photobooth ? model.photoboothImages.map(ObjectIdentifier.init) : [],
            docScanID: model.captureMode == .docScan ? model.docScanSourceImage.map(ObjectIdentifier.init) : nil,
            docScanOptions: model.captureMode == .docScan ? model.docScanOptions : DocumentScanOptions(),
            showSprockets: model.captureMode == .photobooth ? model.showSprockets : false,
            stripTitle: model.captureMode == .photobooth ? model.caption.trimmingCharacters(in: .whitespacesAndNewlines) : "",
            paperWidth: paperWidth,
            algorithm: model.ditheringAlgorithm,
            adjustments: model.adjustments
        )
    }

    private var hasActiveContent: Bool {
        switch model.captureMode {
        case .single:
            return model.sourceImage != nil
        case .photobooth:
            return !model.photoboothImages.isEmpty
        case .docScan:
            return model.docScanSourceImage != nil
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            modeCard
            sourceToolbar
            if let loadErrorMessage {
                inlineErrorBanner(loadErrorMessage)
            }
            if model.captureMode == .photobooth {
                photoboothStripCard
            }
            if model.captureMode == .docScan {
                docScanControlsCard
            }
            ditherPreviewSummaryCard
            ditheringCard
            adjustmentsCard
            presentationCard
        }
        .task(id: recomputeKey) {
            await recomputePreview(for: recomputeKey)
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                await loadSelectedPhoto(newItem)
            }
        }
        .onChange(of: selectedPhotoboothItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task {
                await loadSelectedPhotoboothPhotos(newItems)
            }
        }
        .onChange(of: selectedDocScanPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                await loadSelectedDocScanPhoto(newItem)
            }
        }
        .onChange(of: model.sourceImage.map(ObjectIdentifier.init)) { _, newID in
            if newID == nil {
                cachedGrayscale = nil
                cachedGrayscaleKey = nil
            }
        }
        .onChange(of: model.docScanSourceImage.map(ObjectIdentifier.init)) { _, newID in
            if newID == nil {
                cachedDocScanGrayscale = nil
                cachedDocScanGrayscaleKey = nil
            }
        }
        .sheet(isPresented: $showCameraSheet) {
            CameraImagePicker { image in
                HapticEngine.impactLight()
                loadErrorMessage = nil
                switch model.captureMode {
                case .photobooth:
                    appendPhotoboothImage(image)
                case .docScan:
                    model.docScanSourceImage = image
                case .single:
                    model.sourceImage = image
                }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showDocumentScannerSheet) {
            DocumentScannerView(
                onScan: { images in
                    showDocumentScannerSheet = false
                    guard let firstPage = images.first else { return }
                    HapticEngine.impactLight()
                    loadErrorMessage = images.count > 1
                        ? L10n.pick(
                            en: "Scanned \(images.count) pages. Using page 1 for thermal print.",
                            de: "\(images.count) Seiten gescannt. Seite 1 wird für den Thermodruck verwendet.",
                            ru: "Отсканировано страниц: \(images.count). Для термопечати выбрана страница 1.",
                            language: lang
                        )
                        : nil
                    model.docScanSourceImage = firstPage
                },
                onCancel: {
                    showDocumentScannerSheet = false
                },
                onFailure: { error in
                    showDocumentScannerSheet = false
                    loadErrorMessage = L10n.pick(
                        en: "Document scan failed: \(error.localizedDescription)",
                        de: "Dokumentenscan fehlgeschlagen: \(error.localizedDescription)",
                        ru: "Ошибка сканирования документа: \(error.localizedDescription)",
                        language: lang
                    )
                }
            )
            .ignoresSafeArea()
        }
        .alert(
            L10n.pick(
                en: "Camera Unavailable",
                de: "Kamera nicht verfügbar",
                ru: "Камера недоступна",
                language: lang
            ),
            isPresented: $showCameraUnavailableAlert
        ) {
            Button(
                model.isPhotoboothMode
                    ? L10n.pick(
                        en: "Load Sample Strip",
                        de: "Beispielstreifen laden",
                        ru: "Загрузить пример",
                        language: lang
                    )
                    : L10n.pick(
                        en: "Load Sample Graphic",
                        de: "Beispielgrafik laden",
                        ru: "Загрузить тест",
                        language: lang
                    )
            ) {
                if model.isPhotoboothMode {
                    loadSamplePhotoboothStrip()
                } else {
                    loadSampleGraphic()
                }
            }
            Button(L10n.pick(en: "OK", de: "OK", ru: "ОК", language: lang), role: .cancel) {}
        } message: {
            Text(
                L10n.pick(
                    en: "This device or Simulator does not have a hardware camera available. Choose a photo from your library, paste from the clipboard, or load a sample graphic to test dithering.",
                    de: "Dieses Gerät oder der Simulator hat keine Hardware-Kamera. Wähle ein Foto aus der Mediathek, füge eines aus der Zwischenablage ein oder lade eine Beispielgrafik zum Testen des Ditherings.",
                    ru: "На этом устройстве или в симуляторе нет камеры. Выберите фото из медиатеки, вставьте из буфера обмена или загрузите тестовую графику для проверки дизеринга.",
                    language: lang
                )
            )
        }
    }

    // MARK: - Mode Switcher

    private var modeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(
                L10n.pick(en: "Photo Mode", de: "Fotomodus", ru: "Режим фото", language: lang),
                selection: $model.captureMode
            ) {
                ForEach(PhotoCaptureMode.allCases) { mode in
                    Text(mode.displayName(for: lang)).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: model.captureMode) { _, _ in
                HapticEngine.impactLight()
                loadErrorMessage = nil
            }
        }
        .padding(10)
        .background(cardSurface)
    }

    // MARK: - Floating Source Controls

    private var sourceToolbar: some View {
        AdaptiveGlassContainer(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    switch model.captureMode {
                    case .photobooth:
                        PhotosPicker(
                            selection: $selectedPhotoboothItems,
                            maxSelectionCount: Self.maxPhotoboothFrames,
                            matching: .images,
                            photoLibrary: .shared()
                        ) {
                            Label(
                                model.photoboothImages.isEmpty
                                    ? L10n.pick(
                                        en: "Pick 1–4 Photos",
                                        de: "1–4 Fotos wählen",
                                        ru: "Выбрать 1–4 фото",
                                        language: lang
                                    )
                                    : L10n.pick(
                                        en: "Replace (1–4)",
                                        de: "Ersetzen (1–4)",
                                        ru: "Заменить (1–4)",
                                        language: lang
                                    ),
                                systemImage: "photo.stack"
                            )
                            .font(.subheadline.weight(.medium))
                        }
                        .adaptiveGlassButton(prominent: model.photoboothImages.isEmpty, tint: .blue)

                    case .docScan:
                        Button {
                            HapticEngine.impactLight()
                            if DocumentScannerView.isSupported {
                                loadErrorMessage = nil
                                showDocumentScannerSheet = true
                            } else {
                                loadErrorMessage = L10n.pick(
                                    en: "Document scanning is unavailable on this device or Simulator. Choose a photo from your library or paste one instead.",
                                    de: "Dokumentenscan ist auf diesem Gerät oder im Simulator nicht verfügbar. Wähle stattdessen ein Foto oder füge eines ein.",
                                    ru: "Сканирование документов недоступно на этом устройстве или в симуляторе. Выберите фото из медиатеки или вставьте из буфера.",
                                    language: lang
                                )
                            }
                        } label: {
                            Label(
                                L10n.pick(
                                    en: "Scan Document",
                                    de: "Dokument scannen",
                                    ru: "Сканировать",
                                    language: lang
                                ),
                                systemImage: "doc.text.viewfinder"
                            )
                            .font(.subheadline.weight(.medium))
                        }
                        .adaptiveGlassButton(prominent: model.docScanSourceImage == nil, tint: .blue)

                        PhotosPicker(
                            selection: $selectedDocScanPhotoItem,
                            matching: .images,
                            photoLibrary: .shared()
                        ) {
                            Label(
                                L10n.pick(
                                    en: "Choose from Photos",
                                    de: "Aus Fotos wählen",
                                    ru: "Из медиатеки",
                                    language: lang
                                ),
                                systemImage: "photo.on.rectangle"
                            )
                            .font(.subheadline.weight(.medium))
                        }
                        .adaptiveGlassButton(prominent: false)

                    case .single:
                        PhotosPicker(
                            selection: $selectedPhotoItem,
                            matching: .images,
                            photoLibrary: .shared()
                        ) {
                            Label(
                                L10n.pick(en: "Photos", de: "Fotos", ru: "Фото", language: lang),
                                systemImage: "photo.on.rectangle"
                            )
                            .font(.subheadline.weight(.medium))
                        }
                        .adaptiveGlassButton(prominent: model.sourceImage == nil, tint: .blue)
                    }

                    Button {
                        pasteFromClipboard()
                    } label: {
                        Label(L10n.t(.paste, lang), systemImage: "doc.on.clipboard")
                            .font(.subheadline.weight(.medium))
                    }
                    .adaptiveGlassButton(prominent: false)

                    if model.captureMode != .docScan {
                        Button {
                            HapticEngine.impactLight()
                            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                showCameraSheet = true
                            } else {
                                showCameraUnavailableAlert = true
                            }
                        } label: {
                            Label(
                                L10n.pick(en: "Camera", de: "Kamera", ru: "Камера", language: lang),
                                systemImage: "camera"
                            )
                            .font(.subheadline.weight(.medium))
                        }
                        .adaptiveGlassButton(prominent: false)

                        Button {
                            if model.isPhotoboothMode {
                                loadSamplePhotoboothStrip()
                            } else {
                                loadSampleGraphic()
                            }
                        } label: {
                            Label(
                                model.isPhotoboothMode
                                    ? L10n.pick(
                                        en: "Sample Strip",
                                        de: "Beispielstreifen",
                                        ru: "Пример полосы",
                                        language: lang
                                    )
                                    : L10n.pick(
                                        en: "Sample Graphic",
                                        de: "Beispielgrafik",
                                        ru: "Тестовая графика",
                                        language: lang
                                    ),
                                systemImage: model.isPhotoboothMode ? "film" : "doc.richtext"
                            )
                            .font(.subheadline.weight(.medium))
                        }
                        .adaptiveGlassButton(prominent: false)
                    }

                    if hasActiveContent {
                        Button(role: .destructive) {
                            clearCurrentMode()
                        } label: {
                            Label(L10n.t(.clear, lang), systemImage: "trash")
                                .font(.subheadline.weight(.medium))
                        }
                        .adaptiveGlassButton(prominent: false)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - Cards

    private var photoboothStripCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    L10n.pick(
                        en: "Film Strip Frames",
                        de: "Filmstreifen-Bilder",
                        ru: "Кадры фотополосы",
                        language: lang
                    ),
                    systemImage: "film.stack"
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(model.photoboothImages.count)/\(Self.maxPhotoboothFrames)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color(.secondarySystemFill), in: Capsule())
            }

            HStack(spacing: 10) {
                ForEach(0..<Self.maxPhotoboothFrames, id: \.self) { index in
                    photoboothSlot(at: index)
                }
            }

            Divider()

            Toggle(isOn: $model.showSprockets) {
                Label(
                    L10n.pick(
                        en: "Film Sprocket Holes",
                        de: "Filmperforation",
                        ru: "Перфорация плёнки",
                        language: lang
                    ),
                    systemImage: "film"
                )
                .font(.subheadline)
            }
            .onChange(of: model.showSprockets) { _, _ in
                HapticEngine.impactLight()
            }

            Text(
                L10n.pick(
                    en: "Select 1–4 photos for a vertical retro strip with borders, title header, and date stamp.",
                    de: "Wähle 1–4 Fotos für einen vertikalen Retro-Streifen mit Rahmen, Titelkopf und Datumsstempel.",
                    ru: "Выберите 1–4 фото для вертикальной ретро-полосы с рамками, заголовком и датой.",
                    language: lang
                )
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(cardSurface)
    }

    private func photoboothSlot(at index: Int) -> some View {
        let hasImage = index < model.photoboothImages.count
        return ZStack(alignment: .topTrailing) {
            Group {
                if hasImage {
                    Image(uiImage: model.photoboothImages[index])
                        .resizable()
                        .scaledToFill()
                } else {
                    VStack(spacing: 2) {
                        Text("\(index + 1)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.tertiarySystemFill))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 66)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        hasImage ? Color.primary.opacity(0.12) : Color.secondary.opacity(0.35),
                        style: hasImage
                            ? StrokeStyle(lineWidth: 1)
                            : StrokeStyle(lineWidth: 1, dash: [4, 3])
                    )
            )

            if hasImage {
                Button {
                    removePhotoboothImage(at: index)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.black.opacity(0.72))
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    L10n.pick(
                        en: "Remove frame \(index + 1)",
                        de: "Bild \(index + 1) entfernen",
                        ru: "Удалить кадр \(index + 1)",
                        language: lang
                    )
                )
            }
        }
    }

    private var docScanControlsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(
                    L10n.pick(
                        en: "Document Cleanup",
                        de: "Dokument-Aufbereitung",
                        ru: "Очистка документа",
                        language: lang
                    ),
                    systemImage: "doc.text.viewfinder"
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                Button(L10n.t(.reset, lang)) {
                    HapticEngine.impactLight()
                    model.docScanOptions = DocumentScanOptions()
                }
                .font(.caption.weight(.medium))
                .disabled(model.docScanOptions == DocumentScanOptions())
            }

            if !DocumentScannerView.isSupported {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(.secondary)
                    Text(
                        L10n.pick(
                            en: "Live camera document scanning requires a supported iPhone or iPad. Use Choose from Photos or Paste to clean up receipts here.",
                            de: "Live-Dokumentenscan erfordert ein unterstütztes iPhone oder iPad. Nutze „Aus Fotos wählen“ oder „Einfügen“ für Belege.",
                            ru: "Сканирование камерой доступно только на поддерживаемых iPhone и iPad. Используйте «Из медиатеки» или «Вставить».",
                            language: lang
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(.secondarySystemFill))
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(
                        L10n.pick(
                            en: "Clean Shadows",
                            de: "Schatten entfernen",
                            ru: "Удалить тени",
                            language: lang
                        ),
                        systemImage: "wand.and.rays"
                    )
                    .font(.caption.weight(.medium))
                    Spacer()
                    Text(String(format: "%.0f%%", model.docScanOptions.cleanStrength * 100))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $model.docScanOptions.cleanStrength, in: 0.0...1.0, step: 0.02)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(
                        L10n.pick(
                            en: "Contrast Boost",
                            de: "Kontrastverstärkung",
                            ru: "Усиление контраста",
                            language: lang
                        ),
                        systemImage: "circle.lefthalf.filled"
                    )
                    .font(.caption.weight(.medium))
                    Spacer()
                    Text(String(format: "%.2fx", model.docScanOptions.contrastBoost))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $model.docScanOptions.contrastBoost, in: 0.8...2.2, step: 0.02)
            }

            Divider()

            Toggle(isOn: $model.docScanOptions.sharpen) {
                Label(
                    L10n.pick(
                        en: "Sharpen Text",
                        de: "Text schärfen",
                        ru: "Резкость текста",
                        language: lang
                    ),
                    systemImage: "textformat"
                )
                .font(.subheadline)
            }
            .onChange(of: model.docScanOptions.sharpen) { _, _ in
                HapticEngine.impactLight()
            }

            Text(
                L10n.pick(
                    en: "Levels uneven paper lighting before dithering so receipts, forms, and whiteboard notes print crisp.",
                    de: "Gleicht ungleichmäßige Beleuchtung vor dem Dithering aus, damit Belege, Formulare und Notizen klar gedruckt werden.",
                    ru: "Выравнивает освещение бумаги перед дизерингом для чёткой печати чеков, бланков и записей.",
                    language: lang
                )
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(cardSurface)
    }

    private var ditherPreviewSummaryCard: some View {
        let activePreview: UIImage? = model.captureMode == .docScan ? model.docScanPreviewImage : model.previewImage
        let placeholderSymbol: String = {
            switch model.captureMode {
            case .photobooth: return "photo.stack"
            case .docScan: return "doc.text.viewfinder"
            case .single: return "photo.badge.plus"
            }
        }()

        return HStack(spacing: 12) {
            Group {
                if let preview = activePreview {
                    Image(uiImage: preview)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(4)
                        .background(Color.white)
                } else {
                    Image(systemName: placeholderSymbol)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(.tertiarySystemFill))
                }
            }
            .frame(width: 64, height: model.captureMode == .photobooth ? 76 : 64)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(summaryTitle)
                        .font(.subheadline.weight(.semibold))
                    if isProcessing {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }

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

    private var ditheringCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(
                    L10n.pick(
                        en: "Dithering Algorithm",
                        de: "Dithering-Verfahren",
                        ru: "Алгоритм дизеринга",
                        language: lang
                    )
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                Text(model.ditheringAlgorithm.displayName(for: lang))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.accentColor)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DitheringAlgorithm.allCases) { algorithm in
                        let isSelected = model.ditheringAlgorithm == algorithm
                        let localizedName = algorithm.displayName(for: lang)
                        Button {
                            guard model.ditheringAlgorithm != algorithm else { return }
                            HapticEngine.impactLight()
                            model.ditheringAlgorithm = algorithm
                        } label: {
                            Text(localizedName)
                                .font(.caption.weight(isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? Color.white : Color.primary)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? Color.accentColor : Color(.secondarySystemFill))
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            isSelected ? Color.clear : Color.primary.opacity(0.08),
                                            lineWidth: 1
                                        )
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(
                            L10n.pick(
                                en: "\(localizedName) dithering",
                                de: "\(localizedName)-Dithering",
                                ru: "Дизеринг \(localizedName)",
                                language: lang
                            )
                        )
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }
                .padding(.vertical, 1)
            }

            Text(algorithmHint(for: model.ditheringAlgorithm))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(cardSurface)
    }

    private var adjustmentsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(
                    L10n.pick(
                        en: "Image Adjustments",
                        de: "Bildanpassungen",
                        ru: "Настройки изображения",
                        language: lang
                    )
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                Button(L10n.t(.reset, lang)) {
                    HapticEngine.impactLight()
                    model.adjustments = ImageAdjustmentOptions()
                }
                .font(.caption.weight(.medium))
                .disabled(model.adjustments == ImageAdjustmentOptions())
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(
                        L10n.pick(en: "Brightness", de: "Helligkeit", ru: "Яркость", language: lang),
                        systemImage: "sun.max"
                    )
                    .font(.caption.weight(.medium))
                    Spacer()
                    Text(String(format: "%+.0f%%", model.adjustments.brightness * 100))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $model.adjustments.brightness, in: -0.5...0.5, step: 0.01)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(
                        L10n.pick(en: "Contrast", de: "Kontrast", ru: "Контрастность", language: lang),
                        systemImage: "circle.lefthalf.filled"
                    )
                    .font(.caption.weight(.medium))
                    Spacer()
                    Text(String(format: "%.2fx", model.adjustments.contrast))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $model.adjustments.contrast, in: 0.4...2.2, step: 0.02)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(
                        L10n.pick(
                            en: "Gamma / Darkness",
                            de: "Gamma / Schwärzung",
                            ru: "Гамма / Плотность",
                            language: lang
                        ),
                        systemImage: "flame"
                    )
                    .font(.caption.weight(.medium))
                    Spacer()
                    Text(String(format: "%.2f", model.adjustments.gamma))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $model.adjustments.gamma, in: 0.6...1.8, step: 0.02)
                Text(
                    L10n.pick(
                        en: "Lower brightens highlights • Higher deepens midtones for crisp thermal prints.",
                        de: "Niedriger hellt Lichter auf • Höher vertieft Mitteltöne für kräftigen Thermodruck.",
                        ru: "Меньше — светлее света • Больше — плотнее средние тона для чёткой термопечати.",
                        language: lang
                    )
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            if model.ditheringAlgorithm == .threshold {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(
                            L10n.pick(en: "Threshold", de: "Schwellenwert", ru: "Порог", language: lang),
                            systemImage: "slider.horizontal.3"
                        )
                        .font(.caption.weight(.medium))
                        Spacer()
                        Text("\(model.adjustments.threshold)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: thresholdDoubleBinding,
                        in: 32...224,
                        step: 1
                    )
                }
            }

            Divider()

            Toggle(isOn: $model.adjustments.invert) {
                Label(
                    L10n.pick(
                        en: "Invert Black & White",
                        de: "Schwarz & Weiß umkehren",
                        ru: "Инвертировать чёрный и белый",
                        language: lang
                    ),
                    systemImage: "circle.righthalf.filled"
                )
                .font(.subheadline)
            }
            .onChange(of: model.adjustments.invert) { _, _ in
                HapticEngine.impactLight()
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    private var presentationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(
                model.isPhotoboothMode
                    ? L10n.pick(en: "Strip Header", de: "Streifentitel", ru: "Заголовок полосы", language: lang)
                    : L10n.pick(en: "Print Presentation", de: "Druckdarstellung", ru: "Оформление печати", language: lang)
            )
            .font(.subheadline.weight(.semibold))

            TextField(
                model.isPhotoboothMode
                    ? L10n.pick(
                        en: "Strip title (e.g. Friday Night)",
                        de: "Streifentitel (z. B. Freitagabend)",
                        ru: "Заголовок полосы (напр., Вечер пятницы)",
                        language: lang
                    )
                    : L10n.pick(
                        en: "Optional caption below image",
                        de: "Optionale Bildunterschrift",
                        ru: "Подпись под изображением (необязательно)",
                        language: lang
                    ),
                text: $model.caption
            )
            .textFieldStyle(.roundedBorder)
            .submitLabel(.done)

            if !model.isPhotoboothMode {
                Toggle(isOn: $model.showBorderFrame) {
                    Label(
                        L10n.pick(
                            en: "Add Border Frame",
                            de: "Rahmen hinzufügen",
                            ru: "Добавить рамку",
                            language: lang
                        ),
                        systemImage: "rectangle.inset.filled"
                    )
                    .font(.subheadline)
                }
                .onChange(of: model.showBorderFrame) { _, _ in
                    HapticEngine.impactLight()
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

    // MARK: - Helpers

    private var summaryTitle: String {
        switch model.captureMode {
        case .photobooth:
            return model.photoboothImages.isEmpty
                ? L10n.pick(
                    en: "No Strip Photos",
                    de: "Keine Streifenfotos",
                    ru: "Нет фото для полосы",
                    language: lang
                )
                : L10n.pick(
                    en: "Photobooth Strip (\(model.photoboothImages.count))",
                    de: "Fotostreifen (\(model.photoboothImages.count))",
                    ru: "Фотополоса (\(model.photoboothImages.count))",
                    language: lang
                )
        case .docScan:
            return model.docScanSourceImage == nil
                ? L10n.pick(
                    en: "No Document Scanned",
                    de: "Kein Dokument gescannt",
                    ru: "Документ не отсканирован",
                    language: lang
                )
                : L10n.pick(
                    en: "Document Ready for Print",
                    de: "Dokument druckbereit",
                    ru: "Документ готов к печати",
                    language: lang
                )
        case .single:
            return model.sourceImage == nil
                ? L10n.pick(
                    en: "No Image Selected",
                    de: "Kein Bild ausgewählt",
                    ru: "Изображение не выбрано",
                    language: lang
                )
                : L10n.pick(
                    en: "Ready for Thermal Print",
                    de: "Bereit für Thermodruck",
                    ru: "Готово к термопечати",
                    language: lang
                )
        }
    }

    private var summarySubtitle: String {
        if !hasActiveContent {
            switch model.captureMode {
            case .photobooth:
                return L10n.pick(
                    en: "Pick 1–4 photos, paste from clipboard, or load the sample strip for \(paperWidth.dotWidth)-dot output.",
                    de: "Wähle 1–4 Fotos, füge aus der Zwischenablage ein oder lade den Beispielstreifen für \(paperWidth.dotWidth) Punkte.",
                    ru: "Выберите 1–4 фото, вставьте из буфера или загрузите пример для ширины \(paperWidth.dotWidth) точек.",
                    language: lang
                )
            case .docScan:
                return L10n.pick(
                    en: "Scan a receipt or note, pick from Photos, or paste an image for \(paperWidth.dotWidth)-dot cleanup.",
                    de: "Scanne einen Beleg oder eine Notiz, wähle aus Fotos oder füge ein Bild für \(paperWidth.dotWidth) Punkte ein.",
                    ru: "Отсканируйте чек или заметку, выберите из медиатеки или вставьте фото для ширины \(paperWidth.dotWidth) точек.",
                    language: lang
                )
            case .single:
                return L10n.pick(
                    en: "Pick a photo, paste from clipboard, capture one, or load the sample graphic for \(paperWidth.dotWidth)-dot dithering.",
                    de: "Wähle ein Foto, füge aus der Zwischenablage ein, nimm eines auf oder lade die Beispielgrafik für \(paperWidth.dotWidth)-Punkt-Dithering.",
                    ru: "Выберите фото, вставьте из буфера, снимите на камеру или загрузите тест для \(paperWidth.dotWidth) точек.",
                    language: lang
                )
            }
        }
        var parts = [paperWidth.displayName(for: lang), model.ditheringAlgorithm.displayName(for: lang)]
        if model.captureMode == .photobooth && model.showSprockets {
            parts.append(L10n.pick(en: "Sprockets", de: "Perforation", ru: "Перфорация", language: lang))
        } else if model.captureMode == .docScan && model.docScanOptions.cleanStrength > 0 {
            parts.append(
                L10n.pick(
                    en: "Shadow Clean \(Int((model.docScanOptions.cleanStrength * 100).rounded()))%",
                    de: "Schatten \(Int((model.docScanOptions.cleanStrength * 100).rounded()))%",
                    ru: "Очистка \(Int((model.docScanOptions.cleanStrength * 100).rounded()))%",
                    language: lang
                )
            )
        }
        return parts.joined(separator: " • ")
    }

    private var thresholdDoubleBinding: Binding<Double> {
        Binding(
            get: { Double(model.adjustments.threshold) },
            set: { newValue in
                let clamped = min(max(Int(newValue.rounded()), 32), 224)
                model.adjustments.threshold = UInt8(clamped)
            }
        )
    }

    private func algorithmHint(for algorithm: DitheringAlgorithm) -> String {
        switch algorithm {
        case .atkinson:
            L10n.pick(
                en: "Crisp high-contrast halftone tuned for thermal paper receipts and logos.",
                de: "Kontrastreiches Raster, abgestimmt auf Thermopapier-Belege und Logos.",
                ru: "Чёткий контрастный растр для термочеков и логотипов.",
                language: lang
            )
        case .floydSteinberg:
            L10n.pick(
                en: "Smooth error diffusion ideal for portraits and subtle photographic gradients.",
                de: "Weiche Fehlerdiffusion, ideal für Porträts und feine Fotoverläufe.",
                ru: "Плавное распределение ошибки для портретов и мягких полутонов.",
                language: lang
            )
        case .bayer4x4:
            L10n.pick(
                en: "Ordered cross-hatch matrix with retro newsprint charm and clean midtones.",
                de: "Geordnete Kreuzraster-Matrix im Retro-Zeitungsdruck mit klaren Mitteltönen.",
                ru: "Упорядоченная матрица в стиле газетной печати с чистыми средними тонами.",
                language: lang
            )
        case .sierraLite:
            L10n.pick(
                en: "Fast lightweight error diffusion balancing crisp detail and smooth shadows.",
                de: "Schnelle, leichte Fehlerdiffusion mit klaren Details und weichen Schatten.",
                ru: "Быстрое распределение ошибки с балансом резкости деталей и теней.",
                language: lang
            )
        case .threshold:
            L10n.pick(
                en: "Sharp pure black-and-white cutoff best for line art, diagrams, and text scans.",
                de: "Scharfe Schwarz-Weiß-Grenze für Strichgrafiken, Diagramme und Textscans.",
                ru: "Жёсткий чёрно-белый порог для графики, схем и сканов текста.",
                language: lang
            )
        }
    }

    private func clearCurrentMode() {
        HapticEngine.impactLight()
        loadErrorMessage = nil
        switch model.captureMode {
        case .photobooth:
            model.previewImage = nil
            model.photoboothImages = []
            selectedPhotoboothItems = []
        case .docScan:
            model.docScanSourceImage = nil
            model.docScanPreviewImage = nil
            cachedDocScanGrayscale = nil
            cachedDocScanGrayscaleKey = nil
            selectedDocScanPhotoItem = nil
        case .single:
            model.previewImage = nil
            model.sourceImage = nil
            cachedGrayscale = nil
            cachedGrayscaleKey = nil
            selectedPhotoItem = nil
        }
    }

    private func pasteFromClipboard() {
        HapticEngine.impactLight()
        switch ClipboardPrintHelper.inspectClipboard() {
        case .image(let image):
            loadErrorMessage = nil
            switch model.captureMode {
            case .photobooth:
                appendPhotoboothImage(image)
            case .docScan:
                model.docScanSourceImage = image
            case .single:
                model.sourceImage = image
            }
        case .url:
            loadErrorMessage = L10n.pick(
                en: "Clipboard contains a URL, not an image. Switch to QR/Label or Note to print links.",
                de: "Die Zwischenablage enthält eine URL, kein Bild. Wechsle zu QR/Etikett oder Notiz, um Links zu drucken.",
                ru: "В буфере обмена ссылка, а не изображение. Перейдите в QR/Этикетка или Заметка, чтобы распечатать ссылку.",
                language: lang
            )
        case .text:
            loadErrorMessage = L10n.pick(
                en: "Clipboard contains text, not an image. Switch to Note to paste text.",
                de: "Die Zwischenablage enthält Text, kein Bild. Wechsle zu Notiz, um Text einzufügen.",
                ru: "В буфере обмена текст, а не изображение. Перейдите в Заметку, чтобы вставить текст.",
                language: lang
            )
        case .empty:
            loadErrorMessage = L10n.pick(
                en: "No image found on the clipboard.",
                de: "Kein Bild in der Zwischenablage gefunden.",
                ru: "В буфере обмена нет изображения.",
                language: lang
            )
        }
    }

    private func appendPhotoboothImage(_ image: UIImage) {
        if model.photoboothImages.count >= Self.maxPhotoboothFrames {
            loadErrorMessage = L10n.pick(
                en: "Photobooth strip holds up to \(Self.maxPhotoboothFrames) photos. Remove a frame to add another.",
                de: "Der Fotostreifen fasst bis zu \(Self.maxPhotoboothFrames) Fotos. Entferne ein Bild, um ein weiteres hinzuzufügen.",
                ru: "В фотополосе может быть не более \(Self.maxPhotoboothFrames) фото. Удалите кадр, чтобы добавить новый.",
                language: lang
            )
            return
        }
        model.photoboothImages.append(image)
    }

    private func removePhotoboothImage(at index: Int) {
        guard model.photoboothImages.indices.contains(index) else { return }
        HapticEngine.impactLight()
        loadErrorMessage = nil
        model.photoboothImages.remove(at: index)
    }

    private func loadSelectedPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                loadErrorMessage = L10n.pick(
                    en: "Could not read image data from the selected photo.",
                    de: "Bilddaten des ausgewählten Fotos konnten nicht gelesen werden.",
                    ru: "Не удалось прочитать данные выбранного фото.",
                    language: lang
                )
                return
            }
            guard !Task.isCancelled else { return }
            guard let image = UIImage(data: data) else {
                loadErrorMessage = L10n.pick(
                    en: "The selected file could not be decoded as an image.",
                    de: "Die ausgewählte Datei konnte nicht als Bild decodiert werden.",
                    ru: "Не удалось декодировать выбранный файл как изображение.",
                    language: lang
                )
                return
            }
            HapticEngine.impactLight()
            loadErrorMessage = nil
            model.sourceImage = image
        } catch {
            if !Task.isCancelled {
                loadErrorMessage = L10n.pick(
                    en: "Failed to load photo: \(error.localizedDescription)",
                    de: "Foto konnte nicht geladen werden: \(error.localizedDescription)",
                    ru: "Не удалось загрузить фото: \(error.localizedDescription)",
                    language: lang
                )
            }
        }
    }

    private func loadSelectedPhotoboothPhotos(_ items: [PhotosPickerItem]) async {
        var loaded: [UIImage] = []
        var failedCount = 0

        for item in items.prefix(Self.maxPhotoboothFrames) {
            guard !Task.isCancelled else { return }
            do {
                if let data = try await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    loaded.append(image)
                } else {
                    failedCount += 1
                }
            } catch {
                if Task.isCancelled { return }
                failedCount += 1
            }
        }

        guard !Task.isCancelled else { return }
        selectedPhotoboothItems = []

        if loaded.isEmpty {
            loadErrorMessage = L10n.pick(
                en: "Could not read image data from the selected photos.",
                de: "Bilddaten der ausgewählten Fotos konnten nicht gelesen werden.",
                ru: "Не удалось прочитать данные выбранных фото.",
                language: lang
            )
            return
        }

        HapticEngine.impactLight()
        loadErrorMessage = failedCount > 0
            ? L10n.pick(
                en: "Loaded \(loaded.count) of \(items.count) photos; \(failedCount) could not be decoded.",
                de: "\(loaded.count) von \(items.count) Fotos geladen; \(failedCount) konnten nicht decodiert werden.",
                ru: "Загружено \(loaded.count) из \(items.count) фото; \(failedCount) не удалось декодировать.",
                language: lang
            )
            : nil
        model.photoboothImages = loaded
    }

    private func loadSelectedDocScanPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                loadErrorMessage = L10n.pick(
                    en: "Could not read image data from the selected photo.",
                    de: "Bilddaten des ausgewählten Fotos konnten nicht gelesen werden.",
                    ru: "Не удалось прочитать данные выбранного фото.",
                    language: lang
                )
                return
            }
            guard !Task.isCancelled else { return }
            guard let image = UIImage(data: data) else {
                loadErrorMessage = L10n.pick(
                    en: "The selected file could not be decoded as an image.",
                    de: "Die ausgewählte Datei konnte nicht als Bild decodiert werden.",
                    ru: "Не удалось декодировать выбранный файл как изображение.",
                    language: lang
                )
                return
            }
            HapticEngine.impactLight()
            loadErrorMessage = nil
            selectedDocScanPhotoItem = nil
            model.docScanSourceImage = image
        } catch {
            if !Task.isCancelled {
                loadErrorMessage = L10n.pick(
                    en: "Failed to load photo: \(error.localizedDescription)",
                    de: "Foto konnte nicht geladen werden: \(error.localizedDescription)",
                    ru: "Не удалось загрузить фото: \(error.localizedDescription)",
                    language: lang
                )
            }
        }
    }

    private func recomputePreview(for key: RecomputeKey) async {
        switch key.captureMode {
        case .photobooth:
            await recomputePhotoboothPreview(for: key)
        case .docScan:
            await recomputeDocScanPreview(for: key)
        case .single:
            await recomputeSinglePhotoPreview(for: key)
        }
    }

    private func recomputeDocScanPreview(for key: RecomputeKey) async {
        guard let docScanImage = model.docScanSourceImage else {
            cachedDocScanGrayscale = nil
            cachedDocScanGrayscaleKey = nil
            model.docScanPreviewImage = nil
            isProcessing = false
            return
        }

        let expectedSourceID = ObjectIdentifier(docScanImage)
        let width = key.paperWidth
        let algorithm = key.algorithm
        let adjustments = key.adjustments
        let scanOptions = key.docScanOptions
        let cacheKey = GrayscaleCacheKey(sourceID: expectedSourceID, paperWidth: width)
        let hitGrayscale = (cachedDocScanGrayscaleKey == cacheKey) ? cachedDocScanGrayscale : nil

        isProcessing = (hitGrayscale == nil)

        do {
            try await Task.sleep(for: .milliseconds(hitGrayscale == nil ? 20 : 16))
        } catch {
            return
        }
        guard !Task.isCancelled else { return }

        let result: (grayscale: GrayscaleImage?, preview: UIImage?) = await Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled else { return (nil, nil) }

            let grayscale: GrayscaleImage?
            if let hitGrayscale {
                grayscale = hitGrayscale
            } else {
                grayscale = UIImageRasterBridge.makeGrayscaleImage(from: docScanImage, targetWidth: width.dotWidth)
            }

            guard let grayscale, !Task.isCancelled else {
                return (nil, nil)
            }
            let enhanced = DocumentScanFilter.enhance(grayscale, options: scanOptions)
            guard !Task.isCancelled else {
                return (grayscale, nil)
            }
            let bitmap = DitheringEngine.dither(enhanced, algorithm: algorithm, options: adjustments)
            guard !Task.isCancelled else {
                return (grayscale, nil)
            }
            return (grayscale, UIImageRasterBridge.makePreviewImage(from: bitmap))
        }.value

        guard !Task.isCancelled, recomputeKey == key else {
            return
        }

        if let grayscale = result.grayscale {
            cachedDocScanGrayscale = grayscale
            cachedDocScanGrayscaleKey = cacheKey
        }
        model.docScanPreviewImage = result.preview
        isProcessing = false
    }

    private func recomputeSinglePhotoPreview(for key: RecomputeKey) async {
        guard let sourceImage = model.sourceImage else {
            cachedGrayscale = nil
            cachedGrayscaleKey = nil
            model.previewImage = nil
            isProcessing = false
            return
        }

        let expectedSourceID = ObjectIdentifier(sourceImage)
        let width = key.paperWidth
        let algorithm = key.algorithm
        let adjustments = key.adjustments
        let cacheKey = GrayscaleCacheKey(sourceID: expectedSourceID, paperWidth: width)
        let hitGrayscale = (cachedGrayscaleKey == cacheKey) ? cachedGrayscale : nil

        // Only flash the spinner when decoding/resizing a new image or paper width.
        isProcessing = (hitGrayscale == nil)

        // Tiny debounce coalesces rapid 120Hz slider updates while canceling superseded work.
        do {
            try await Task.sleep(for: .milliseconds(hitGrayscale == nil ? 20 : 16))
        } catch {
            return
        }
        guard !Task.isCancelled else { return }

        let result: (grayscale: GrayscaleImage?, preview: UIImage?) = await Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled else { return (nil, nil) }

            let grayscale: GrayscaleImage?
            if let hitGrayscale {
                grayscale = hitGrayscale
            } else {
                grayscale = UIImageRasterBridge.makeGrayscaleImage(from: sourceImage, targetWidth: width.dotWidth)
            }

            guard let grayscale, !Task.isCancelled else {
                return (nil, nil)
            }
            let bitmap = DitheringEngine.dither(grayscale, algorithm: algorithm, options: adjustments)
            guard !Task.isCancelled else {
                return (grayscale, nil)
            }
            return (grayscale, UIImageRasterBridge.makePreviewImage(from: bitmap))
        }.value

        guard !Task.isCancelled, recomputeKey == key else {
            return
        }

        if let grayscale = result.grayscale {
            cachedGrayscale = grayscale
            cachedGrayscaleKey = cacheKey
        }
        model.previewImage = result.preview
        isProcessing = false
    }

    private func recomputePhotoboothPreview(for key: RecomputeKey) async {
        let images = model.photoboothImages
        guard !images.isEmpty else {
            model.previewImage = nil
            isProcessing = false
            return
        }

        isProcessing = true
        let width = key.paperWidth
        let algorithm = key.algorithm
        let adjustments = key.adjustments
        let showSprockets = key.showSprockets
        let stripTitle = key.stripTitle.isEmpty ? "GLASSPRINT" : key.stripTitle
        let dateText = Self.photoboothDateFormatter.string(from: Date())

        do {
            try await Task.sleep(for: .milliseconds(30))
        } catch {
            return
        }
        guard !Task.isCancelled else { return }

        let preview = await Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled else { return nil as UIImage? }
            guard let bitmap = UIImageRasterBridge.renderPhotoboothStrip(
                images: images,
                title: stripTitle,
                dateText: dateText,
                showSprockets: showSprockets,
                paperWidth: width,
                algorithm: algorithm,
                options: adjustments
            ) else {
                return nil
            }
            guard !Task.isCancelled else { return nil }
            return UIImageRasterBridge.makePreviewImage(from: bitmap)
        }.value

        guard !Task.isCancelled, recomputeKey == key else {
            return
        }
        model.previewImage = preview
        isProcessing = false
    }

    private func loadSampleGraphic() {
        HapticEngine.impactLight()
        loadErrorMessage = nil
        model.sourceImage = Self.makeSampleReceiptGraphic(dotWidth: paperWidth.dotWidth, language: lang)
        if model.caption.isEmpty {
            model.caption = L10n.pick(
                en: "Sample halftone test • \(paperWidth.displayName(for: lang))",
                de: "Raster-Testgrafik • \(paperWidth.displayName(for: lang))",
                ru: "Тест растра • \(paperWidth.displayName(for: lang))",
                language: lang
            )
        }
    }

    private func loadSamplePhotoboothStrip() {
        HapticEngine.impactLight()
        loadErrorMessage = nil
        model.photoboothImages = Self.makeSamplePhotoboothFrames(dotWidth: paperWidth.dotWidth, language: lang)
        if model.caption.isEmpty {
            model.caption = L10n.pick(
                en: "GLASSPRINT BOOTH",
                de: "GLASSPRINT FOTOBOX",
                ru: "ФОТОБУДКА GLASSPRINT",
                language: lang
            )
        }
    }

    private static func makeSamplePhotoboothFrames(dotWidth: Int, language: AppLanguage = .english) -> [UIImage] {
        let width = CGFloat(max(dotWidth, 320))
        let height = (width * 0.72).rounded()
        let size = CGSize(width: width, height: height)

        let specs: [(label: String, symbol: String, startWhite: CGFloat, endWhite: CGFloat)] = [
            (
                L10n.pick(en: "FRAME 01 • SMILE", de: "BILD 01 • LÄCHELN", ru: "КАДР 01 • УЛЫБКА", language: language),
                "face.smiling.inverse",
                0.94,
                0.42
            ),
            (
                L10n.pick(en: "FRAME 02 • COFFEE", de: "BILD 02 • KAFFEE", ru: "КАДР 02 • КОФЕ", language: language),
                "cup.and.saucer.fill",
                0.88,
                0.30
            ),
            (
                L10n.pick(en: "FRAME 03 • CHEERS", de: "BILD 03 • PROST", ru: "КАДР 03 • УРА", language: language),
                "sparkles",
                0.96,
                0.36
            )
        ]

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let colorSpace = CGColorSpaceCreateDeviceGray()

        return specs.map { spec in
            renderer.image { context in
                let cg = context.cgContext
                let colors = [
                    UIColor(white: spec.startWhite, alpha: 1).cgColor,
                    UIColor(white: spec.endWhite, alpha: 1).cgColor
                ] as CFArray
                if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
                    cg.drawLinearGradient(
                        gradient,
                        start: CGPoint(x: 0, y: 0),
                        end: CGPoint(x: width, y: height),
                        options: []
                    )
                }

                let iconConfig = UIImage.SymbolConfiguration(pointSize: height * 0.42, weight: .bold)
                if let symbol = UIImage(systemName: spec.symbol, withConfiguration: iconConfig)?
                    .withTintColor(UIColor(white: 0.1, alpha: 1), renderingMode: .alwaysOriginal) {
                    let sSize = symbol.size
                    symbol.draw(
                        in: CGRect(
                            x: (width - sSize.width) / 2,
                            y: (height - sSize.height) / 2 - 12,
                            width: sSize.width,
                            height: sSize.height
                        )
                    )
                }

                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedSystemFont(ofSize: 20, weight: .bold),
                    .foregroundColor: UIColor.white
                ]
                let text = spec.label as NSString
                let textSize = text.size(withAttributes: attrs)
                text.draw(
                    at: CGPoint(x: (width - textSize.width) / 2, y: height - textSize.height - 18),
                    withAttributes: attrs
                )
            }
        }
    }

    private static func makeSampleReceiptGraphic(dotWidth: Int, language: AppLanguage = .english) -> UIImage {
        let width = CGFloat(max(dotWidth, 320))
        let height: CGFloat = 420
        let size = CGSize(width: width, height: height)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { context in
            let cg = context.cgContext

            // Crisp white base
            UIColor.white.setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            // Top header banner
            let margin: CGFloat = 20
            let innerWidth = width - margin * 2
            let bannerRect = CGRect(x: margin, y: 18, width: innerWidth, height: 68)
            UIColor(white: 0.08, alpha: 1).setFill()
            UIBezierPath(roundedRect: bannerRect, cornerRadius: 12).fill()

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 24, weight: .bold),
                .foregroundColor: UIColor.white
            ]
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 13, weight: .medium),
                .foregroundColor: UIColor(white: 0.85, alpha: 1)
            ]

            let title = "GLASSPRINT" as NSString
            let titleSize = title.size(withAttributes: titleAttrs)
            title.draw(
                at: CGPoint(x: (width - titleSize.width) / 2, y: 28),
                withAttributes: titleAttrs
            )

            let subtitle = L10n.pick(
                en: "TM-m30 HALFTONE TEST GRAPHIC",
                de: "TM-m30 RASTER-TESTGRAFIK",
                ru: "ТЕСТ РАСТРА TM-m30",
                language: language
            ) as NSString
            let subSize = subtitle.size(withAttributes: subAttrs)
            subtitle.draw(
                at: CGPoint(x: (width - subSize.width) / 2, y: 58),
                withAttributes: subAttrs
            )

            // Grayscale gradient strip (shows dithering differences clearly)
            let gradientRect = CGRect(x: margin, y: 106, width: innerWidth, height: 48)
            let colorSpace = CGColorSpaceCreateDeviceGray()
            let colors = [UIColor.black.cgColor, UIColor.white.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
                cg.saveGState()
                cg.clip(to: gradientRect)
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: gradientRect.minX, y: gradientRect.midY),
                    end: CGPoint(x: gradientRect.maxX, y: gradientRect.midY),
                    options: []
                )
                cg.restoreGState()
            }
            UIColor.black.setStroke()
            cg.setLineWidth(2)
            cg.stroke(gradientRect)

            // Left: shaded radial sphere for tonal dithering showcase
            let sphereRadius: CGFloat = 68
            let sphereCenter = CGPoint(x: margin + sphereRadius + 10, y: 254)
            let sphereLight = CGPoint(x: sphereCenter.x - 24, y: sphereCenter.y - 26)
            let sphereColors = [
                UIColor(white: 0.98, alpha: 1).cgColor,
                UIColor(white: 0.45, alpha: 1).cgColor,
                UIColor(white: 0.04, alpha: 1).cgColor
            ] as CFArray
            if let radial = CGGradient(colorsSpace: colorSpace, colors: sphereColors, locations: [0.0, 0.58, 1.0]) {
                cg.saveGState()
                let circlePath = UIBezierPath(
                    arcCenter: sphereCenter,
                    radius: sphereRadius,
                    startAngle: 0,
                    endAngle: .pi * 2,
                    clockwise: true
                )
                circlePath.addClip()
                cg.drawRadialGradient(
                    radial,
                    startCenter: sphereLight,
                    startRadius: 4,
                    endCenter: sphereCenter,
                    endRadius: sphereRadius + 6,
                    options: [.drawsAfterEndLocation]
                )
                cg.restoreGState()
                UIColor(white: 0.12, alpha: 1).setStroke()
                circlePath.lineWidth = 2
                circlePath.stroke()
            }

            // Right: thermal coffee cup badge + resolution bars
            let rightX = sphereCenter.x + sphereRadius + 24
            let rightWidth = max(width - margin - rightX, 100)

            let badgeRect = CGRect(x: rightX, y: 184, width: rightWidth, height: 84)
            UIColor(white: 0.94, alpha: 1).setFill()
            UIBezierPath(roundedRect: badgeRect, cornerRadius: 10).fill()
            UIColor.black.setStroke()
            cg.setLineWidth(1.5)
            UIBezierPath(roundedRect: badgeRect, cornerRadius: 10).stroke()

            let iconConfig = UIImage.SymbolConfiguration(pointSize: 38, weight: .regular)
            if let symbol = UIImage(systemName: "cup.and.saucer.fill", withConfiguration: iconConfig)?
                .withTintColor(.black, renderingMode: .alwaysOriginal) {
                let sSize = symbol.size
                symbol.draw(
                    in: CGRect(
                        x: badgeRect.midX - sSize.width / 2,
                        y: badgeRect.midY - sSize.height / 2,
                        width: sSize.width,
                        height: sSize.height
                    )
                )
            }

            // Fine line resolution bars
            let barsY: CGFloat = 284
            let barCount = 12
            let barSpacing = rightWidth / CGFloat(barCount)
            for i in 0..<barCount {
                let barX = rightX + CGFloat(i) * barSpacing
                let barW = max(1, barSpacing * (i % 2 == 0 ? 0.45 : 0.25))
                UIColor.black.setFill()
                cg.fill(CGRect(x: barX, y: barsY, width: barW, height: 36))
            }

            // Bottom checkerboard strip + caption footer
            let checkerY: CGFloat = 342
            let tileSize: CGFloat = 12
            let cols = Int(innerWidth / tileSize)
            for row in 0..<3 {
                for col in 0..<cols {
                    if (row + col).isMultiple(of: 2) {
                        UIColor(white: 0.15, alpha: 1).setFill()
                        cg.fill(
                            CGRect(
                                x: margin + CGFloat(col) * tileSize,
                                y: checkerY + CGFloat(row) * tileSize,
                                width: tileSize,
                                height: tileSize
                            )
                        )
                    }
                }
            }

            let footer = "ATKINSON • FLOYD • BAYER • SIERRA • \(L10n.pick(en: "THRESHOLD", de: "SCHWELLE", ru: "ПОРОГ", language: language))" as NSString
            let footerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 10, weight: .semibold),
                .foregroundColor: UIColor(white: 0.15, alpha: 1)
            ]
            let footerSize = footer.size(withAttributes: footerAttrs)
            footer.draw(
                at: CGPoint(x: (width - footerSize.width) / 2, y: 390),
                withAttributes: footerAttrs
            )
        }
    }
}

// MARK: - Camera Sheet Wrapper

private struct CameraImagePicker: UIViewControllerRepresentable {
    let onImagePicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(onImagePicked: onImagePicked, dismiss: dismiss)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onImagePicked: (UIImage) -> Void
        let dismiss: DismissAction

        init(onImagePicked: @escaping (UIImage) -> Void, dismiss: DismissAction) {
            self.onImagePicked = onImagePicked
            self.dismiss = dismiss
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                onImagePicked(image)
            }
            dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            dismiss()
        }
    }
}
