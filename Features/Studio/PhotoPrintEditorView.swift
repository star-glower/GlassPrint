import PhotosUI
import SwiftUI
import UIKit

public struct PhotoPrintEditorView: View {
    @Binding private var model: PhotoPrintModel
    private let paperWidth: PaperWidth

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedPhotoboothItems: [PhotosPickerItem] = []
    @State private var showCameraSheet = false
    @State private var showCameraUnavailableAlert = false
    @State private var isProcessing = false
    @State private var loadErrorMessage: String?
    @State private var cachedGrayscale: GrayscaleImage?
    @State private var cachedGrayscaleKey: GrayscaleCacheKey?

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
        let isPhotoboothMode: Bool
        let sourceID: ObjectIdentifier?
        let photoboothIDs: [ObjectIdentifier]
        let showSprockets: Bool
        let stripTitle: String
        let paperWidth: PaperWidth
        let algorithm: DitheringAlgorithm
        let adjustments: ImageAdjustmentOptions
    }

    private var recomputeKey: RecomputeKey {
        RecomputeKey(
            isPhotoboothMode: model.isPhotoboothMode,
            sourceID: model.isPhotoboothMode ? nil : model.sourceImage.map(ObjectIdentifier.init),
            photoboothIDs: model.isPhotoboothMode ? model.photoboothImages.map(ObjectIdentifier.init) : [],
            showSprockets: model.isPhotoboothMode ? model.showSprockets : false,
            stripTitle: model.isPhotoboothMode ? model.caption.trimmingCharacters(in: .whitespacesAndNewlines) : "",
            paperWidth: paperWidth,
            algorithm: model.ditheringAlgorithm,
            adjustments: model.adjustments
        )
    }

    private var hasActiveContent: Bool {
        model.isPhotoboothMode ? !model.photoboothImages.isEmpty : model.sourceImage != nil
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            modeCard
            sourceToolbar
            if let loadErrorMessage {
                inlineErrorBanner(loadErrorMessage)
            }
            if model.isPhotoboothMode {
                photoboothStripCard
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
        .onChange(of: model.sourceImage.map(ObjectIdentifier.init)) { _, newID in
            if newID == nil {
                cachedGrayscale = nil
                cachedGrayscaleKey = nil
            }
        }
        .sheet(isPresented: $showCameraSheet) {
            CameraImagePicker { image in
                HapticEngine.impactLight()
                loadErrorMessage = nil
                if model.isPhotoboothMode {
                    appendPhotoboothImage(image)
                } else {
                    model.sourceImage = image
                }
            }
            .ignoresSafeArea()
        }
        .alert("Camera Unavailable", isPresented: $showCameraUnavailableAlert) {
            Button(model.isPhotoboothMode ? "Load Sample Strip" : "Load Sample Graphic") {
                if model.isPhotoboothMode {
                    loadSamplePhotoboothStrip()
                } else {
                    loadSampleGraphic()
                }
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text("This device or Simulator does not have a hardware camera available. Choose a photo from your library, paste from the clipboard, or load a sample graphic to test dithering.")
        }
    }

    // MARK: - Mode Switcher

    private var modeCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Photo Mode", selection: $model.isPhotoboothMode) {
                Text("Single Photo").tag(false)
                Text("Photobooth Strip").tag(true)
            }
            .pickerStyle(.segmented)
            .onChange(of: model.isPhotoboothMode) { _, _ in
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
                    if model.isPhotoboothMode {
                        PhotosPicker(
                            selection: $selectedPhotoboothItems,
                            maxSelectionCount: Self.maxPhotoboothFrames,
                            matching: .images,
                            photoLibrary: .shared()
                        ) {
                            Label(
                                model.photoboothImages.isEmpty ? "Pick 1–4 Photos" : "Replace (1–4)",
                                systemImage: "photo.stack"
                            )
                            .font(.subheadline.weight(.medium))
                        }
                        .adaptiveGlassButton(prominent: model.photoboothImages.isEmpty, tint: .blue)
                    } else {
                        PhotosPicker(
                            selection: $selectedPhotoItem,
                            matching: .images,
                            photoLibrary: .shared()
                        ) {
                            Label("Photos", systemImage: "photo.on.rectangle")
                                .font(.subheadline.weight(.medium))
                        }
                        .adaptiveGlassButton(prominent: model.sourceImage == nil, tint: .blue)
                    }

                    Button {
                        pasteFromClipboard()
                    } label: {
                        Label("Paste", systemImage: "doc.on.clipboard")
                            .font(.subheadline.weight(.medium))
                    }
                    .adaptiveGlassButton(prominent: false)

                    Button {
                        HapticEngine.impactLight()
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            showCameraSheet = true
                        } else {
                            showCameraUnavailableAlert = true
                        }
                    } label: {
                        Label("Camera", systemImage: "camera")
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
                            model.isPhotoboothMode ? "Sample Strip" : "Sample Graphic",
                            systemImage: model.isPhotoboothMode ? "film" : "doc.richtext"
                        )
                        .font(.subheadline.weight(.medium))
                    }
                    .adaptiveGlassButton(prominent: false)

                    if hasActiveContent {
                        Button(role: .destructive) {
                            clearCurrentMode()
                        } label: {
                            Label("Clear", systemImage: "trash")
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
                Label("Film Strip Frames", systemImage: "film.stack")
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
                Label("Film Sprocket Holes", systemImage: "film")
                    .font(.subheadline)
            }
            .onChange(of: model.showSprockets) { _, _ in
                HapticEngine.impactLight()
            }

            Text("Select 1–4 photos for a vertical retro strip with borders, title header, and date stamp.")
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
                .accessibilityLabel("Remove frame \(index + 1)")
            }
        }
    }

    private var ditherPreviewSummaryCard: some View {
        HStack(spacing: 12) {
            Group {
                if let preview = model.previewImage {
                    Image(uiImage: preview)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(4)
                        .background(Color.white)
                } else {
                    Image(systemName: model.isPhotoboothMode ? "photo.stack" : "photo.badge.plus")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(.tertiarySystemFill))
                }
            }
            .frame(width: 64, height: model.isPhotoboothMode ? 76 : 64)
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
                Text("Dithering Algorithm")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(model.ditheringAlgorithm.displayName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.accentColor)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DitheringAlgorithm.allCases) { algorithm in
                        let isSelected = model.ditheringAlgorithm == algorithm
                        Button {
                            guard model.ditheringAlgorithm != algorithm else { return }
                            HapticEngine.impactLight()
                            model.ditheringAlgorithm = algorithm
                        } label: {
                            Text(algorithm.displayName)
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
                        .accessibilityLabel("\(algorithm.displayName) dithering")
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
                Text("Image Adjustments")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Reset") {
                    HapticEngine.impactLight()
                    model.adjustments = ImageAdjustmentOptions()
                }
                .font(.caption.weight(.medium))
                .disabled(model.adjustments == ImageAdjustmentOptions())
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Brightness", systemImage: "sun.max")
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
                    Label("Contrast", systemImage: "circle.lefthalf.filled")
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
                    Label("Gamma / Darkness", systemImage: "flame")
                        .font(.caption.weight(.medium))
                    Spacer()
                    Text(String(format: "%.2f", model.adjustments.gamma))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $model.adjustments.gamma, in: 0.6...1.8, step: 0.02)
                Text("Lower brightens highlights • Higher deepens midtones for crisp thermal prints.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if model.ditheringAlgorithm == .threshold {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Threshold", systemImage: "slider.horizontal.3")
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
                Label("Invert Black & White", systemImage: "circle.righthalf.filled")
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
            Text(model.isPhotoboothMode ? "Strip Header" : "Print Presentation")
                .font(.subheadline.weight(.semibold))

            TextField(
                model.isPhotoboothMode ? "Strip title (e.g. Friday Night)" : "Optional caption below image",
                text: $model.caption
            )
            .textFieldStyle(.roundedBorder)
            .submitLabel(.done)

            if !model.isPhotoboothMode {
                Toggle(isOn: $model.showBorderFrame) {
                    Label("Add Border Frame", systemImage: "rectangle.inset.filled")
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
        if model.isPhotoboothMode {
            return model.photoboothImages.isEmpty
                ? "No Strip Photos"
                : "Photobooth Strip (\(model.photoboothImages.count))"
        }
        return model.sourceImage == nil ? "No Image Selected" : "Ready for Thermal Print"
    }

    private var summarySubtitle: String {
        if !hasActiveContent {
            return model.isPhotoboothMode
                ? "Pick 1–4 photos, paste from clipboard, or load the sample strip for \(paperWidth.dotWidth)-dot output."
                : "Pick a photo, paste from clipboard, capture one, or load the sample graphic for \(paperWidth.dotWidth)-dot dithering."
        }
        var parts = [paperWidth.displayName, model.ditheringAlgorithm.displayName]
        if model.isPhotoboothMode && model.showSprockets {
            parts.append("Sprockets")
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
            "Crisp high-contrast halftone tuned for thermal paper receipts and logos."
        case .floydSteinberg:
            "Smooth error diffusion ideal for portraits and subtle photographic gradients."
        case .bayer4x4:
            "Ordered cross-hatch matrix with retro newsprint charm and clean midtones."
        case .sierraLite:
            "Fast lightweight error diffusion balancing crisp detail and smooth shadows."
        case .threshold:
            "Sharp pure black-and-white cutoff best for line art, diagrams, and text scans."
        }
    }

    private func clearCurrentMode() {
        HapticEngine.impactLight()
        loadErrorMessage = nil
        model.previewImage = nil
        if model.isPhotoboothMode {
            model.photoboothImages = []
            selectedPhotoboothItems = []
        } else {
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
            if model.isPhotoboothMode {
                appendPhotoboothImage(image)
            } else {
                model.sourceImage = image
            }
        case .url:
            loadErrorMessage = "Clipboard contains a URL, not an image. Switch to QR/Label or Note to print links."
        case .text:
            loadErrorMessage = "Clipboard contains text, not an image. Switch to Note to paste text."
        case .empty:
            loadErrorMessage = "No image found on the clipboard."
        }
    }

    private func appendPhotoboothImage(_ image: UIImage) {
        if model.photoboothImages.count >= Self.maxPhotoboothFrames {
            loadErrorMessage = "Photobooth strip holds up to \(Self.maxPhotoboothFrames) photos. Remove a frame to add another."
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
                loadErrorMessage = "Could not read image data from the selected photo."
                return
            }
            guard !Task.isCancelled else { return }
            guard let image = UIImage(data: data) else {
                loadErrorMessage = "The selected file could not be decoded as an image."
                return
            }
            HapticEngine.impactLight()
            loadErrorMessage = nil
            model.sourceImage = image
        } catch {
            if !Task.isCancelled {
                loadErrorMessage = "Failed to load photo: \(error.localizedDescription)"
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
            loadErrorMessage = "Could not read image data from the selected photos."
            return
        }

        HapticEngine.impactLight()
        loadErrorMessage = failedCount > 0
            ? "Loaded \(loaded.count) of \(items.count) photos; \(failedCount) could not be decoded."
            : nil
        model.photoboothImages = loaded
    }

    private func recomputePreview(for key: RecomputeKey) async {
        if key.isPhotoboothMode {
            await recomputePhotoboothPreview(for: key)
        } else {
            await recomputeSinglePhotoPreview(for: key)
        }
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
        model.sourceImage = Self.makeSampleReceiptGraphic(dotWidth: paperWidth.dotWidth)
        if model.caption.isEmpty {
            model.caption = "Sample halftone test • \(paperWidth.displayName)"
        }
    }

    private func loadSamplePhotoboothStrip() {
        HapticEngine.impactLight()
        loadErrorMessage = nil
        model.photoboothImages = Self.makeSamplePhotoboothFrames(dotWidth: paperWidth.dotWidth)
        if model.caption.isEmpty {
            model.caption = "GLASSPRINT BOOTH"
        }
    }

    private static func makeSamplePhotoboothFrames(dotWidth: Int) -> [UIImage] {
        let width = CGFloat(max(dotWidth, 320))
        let height = (width * 0.72).rounded()
        let size = CGSize(width: width, height: height)

        let specs: [(label: String, symbol: String, startWhite: CGFloat, endWhite: CGFloat)] = [
            ("FRAME 01 • SMILE", "face.smiling.inverse", 0.94, 0.42),
            ("FRAME 02 • COFFEE", "cup.and.saucer.fill", 0.88, 0.30),
            ("FRAME 03 • CHEERS", "sparkles", 0.96, 0.36)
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

    private static func makeSampleReceiptGraphic(dotWidth: Int) -> UIImage {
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

            let subtitle = "TM-m30 HALFTONE TEST GRAPHIC" as NSString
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

            let footer = "ATKINSON • FLOYD • BAYER • SIERRA • THRESHOLD" as NSString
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
