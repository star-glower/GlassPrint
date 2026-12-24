import PhotosUI
import SwiftUI
import UIKit

public struct PhotoPrintEditorView: View {
    @Binding private var model: PhotoPrintModel
    private let paperWidth: PaperWidth

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showCameraSheet = false
    @State private var showCameraUnavailableAlert = false
    @State private var isProcessing = false
    @State private var loadErrorMessage: String?

    public init(model: Binding<PhotoPrintModel>, paperWidth: PaperWidth) {
        self._model = model
        self.paperWidth = paperWidth
    }

    private struct RecomputeKey: Equatable {
        let sourceID: ObjectIdentifier?
        let paperWidth: PaperWidth
        let algorithm: DitheringAlgorithm
        let adjustments: ImageAdjustmentOptions
    }

    private var recomputeKey: RecomputeKey {
        RecomputeKey(
            sourceID: model.sourceImage.map { ObjectIdentifier($0) },
            paperWidth: paperWidth,
            algorithm: model.ditheringAlgorithm,
            adjustments: model.adjustments
        )
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            sourceToolbar
            if let loadErrorMessage {
                inlineErrorBanner(loadErrorMessage)
            }
            ditherPreviewSummaryCard
            ditheringCard
            adjustmentsCard
            presentationCard
        }
        .task(id: recomputeKey) {
            await recomputePreview()
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                await loadSelectedPhoto(newItem)
            }
        }
        .sheet(isPresented: $showCameraSheet) {
            CameraImagePicker { image in
                HapticEngine.impactLight()
                loadErrorMessage = nil
                model.sourceImage = image
            }
            .ignoresSafeArea()
        }
        .alert("Camera Unavailable", isPresented: $showCameraUnavailableAlert) {
            Button("Load Sample Graphic") {
                loadSampleGraphic()
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text("This device or Simulator does not have a hardware camera available. Choose a photo from your library or load the sample receipt graphic to test dithering.")
        }
    }

    // MARK: - Floating Source Controls

    private var sourceToolbar: some View {
        AdaptiveGlassContainer(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    PhotosPicker(
                        selection: $selectedPhotoItem,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        Label("Photos", systemImage: "photo.on.rectangle")
                            .font(.subheadline.weight(.medium))
                    }
                    .adaptiveGlassButton(prominent: model.sourceImage == nil, tint: .blue)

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
                        loadSampleGraphic()
                    } label: {
                        Label("Sample Receipt Graphic", systemImage: "doc.richtext")
                            .font(.subheadline.weight(.medium))
                    }
                    .adaptiveGlassButton(prominent: false)

                    if model.sourceImage != nil {
                        Button(role: .destructive) {
                            HapticEngine.impactLight()
                            model.sourceImage = nil
                            model.previewImage = nil
                            selectedPhotoItem = nil
                            loadErrorMessage = nil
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
                    Image(systemName: "photo.badge.plus")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(.tertiarySystemFill))
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(model.sourceImage == nil ? "No Image Selected" : "Ready for Thermal Print")
                        .font(.subheadline.weight(.semibold))
                    if isProcessing {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }

                Text(
                    model.sourceImage == nil
                        ? "Pick a photo, capture one, or load the sample graphic to test \(paperWidth.dotWidth)-dot dithering."
                        : "\(paperWidth.displayName) • \(model.ditheringAlgorithm.displayName)"
                )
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
            Text("Dithering Algorithm")
                .font(.subheadline.weight(.semibold))

            Picker("Dithering Algorithm", selection: $model.ditheringAlgorithm) {
                ForEach(DitheringAlgorithm.allCases) { algorithm in
                    Text(algorithmLabel(for: algorithm))
                        .tag(algorithm)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: model.ditheringAlgorithm) { _, _ in
                HapticEngine.impactLight()
            }

            Text(algorithmHint(for: model.ditheringAlgorithm))
                .font(.caption)
                .foregroundStyle(.secondary)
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
            Text("Print Presentation")
                .font(.subheadline.weight(.semibold))

            TextField("Optional caption below image", text: $model.caption)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.done)

            Toggle(isOn: $model.showBorderFrame) {
                Label("Add Border Frame", systemImage: "rectangle.inset.filled")
                    .font(.subheadline)
            }
            .onChange(of: model.showBorderFrame) { _, _ in
                HapticEngine.impactLight()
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

    private var thresholdDoubleBinding: Binding<Double> {
        Binding(
            get: { Double(model.adjustments.threshold) },
            set: { newValue in
                let clamped = min(max(Int(newValue.rounded()), 32), 224)
                model.adjustments.threshold = UInt8(clamped)
            }
        )
    }

    private func algorithmLabel(for algorithm: DitheringAlgorithm) -> String {
        switch algorithm {
        case .atkinson: "Atkinson"
        case .floydSteinberg: "Floyd-Steinberg"
        case .threshold: "Threshold"
        }
    }

    private func algorithmHint(for algorithm: DitheringAlgorithm) -> String {
        switch algorithm {
        case .atkinson:
            "Crisp high-contrast halftone tuned for thermal paper receipts and logos."
        case .floydSteinberg:
            "Smooth error diffusion ideal for portraits and subtle photographic gradients."
        case .threshold:
            "Sharp pure black-and-white cutoff best for line art, diagrams, and text scans."
        }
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

    private func recomputePreview() async {
        guard let sourceImage = model.sourceImage else {
            model.previewImage = nil
            isProcessing = false
            return
        }

        isProcessing = true
        let expectedSourceID = ObjectIdentifier(sourceImage)
        let width = paperWidth
        let algorithm = model.ditheringAlgorithm
        let adjustments = model.adjustments

        // Small debounce keeps slider scrubbing responsive while canceling superseded work.
        do {
            try await Task.sleep(for: .milliseconds(30))
        } catch {
            return
        }
        guard !Task.isCancelled else { return }

        let preview = await Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled else { return nil as UIImage? }
            guard let bitmap = UIImageRasterBridge.makeDitheredBitmap(
                from: sourceImage,
                paperWidth: width,
                algorithm: algorithm,
                options: adjustments
            ) else {
                return nil
            }
            guard !Task.isCancelled else { return nil }
            return UIImageRasterBridge.makePreviewImage(from: bitmap)
        }.value

        guard !Task.isCancelled,
              model.sourceImage.map(ObjectIdentifier.init) == expectedSourceID else {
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

            let footer = "ATKINSON  •  FLOYD-STEINBERG  •  THRESHOLD" as NSString
            let footerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: 11, weight: .semibold),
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
