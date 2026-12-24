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
    private let paperWidth: PaperWidth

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
        paperWidth: PaperWidth
    ) {
        self._selectedTool = selectedTool
        self._drawingModel = drawingModel
        self._bannerDocument = bannerDocument
        self._bannerBitmapPreview = bannerBitmapPreview
        self._puzzleModel = puzzleModel
        self._calendarFunModel = calendarFunModel
        self._importedFileModel = importedFileModel
        self.paperWidth = paperWidth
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
                        bitmapPreview: $bannerBitmapPreview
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
        let title = localizedTitle(for: tool)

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

    private func localizedTitle(for tool: CreativeTool) -> String {
        switch tool {
        case .draw:
            L10n.t(.toolDraw, lang)
        case .banner:
            L10n.t(.toolBanner, lang)
        case .puzzle:
            L10n.t(.toolPuzzles, lang)
        case .calendarFun:
            L10n.t(.toolCalendar, lang)
        case .fileImport:
            L10n.t(.toolFiles, lang)
        }
    }
}
