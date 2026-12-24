import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct DrawingCanvasView: View {
    struct Stroke: Identifiable, Equatable, Sendable {
        let id: UUID
        var points: [CGPoint]
        var lineWidth: CGFloat
        var isEraser: Bool

        init(
            id: UUID = UUID(),
            points: [CGPoint],
            lineWidth: CGFloat,
            isEraser: Bool = false
        ) {
            self.id = id
            self.points = points
            self.lineWidth = lineWidth
            self.isEraser = isEraser
        }
    }

    private enum PenThickness: CGFloat, CaseIterable, Identifiable {
        case thin = 2
        case medium = 5
        case bold = 10
        case marker = 18

        var id: CGFloat { rawValue }

        var label: String {
            switch self {
            case .thin: return "Thin 2pt"
            case .medium: return "Medium 5pt"
            case .bold: return "Bold 10pt"
            case .marker: return "Marker 18pt"
            }
        }

        var dotPreviewSize: CGFloat {
            switch self {
            case .thin: return 4
            case .medium: return 7
            case .bold: return 11
            case .marker: return 16
            }
        }
    }

    private enum GuideOverlay: String, CaseIterable, Identifiable {
        case blank
        case grid
        case ruled

        var id: String { rawValue }

        var title: String {
            switch self {
            case .blank: return "Blank"
            case .grid: return "Grid"
            case .ruled: return "Ruled"
            }
        }
    }

    private enum PresetStamp: String, CaseIterable, Identifiable {
        case star
        case checkmark
        case signatureLine
        case arrow

        var id: String { rawValue }

        var title: String {
            switch self {
            case .star: return "Star"
            case .checkmark: return "Checkmark"
            case .signatureLine: return "Signature Line"
            case .arrow: return "Arrow"
            }
        }

        var systemImage: String {
            switch self {
            case .star: return "star"
            case .checkmark: return "checkmark"
            case .signatureLine: return "signature"
            case .arrow: return "arrow.right"
            }
        }
    }

    private static let maxUndoSteps = 40
    private static let canvasHeight: CGFloat = 276

    @Binding private var model: DrawingPrintModel
    private let paperWidth: PaperWidth

    @State private var committedStrokes: [Stroke] = []
    @State private var committedRevision = 0
    @State private var activeStroke: Stroke?
    @State private var undoStack: [[Stroke]] = []
    @State private var redoStack: [[Stroke]] = []

    @State private var selectedThickness: PenThickness = .medium
    @State private var isEraser = false
    @State private var selectedGuide: GuideOverlay = .blank
    @State private var canvasSize: CGSize = .zero
    @State private var stampCounter = 0

    @State private var isRendering = false
    @State private var renderTask: Task<Void, Never>?
    @State private var renderGeneration = 0

    @FocusState private var isTitleFocused: Bool

    public init(model: Binding<DrawingPrintModel>, paperWidth: PaperWidth) {
        self._model = model
        self.paperWidth = paperWidth
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            titleCard
            canvasCard
            toolsCard
            stampsCard
        }
        .onChange(of: paperWidth) { _, _ in
            guard !committedStrokes.isEmpty else { return }
            scheduleRender(debounceMilliseconds: 60)
        }
        .onDisappear {
            renderTask?.cancel()
            renderTask = nil
        }
    }

    // MARK: - Title Card

    private var titleCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Title")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            HStack(spacing: 8) {
                TextField("Quick Doodle or Signature", text: $model.title)
                    .textFieldStyle(.plain)
                    .font(.body.weight(.semibold))
                    .focused($isTitleFocused)
                    .submitLabel(.done)
                    .onSubmit {
                        isTitleFocused = false
                    }

                if isTitleFocused {
                    Button("Done") {
                        isTitleFocused = false
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .buttonStyle(.plain)
                } else if !model.title.isEmpty {
                    Button {
                        HapticEngine.impactLight()
                        model.title = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear title")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Drawing Canvas Card

    private var canvasCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(isEraser ? "Eraser Active" : "Draw or Sign", systemImage: isEraser ? "eraser.fill" : "scribble.variable")
                    .font(.subheadline.weight(.semibold))

                Spacer()

                if isRendering {
                    ProgressView()
                        .controlSize(.mini)
                }

                Picker("Guide Overlay", selection: $selectedGuide) {
                    ForEach(GuideOverlay.allCases) { guide in
                        Text(guide.title).tag(guide)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 186)
                .onChange(of: selectedGuide) { _, _ in
                    HapticEngine.impactLight()
                }
            }

            drawingSurface
                .frame(maxWidth: .infinity)
                .frame(height: Self.canvasHeight)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isEraser ? Color.orange.opacity(0.6) : Color.black.opacity(0.14),
                            lineWidth: isEraser ? 1.5 : 1.0
                        )
                )

            HStack(spacing: 8) {
                Text(statusSummaryText)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)

                Spacer()

                actionPillButton(
                    title: "Undo",
                    systemImage: "arrow.uturn.backward",
                    isEnabled: !undoStack.isEmpty,
                    tint: .primary,
                    action: undo
                )

                actionPillButton(
                    title: "Redo",
                    systemImage: "arrow.uturn.forward",
                    isEnabled: !redoStack.isEmpty,
                    tint: .primary,
                    action: redo
                )

                actionPillButton(
                    title: "Clear",
                    systemImage: "trash",
                    isEnabled: !committedStrokes.isEmpty || activeStroke != nil,
                    tint: .red,
                    action: clearCanvas
                )
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    private var drawingSurface: some View {
        ZStack {
            // Crisp white thermal paper sheet
            Color.white

            // Non-printed guide overlay sits below ink so it never bakes into output
            GuideOverlayCanvas(guide: selectedGuide)
                .allowsHitTesting(false)

            if committedStrokes.isEmpty && activeStroke == nil {
                VStack(spacing: 6) {
                    Image(systemName: "scribble.variable")
                        .font(.title2)
                        .foregroundStyle(Color.black.opacity(0.24))
                    Text("Sign or doodle with your finger")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.black.opacity(0.32))
                }
                .allowsHitTesting(false)
            }

            // Isolated compositing group lets eraser strokes punch through committed ink
            // via .destinationOut while revealing the clean guide overlay beneath.
            // Committed strokes and the active stroke stay in separate Canvas layers so
            // 120Hz drags only re-rasterize the single live stroke.
            ZStack {
                CommittedStrokesLayer(strokes: committedStrokes, revision: committedRevision)
                    .equatable()
                    .drawingGroup(opaque: false)

                LiveStrokeLayer(stroke: activeStroke)
            }
            .compositingGroup()
            .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        if proxy.size != canvasSize {
                            canvasSize = proxy.size
                        }
                    }
                    .onChange(of: proxy.size) { _, newSize in
                        canvasSize = newSize
                        if !committedStrokes.isEmpty {
                            scheduleRender(debounceMilliseconds: 100)
                        }
                    }
            }
        }
        .highPriorityGesture(drawingGesture)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Drawing canvas")
        .accessibilityHint("Drag to draw a freehand doodle or signature. Current tool: \(isEraser ? "Eraser" : selectedThickness.label).")
    }

    private var drawingGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                isTitleFocused = false
                let point = clampedPoint(value.location)
                if var current = activeStroke {
                    if let last = current.points.last {
                        let dx = point.x - last.x
                        let dy = point.y - last.y
                        if (dx * dx + dy * dy) < 0.25 {
                            return
                        }
                    }
                    current.points.append(point)
                    activeStroke = current
                } else {
                    activeStroke = Stroke(
                        points: [point],
                        lineWidth: effectiveLineWidth,
                        isEraser: isEraser
                    )
                }
            }
            .onEnded { value in
                let finalPoint = clampedPoint(value.location)
                var finished = activeStroke ?? Stroke(
                    points: [finalPoint],
                    lineWidth: effectiveLineWidth,
                    isEraser: isEraser
                )
                if let last = finished.points.last {
                    let dx = finalPoint.x - last.x
                    let dy = finalPoint.y - last.y
                    if (dx * dx + dy * dy) >= 0.25 {
                        finished.points.append(finalPoint)
                    }
                } else {
                    finished.points.append(finalPoint)
                }

                activeStroke = nil
                pushUndoSnapshot()
                committedStrokes.append(finished)
                committedRevision += 1
                scheduleRender(debounceMilliseconds: 60)
            }
    }

    // MARK: - Pen & Eraser Tools Card

    private var toolsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Brush & Eraser")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Spacer()

                Text(isEraser ? "Erasing (\(Int(effectiveLineWidth))pt)" : "\(selectedThickness.label)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PenThickness.allCases) { thickness in
                        let isSelected = !isEraser && selectedThickness == thickness
                        Button {
                            HapticEngine.impactLight()
                            selectedThickness = thickness
                            isEraser = false
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(isSelected ? Color.accentColor : Color.primary)
                                    .frame(width: thickness.dotPreviewSize, height: thickness.dotPreviewSize)
                                    .frame(width: 16, height: 16)

                                Text(thickness.label)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? Color.accentColor : .primary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                isSelected ? Color.accentColor.opacity(0.16) : Color(.tertiarySystemFill),
                                in: Capsule()
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        isSelected ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                                        lineWidth: isSelected ? 1.25 : 0.75
                                    )
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(thickness.label)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }

                    Button {
                        HapticEngine.impactLight()
                        isEraser.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isEraser ? "eraser.fill" : "eraser")
                                .font(.caption.weight(.semibold))
                            Text("Eraser")
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isEraser ? Color.orange : .primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            isEraser ? Color.orange.opacity(0.18) : Color(.tertiarySystemFill),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isEraser ? Color.orange.opacity(0.65) : Color.primary.opacity(0.08),
                                    lineWidth: isEraser ? 1.25 : 0.75
                                )
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Eraser")
                    .accessibilityAddTraits(isEraser ? .isSelected : [])
                }
                .padding(.vertical, 2)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Quick Preset Stamps Card

    private var stampsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick Preset Stamps")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PresetStamp.allCases) { stamp in
                        Button {
                            insertStamp(stamp)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: stamp.systemImage)
                                    .font(.caption.weight(.semibold))
                                Text(stamp.title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                            )
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Insert \(stamp.title) stamp")
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(14)
        .background(cardSurface)
    }

    // MARK: - Reusable Surfaces & Controls

    private var cardSurface: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(.tertiarySystemGroupedBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }

    private func actionPillButton(
        title: String,
        systemImage: String,
        isEnabled: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isEnabled ? tint : Color.secondary.opacity(0.6))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Color(.tertiarySystemFill).opacity(isEnabled ? 1.0 : 0.6),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(isEnabled ? 0.08 : 0.04), lineWidth: 0.75)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(title)
    }

    // MARK: - Actions & Undo/Redo

    private var effectiveLineWidth: CGFloat {
        isEraser ? max(selectedThickness.rawValue * 2.0, 14.0) : selectedThickness.rawValue
    }

    private var statusSummaryText: String {
        if let bitmap = model.renderedBitmap {
            return "\(bitmap.width)×\(bitmap.height) dots • \(paperWidth.displayName)"
        }
        return "\(paperWidth.displayName) • Threshold 1-bit"
    }

    private func clampedPoint(_ point: CGPoint) -> CGPoint {
        guard canvasSize.width > 0, canvasSize.height > 0 else { return point }
        return CGPoint(
            x: min(max(point.x, 0), canvasSize.width),
            y: min(max(point.y, 0), canvasSize.height)
        )
    }

    private func pushUndoSnapshot() {
        undoStack.append(committedStrokes)
        if undoStack.count > Self.maxUndoSteps {
            undoStack.removeFirst(undoStack.count - Self.maxUndoSteps)
        }
        redoStack.removeAll()
    }

    private func undo() {
        guard let previous = undoStack.popLast() else { return }
        HapticEngine.impactLight()
        redoStack.append(committedStrokes)
        committedStrokes = previous
        committedRevision += 1
        activeStroke = nil
        if committedStrokes.isEmpty {
            clearRenderedOutput()
        } else {
            scheduleRender(debounceMilliseconds: 50)
        }
    }

    private func redo() {
        guard let next = redoStack.popLast() else { return }
        HapticEngine.impactLight()
        undoStack.append(committedStrokes)
        committedStrokes = next
        committedRevision += 1
        activeStroke = nil
        if committedStrokes.isEmpty {
            clearRenderedOutput()
        } else {
            scheduleRender(debounceMilliseconds: 50)
        }
    }

    private func clearCanvas() {
        guard !committedStrokes.isEmpty || activeStroke != nil else { return }
        HapticEngine.impactMedium()
        if !committedStrokes.isEmpty {
            pushUndoSnapshot()
        }
        activeStroke = nil
        committedStrokes.removeAll()
        committedRevision += 1
        stampCounter = 0
        clearRenderedOutput()
    }

    private func clearRenderedOutput() {
        renderTask?.cancel()
        renderTask = nil
        renderGeneration += 1
        isRendering = false
        model.renderedBitmap = nil
        model.previewImage = nil
    }

    private func insertStamp(_ stamp: PresetStamp) {
        HapticEngine.impactLight()
        isTitleFocused = false
        isEraser = false

        let width = canvasSize.width > 40 ? canvasSize.width : 320
        let height = canvasSize.height > 40 ? canvasSize.height : Self.canvasHeight
        let newStrokes = Self.makeStampStrokes(
            stamp,
            canvasSize: CGSize(width: width, height: height),
            stampIndex: stampCounter,
            baseLineWidth: max(selectedThickness.rawValue, 4.0)
        )
        stampCounter += 1

        pushUndoSnapshot()
        committedStrokes.append(contentsOf: newStrokes)
        committedRevision += 1
        scheduleRender(debounceMilliseconds: 40)
    }

    private static func makeStampStrokes(
        _ stamp: PresetStamp,
        canvasSize: CGSize,
        stampIndex: Int,
        baseLineWidth: CGFloat
    ) -> [Stroke] {
        let w = canvasSize.width
        let h = canvasSize.height
        let offsets: [CGPoint] = [
            CGPoint(x: 0, y: 0),
            CGPoint(x: 42, y: -24),
            CGPoint(x: -42, y: 24),
            CGPoint(x: -42, y: -24),
            CGPoint(x: 42, y: 24)
        ]
        let offset = offsets[stampIndex % offsets.count]
        let cx = min(max(w * 0.5 + offset.x, 48), max(48, w - 48))
        let cy = min(max(h * 0.45 + offset.y, 48), max(48, h - 48))

        switch stamp {
        case .star:
            let outerR = min(w, h) * 0.16
            let innerR = outerR * 0.42
            var pts: [CGPoint] = []
            pts.reserveCapacity(11)
            for i in 0...10 {
                let radius = i.isMultiple(of: 2) ? outerR : innerR
                let angle = (-CGFloat.pi / 2.0) + (CGFloat(i) * CGFloat.pi / 5.0)
                pts.append(CGPoint(x: cx + cos(angle) * radius, y: cy + sin(angle) * radius))
            }
            return [Stroke(points: pts, lineWidth: min(baseLineWidth, 8))]

        case .checkmark:
            let s = min(w, h) * 0.16
            let pts = [
                CGPoint(x: cx - s * 0.85, y: cy + s * 0.05),
                CGPoint(x: cx - s * 0.22, y: cy + s * 0.68),
                CGPoint(x: cx + s * 0.92, y: cy - s * 0.62)
            ]
            return [Stroke(points: pts, lineWidth: min(max(baseLineWidth, 6), 12))]

        case .signatureLine:
            let marginX = max(24, w * 0.10)
            let lineY = h * 0.76
            let lineStroke = Stroke(
                points: [CGPoint(x: marginX, y: lineY), CGPoint(x: w - marginX, y: lineY)],
                lineWidth: 3.0
            )
            let xSize: CGFloat = 14
            let xCenter = CGPoint(x: marginX + 10, y: lineY - 18)
            let xStrokeA = Stroke(
                points: [
                    CGPoint(x: xCenter.x - xSize * 0.5, y: xCenter.y - xSize * 0.5),
                    CGPoint(x: xCenter.x + xSize * 0.5, y: xCenter.y + xSize * 0.5)
                ],
                lineWidth: 3.5
            )
            let xStrokeB = Stroke(
                points: [
                    CGPoint(x: xCenter.x + xSize * 0.5, y: xCenter.y - xSize * 0.5),
                    CGPoint(x: xCenter.x - xSize * 0.5, y: xCenter.y + xSize * 0.5)
                ],
                lineWidth: 3.5
            )
            return [lineStroke, xStrokeA, xStrokeB]

        case .arrow:
            let halfLen = min(w * 0.24, 72)
            let head = min(22, halfLen * 0.42)
            let lineW = min(max(baseLineWidth, 5), 10)
            let shaft = Stroke(
                points: [CGPoint(x: cx - halfLen, y: cy), CGPoint(x: cx + halfLen, y: cy)],
                lineWidth: lineW
            )
            let arrowHead = Stroke(
                points: [
                    CGPoint(x: cx + halfLen - head, y: cy - head * 0.75),
                    CGPoint(x: cx + halfLen, y: cy),
                    CGPoint(x: cx + halfLen - head, y: cy + head * 0.75)
                ],
                lineWidth: lineW
            )
            return [shaft, arrowHead]
        }
    }

    // MARK: - Debounced Thermal Rendering

    private func scheduleRender(debounceMilliseconds: Int) {
        renderTask?.cancel()
        renderGeneration += 1

        let expectedGeneration = renderGeneration
        let strokesSnapshot = committedStrokes
        let sizeSnapshot = canvasSize.width > 1 && canvasSize.height > 1
            ? canvasSize
            : CGSize(width: 320, height: Self.canvasHeight)
        let targetPaperWidth = paperWidth

        guard !strokesSnapshot.isEmpty else {
            clearRenderedOutput()
            return
        }

        isRendering = true

        renderTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(debounceMilliseconds))
            } catch {
                return
            }
            guard !Task.isCancelled, expectedGeneration == renderGeneration else { return }

            let result: (MonochromeBitmap, UIImage?)? = await Task.detached(priority: .userInitiated) {
                guard !Task.isCancelled else { return nil }
                #if canImport(UIKit)
                return Self.renderThermalOutput(
                    strokes: strokesSnapshot,
                    canvasSize: sizeSnapshot,
                    paperWidth: targetPaperWidth
                )
                #else
                return nil
                #endif
            }.value

            guard !Task.isCancelled, expectedGeneration == renderGeneration else { return }
            if let (bitmap, preview) = result {
                model.renderedBitmap = bitmap
                model.previewImage = preview
            }
            isRendering = false
        }
    }

    #if canImport(UIKit)
    private nonisolated static func renderThermalOutput(
        strokes: [Stroke],
        canvasSize: CGSize,
        paperWidth: PaperWidth
    ) -> (MonochromeBitmap, UIImage?)? {
        guard !strokes.isEmpty, canvasSize.width > 0, canvasSize.height > 0 else {
            return nil
        }

        let dotWidth = paperWidth.dotWidth
        let scale = CGFloat(dotWidth) / canvasSize.width
        let targetHeight = max(1, Int((canvasSize.height * scale).rounded()))
        let targetSize = CGSize(width: dotWidth, height: targetHeight)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let rendered = renderer.image { rendererContext in
            let cg = rendererContext.cgContext

            // Crisp opaque white background matching thermal paper width
            UIColor.white.setFill()
            cg.fill(CGRect(origin: .zero, size: targetSize))

            cg.setLineCap(.round)
            cg.setLineJoin(.round)

            for stroke in strokes {
                guard !stroke.points.isEmpty else { continue }
                let scaledWidth = max(1.0, stroke.lineWidth * scale)
                let color = stroke.isEraser ? UIColor.white : UIColor.black

                if stroke.points.count == 1 {
                    let p = stroke.points[0]
                    let r = scaledWidth * 0.5
                    let dotRect = CGRect(
                        x: p.x * scale - r,
                        y: p.y * scale - r,
                        width: scaledWidth,
                        height: scaledWidth
                    )
                    color.setFill()
                    cg.fillEllipse(in: dotRect)
                } else {
                    cg.beginPath()
                    appendSmoothedCGPath(to: cg, points: stroke.points, scale: scale)
                    color.setStroke()
                    cg.setLineWidth(scaledWidth)
                    cg.strokePath()
                }
            }
        }

        guard let grayscale = UIImageRasterBridge.makeGrayscaleImage(from: rendered, targetWidth: dotWidth) else {
            return nil
        }
        let bitmap = DitheringEngine.dither(grayscale, algorithm: .threshold)
        let preview = UIImageRasterBridge.makePreviewImage(from: bitmap)
        return (bitmap, preview)
    }

    private nonisolated static func appendSmoothedCGPath(
        to context: CGContext,
        points: [CGPoint],
        scale: CGFloat
    ) {
        guard let first = points.first else { return }
        let start = CGPoint(x: first.x * scale, y: first.y * scale)
        context.move(to: start)

        if points.count == 2 {
            context.addLine(to: CGPoint(x: points[1].x * scale, y: points[1].y * scale))
            return
        }

        for index in 1..<points.count {
            let previous = CGPoint(x: points[index - 1].x * scale, y: points[index - 1].y * scale)
            let current = CGPoint(x: points[index].x * scale, y: points[index].y * scale)
            let midpoint = CGPoint(
                x: (previous.x + current.x) * 0.5,
                y: (previous.y + current.y) * 0.5
            )
            context.addQuadCurve(to: midpoint, control: previous)
        }

        if let last = points.last {
            context.addLine(to: CGPoint(x: last.x * scale, y: last.y * scale))
        }
    }
    #endif

    // MARK: - Isolated Canvas Layers

    private struct GuideOverlayCanvas: View {
        let guide: GuideOverlay

        var body: some View {
            Canvas { context, size in
                guard guide != .blank else { return }
                let lineColor = Color(red: 0.72, green: 0.80, blue: 0.90).opacity(0.65)
                var path = Path()

                switch guide {
                case .blank:
                    return
                case .grid:
                    let step: CGFloat = 24
                    var x: CGFloat = step
                    while x < size.width {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                        x += step
                    }
                    var y: CGFloat = step
                    while y < size.height {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                        y += step
                    }
                case .ruled:
                    let spacing: CGFloat = 32
                    var y: CGFloat = spacing
                    while y < size.height {
                        path.move(to: CGPoint(x: 14, y: y))
                        path.addLine(to: CGPoint(x: size.width - 14, y: y))
                        y += spacing
                    }
                }

                context.stroke(path, with: .color(lineColor), lineWidth: 0.75)
            }
        }
    }

    private struct CommittedStrokesLayer: View, Equatable {
        let strokes: [Stroke]
        let revision: Int

        nonisolated static func == (lhs: CommittedStrokesLayer, rhs: CommittedStrokesLayer) -> Bool {
            lhs.revision == rhs.revision
        }

        var body: some View {
            Canvas { context, _ in
                for stroke in strokes {
                    DrawingCanvasView.draw(stroke: stroke, in: &context, useDestinationOut: true)
                }
            }
        }
    }

    private struct LiveStrokeLayer: View {
        let stroke: Stroke?

        var body: some View {
            Canvas { context, _ in
                guard let stroke else { return }
                DrawingCanvasView.draw(stroke: stroke, in: &context, useDestinationOut: false)
            }
            .blendMode(stroke?.isEraser == true ? .destinationOut : .normal)
        }
    }

    private nonisolated static func draw(
        stroke: Stroke,
        in context: inout GraphicsContext,
        useDestinationOut: Bool
    ) {
        guard !stroke.points.isEmpty else { return }

        if useDestinationOut {
            context.blendMode = stroke.isEraser ? .destinationOut : .normal
        } else {
            context.blendMode = .normal
        }

        if stroke.points.count == 1 {
            let p = stroke.points[0]
            let r = stroke.lineWidth * 0.5
            let dot = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: stroke.lineWidth, height: stroke.lineWidth))
            context.fill(dot, with: .color(.black))
            return
        }

        let path = smoothedPath(for: stroke.points)
        context.stroke(
            path,
            with: .color(.black),
            style: StrokeStyle(lineWidth: stroke.lineWidth, lineCap: .round, lineJoin: .round)
        )
    }

    private nonisolated static func smoothedPath(for points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)

        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }

        for index in 1..<points.count {
            let previous = points[index - 1]
            let current = points[index]
            let midpoint = CGPoint(
                x: (previous.x + current.x) * 0.5,
                y: (previous.y + current.y) * 0.5
            )
            path.addQuadCurve(to: midpoint, control: previous)
        }

        if let last = points.last {
            path.addLine(to: last)
        }
        return path
    }
}
