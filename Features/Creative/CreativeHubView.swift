import SwiftUI
import UIKit

public struct CreativeHubView: View {
    @Binding private var selectedTool: CreativeTool
    @Binding private var drawingModel: DrawingPrintModel
    @Binding private var bannerDocument: BannerDocument
    @Binding private var bannerBitmapPreview: UIImage?
    @Binding private var puzzleModel: PuzzleEditorModel
    @Binding private var calendarFunModel: CalendarFunEditorModel
    @Binding private var importedFileModel: ImportedFileModel
    @Binding private var labelDocument: ThermalLabelDocument
    private let paperWidth: PaperWidth
    private let onSaveBannerPreset: (() -> Void)?
    private let onSaveLabelPreset: (() -> Void)?

    @Environment(\.appLanguage) private var lang
    @Namespace private var toolNamespace

    public init(
        selectedTool: Binding<CreativeTool>,
        drawingModel: Binding<DrawingPrintModel>,
        bannerDocument: Binding<BannerDocument>,
        bannerBitmapPreview: Binding<UIImage?>,
        puzzleModel: Binding<PuzzleEditorModel>,
        calendarFunModel: Binding<CalendarFunEditorModel>,
        importedFileModel: Binding<ImportedFileModel>,
        labelDocument: Binding<ThermalLabelDocument>,
        paperWidth: PaperWidth,
        onSaveBannerPreset: (() -> Void)? = nil,
        onSaveLabelPreset: (() -> Void)? = nil
    ) {
        self._selectedTool = selectedTool
        self._drawingModel = drawingModel
        self._bannerDocument = bannerDocument
        self._bannerBitmapPreview = bannerBitmapPreview
        self._puzzleModel = puzzleModel
        self._calendarFunModel = calendarFunModel
        self._importedFileModel = importedFileModel
        self._labelDocument = labelDocument
        self.paperWidth = paperWidth
        self.onSaveBannerPreset = onSaveBannerPreset
        self.onSaveLabelPreset = onSaveLabelPreset
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            toolChipStrip

            Group {
                switch selectedTool {
                case .draw:
                    DrawingCanvasView(
                        model: $drawingModel,
                        paperWidth: paperWidth
                    )
                case .banner:
                    BannerEditorView(
                        document: $bannerDocument,
                        paperWidth: paperWidth,
                        bitmapPreview: $bannerBitmapPreview,
                        onSavePreset: onSaveBannerPreset
                    )
                case .puzzle:
                    PuzzleEditorView(
                        model: $puzzleModel,
                        paperWidth: paperWidth
                    )
                case .calendarFun:
                    CalendarAndFunEditorView(
                        model: $calendarFunModel
                    )
                case .labels:
                    LabelMakerEditorView(
                        document: $labelDocument,
                        paperWidth: paperWidth,
                        onSavePreset: onSaveLabelPreset
                    )
                case .fileImport:
                    FileImportEditorView(
                        model: $importedFileModel,
                        paperWidth: paperWidth
                    )
                }
            }
            .id(selectedTool)
            .transition(.opacity)
        }
    }

    // MARK: - Responsive Tool Strip (Non-Glass, Single-Tap)

    private var toolChipStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CreativeTool.allCases) { tool in
                        toolChip(for: tool)
                            .id(tool)
                    }
                }
                .padding(.vertical, 2)
                .padding(.horizontal, 1)
            }
            .onChange(of: selectedTool) { _, newTool in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo(newTool, anchor: .center)
                }
            }
        }
    }

    private func toolChip(for tool: CreativeTool) -> some View {
        let isSelected = selectedTool == tool
        let title = tool.title(for: lang)

        return Button {
            guard selectedTool != tool else { return }
            HapticEngine.impactLight()
            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                selectedTool = tool
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: tool.systemImage)
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                Text(title)
                    .font(.subheadline.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(minHeight: 38)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color.accentColor.opacity(0.16))
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1)
                        )
                        .matchedGeometryEffect(id: "activeCreativeTool", in: toolNamespace)
                } else {
                    Capsule()
                        .fill(Color(.tertiarySystemGroupedBackground))
                        .overlay(
                            Capsule()
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(
            L10n.pick(
                en: "Opens the \(title) tool",
                de: "Öffnet \(title)",
                ru: "Открывает инструмент «\(title)»",
                language: lang
            )
        )
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
