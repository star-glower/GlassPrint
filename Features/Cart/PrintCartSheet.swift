import SwiftUI

/// Native batch print queue sheet presenting staged ESC/POS jobs with reordering,
/// copy counts, cut-mode selection, live progress, and pause-on-error recovery.
/// Follows Liquid Glass hierarchy rules: floating glass action in `safeAreaInset`,
/// no glass effects on scrolling `List` rows.
public struct PrintCartSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.appLanguage) private var lang
    @Environment(\.dismiss) private var dismiss

    @State private var showClearConfirmation: Bool = false
    @State private var editMode: EditMode = .inactive

    public init() {}

    public var body: some View {
        @Bindable var bindableState = appState

        NavigationStack {
            Group {
                if appState.cartItems.isEmpty {
                    emptyStateView
                } else {
                    cartList(bindableState: bindableState)
                }
            }
            .navigationTitle(L10n.t(.cart, lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t(.done, lang)) {
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if !appState.cartItems.isEmpty {
                        EditButton()
                            .disabled(isBatchActive)
                    }
                    Button(L10n.t(.clear, lang), role: .destructive) {
                        showClearConfirmation = true
                    }
                    .disabled(appState.cartItems.isEmpty || isBatchActive)
                }
            }
            .environment(\.editMode, $editMode)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomActionBar
            }
            .confirmationDialog(
                L10n.pick(
                    en: "Clear Print Cart?",
                    de: "Druckwarteschlange leeren?",
                    ru: "Очистить корзину печати?",
                    language: lang
                ),
                isPresented: $showClearConfirmation,
                titleVisibility: .visible
            ) {
                Button(clearConfirmButtonTitle, role: .destructive) {
                    HapticEngine.warning()
                    editMode = .inactive
                    appState.clearCart()
                }
                Button(L10n.t(.cancel, lang), role: .cancel) {}
            } message: {
                Text(
                    L10n.pick(
                        en: "This removes all queued print jobs and their staged ESC/POS payloads from the cart.",
                        de: "Dadurch werden alle eingereihten Druckaufträge und vorbereiteten ESC/POS-Daten aus der Warteschlange entfernt.",
                        ru: "Все задания в очереди и подготовленные данные ESC/POS будут удалены из корзины.",
                        language: lang
                    )
                )
            }
            .onChange(of: appState.cartItems.isEmpty) { _, isEmpty in
                if isEmpty {
                    editMode = .inactive
                }
            }
            .onChange(of: isBatchActive) { _, active in
                if active {
                    editMode = .inactive
                }
            }
        }
    }

    // MARK: - Derived Batch State

    private var isBatchActive: Bool {
        appState.isPrintingCart || appState.cartPausedItemID != nil
    }

    private var isPausedOnError: Bool {
        appState.cartPausedItemID != nil
    }

    private var completedCount: Int {
        appState.cartItems.filter { item in
            appState.cartItemStatuses[item.id] == .done
        }.count
    }

    private var currentStepNumber: Int {
        let total = appState.cartItems.count
        guard total > 0 else { return 0 }
        if let activeID = appState.cartCurrentItemID ?? appState.cartPausedItemID,
           let index = appState.cartItems.firstIndex(where: { $0.id == activeID }) {
            return index + 1
        }
        return min(total, completedCount)
    }

    private var totalCopies: Int {
        appState.cartItems.reduce(0) { $0 + max(1, $1.copies) }
    }

    private func resolvedStatus(for item: PrintCartItem) -> CartItemRunStatus {
        if let explicit = appState.cartItemStatuses[item.id] {
            return explicit
        }
        if appState.cartPausedItemID == item.id {
            return .failed
        }
        if appState.cartCurrentItemID == item.id && appState.isPrintingCart {
            return .printing
        }
        return .queued
    }

    // MARK: - Empty State

    private var emptyStateView: some View {
        ContentUnavailableView(
            L10n.pick(
                en: "Your Print Cart Is Empty",
                de: "Deine Druckwarteschlange ist leer",
                ru: "Корзина печати пуста",
                language: lang
            ),
            systemImage: "cart",
            description: Text(
                L10n.pick(
                    en: "Stage receipts, labels, photos, or notes by tapping \"\(L10n.t(.addToCart, lang))\" in Studio, then print everything together in one batch.",
                    de: "Sammle Belege, Etiketten, Fotos oder Notizen über „\(L10n.t(.addToCart, lang))“ im Studio und drucke alles gesammelt in einem Durchgang.",
                    ru: "Добавляйте чеки, этикетки, фото или заметки кнопкой «\(L10n.t(.addToCart, lang))» в Студии, чтобы распечатать всё одним пакетом.",
                    language: lang
                )
            )
        )
    }

    // MARK: - Cart List

    private func cartList(bindableState: Bindable<AppState>) -> some View {
        List {
            if isPausedOnError {
                pausedErrorSection
            } else if appState.isPrintingCart {
                batchProgressSection
            } else if let errorMessage = appState.lastErrorMessage, !errorMessage.isEmpty {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            cutModeSection(bindableState: bindableState)

            Section {
                ForEach(appState.cartItems) { item in
                    cartRow(item)
                        .swipeActions(edge: .trailing, allowsFullSwipe: !isBatchActive) {
                            if !isBatchActive {
                                Button(role: .destructive) {
                                    HapticEngine.warning()
                                    appState.removeCartItem(id: item.id)
                                } label: {
                                    Label(L10n.t(.delete, lang), systemImage: "trash")
                                }
                            }
                        }
                }
                .onMove { source, destination in
                    guard !isBatchActive else { return }
                    HapticEngine.impactLight()
                    appState.moveCartItems(fromOffsets: source, toOffset: destination)
                }
                .onDelete { offsets in
                    guard !isBatchActive else { return }
                    deleteItems(at: offsets)
                }
                .moveDisabled(isBatchActive)
                .deleteDisabled(isBatchActive)
            } header: {
                HStack {
                    Text(
                        L10n.pick(
                            en: "Queued Jobs",
                            de: "Eingereihte Aufträge",
                            ru: "Задания в очереди",
                            language: lang
                        )
                    )
                    Spacer()
                    Text(queueHeaderCountText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                        .monospacedDigit()
                }
            } footer: {
                if editMode.isEditing {
                    Text(
                        L10n.pick(
                            en: "Drag handles to change print order, or tap delete to remove a job.",
                            de: "Ziehe die Griffe, um die Druckreihenfolge zu ändern, oder lösche einen Auftrag.",
                            ru: "Перетаскивайте элементы для изменения порядка печати или удалите задание.",
                            language: lang
                        )
                    )
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: - Cut Mode Section

    private func cutModeSection(bindableState: Bindable<AppState>) -> some View {
        Section {
            Picker(
                L10n.pick(
                    en: "Cut Mode",
                    de: "Schnittmodus",
                    ru: "Режим отреза",
                    language: lang
                ),
                selection: bindableState.cartCutMode
            ) {
                ForEach(PrintCartCutMode.allCases) { mode in
                    Text(mode.displayName(for: lang))
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .disabled(isBatchActive)
        } header: {
            Text(
                L10n.pick(
                    en: "Paper Cutting",
                    de: "Papierschnitt",
                    ru: "Отрез бумаги",
                    language: lang
                )
            )
        } footer: {
            Text(cutModeFooterText)
        }
    }

    // MARK: - Live Progress Section

    private var batchProgressSection: some View {
        let total = max(1, appState.cartItems.count)
        let done = min(completedCount, total)
        let activeTitle = appState.cartCurrentItemID
            .flatMap { id in appState.cartItems.first(where: { $0.id == id })?.title }

        return Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            L10n.pick(
                                en: "Printing Batch",
                                de: "Stapeldruck läuft",
                                ru: "Пакетная печать",
                                language: lang
                            )
                        )
                        .font(.subheadline.weight(.semibold))

                        if let activeTitle, !activeTitle.isEmpty {
                            Text(activeTitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    Text("\(currentStepNumber) / \(appState.cartItems.count)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.blue)
                        .monospacedDigit()
                }

                ProgressView(value: Double(done), total: Double(total))
                    .tint(.blue)

                HStack {
                    Spacer()
                    Button(role: .destructive) {
                        HapticEngine.warning()
                        appState.cancelBatchCartPrint()
                    } label: {
                        Label(L10n.t(.cancel, lang), systemImage: "xmark.circle")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Paused Error Banner

    private var pausedErrorSection: some View {
        let pausedTitle = appState.cartPausedItemID
            .flatMap { id in appState.cartItems.first(where: { $0.id == id })?.title }
        let message = (appState.cartPausedErrorMessage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let displayError = message.isEmpty
            ? L10n.pick(
                en: "The printer interrupted this job. Check paper, cover, and connection before retrying.",
                de: "Der Drucker hat diesen Auftrag unterbrochen. Prüfe Papier, Abdeckung und Verbindung vor dem erneuten Versuch.",
                ru: "Принтер прервал выполнение задания. Проверьте бумагу, крышку и подключение перед повтором.",
                language: lang
            )
            : message

        return Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.title3)
                        .foregroundStyle(.orange)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(
                                L10n.pick(
                                    en: "Batch Paused on Error",
                                    de: "Stapeldruck wegen Fehler pausiert",
                                    ru: "Печать приостановлена из-за ошибки",
                                    language: lang
                                )
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                            Spacer()

                            if !appState.cartItems.isEmpty {
                                Text("\(currentStepNumber) / \(appState.cartItems.count)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.orange)
                                    .monospacedDigit()
                            }
                        }

                        if let pausedTitle, !pausedTitle.isEmpty {
                            Text(pausedTitle)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Text(displayError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        HapticEngine.impactMedium()
                        Task { @MainActor in
                            await appState.retryPausedCartItem()
                        }
                    } label: {
                        Label(
                            L10n.pick(
                                en: "Retry",
                                de: "Wiederholen",
                                ru: "Повторить",
                                language: lang
                            ),
                            systemImage: "arrow.clockwise"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .controlSize(.small)

                    Button {
                        HapticEngine.impactLight()
                        Task { @MainActor in
                            await appState.skipPausedCartItem()
                        }
                    } label: {
                        Label(L10n.t(.skip, lang), systemImage: "forward.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(role: .destructive) {
                        HapticEngine.warning()
                        appState.cancelBatchCartPrint()
                    } label: {
                        Text(L10n.t(.cancel, lang))
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(.vertical, 6)
        }
        .listRowBackground(Color.orange.opacity(0.10))
    }

    // MARK: - Cart Item Row

    private func cartRow(_ item: PrintCartItem) -> some View {
        let status = resolvedStatus(for: item)
        let displayTitle = item.title.isEmpty
            ? L10n.pick(
                en: "Untitled Job",
                de: "Unbenannter Auftrag",
                ru: "Без названия",
                language: lang
            )
            : item.title
        let iconTint = statusTint(for: status)

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.iconName.isEmpty ? "doc.text" : item.iconName)
                .font(.body.weight(.medium))
                .foregroundStyle(iconTint)
                .frame(width: 32, height: 32)
                .background(
                    iconTint.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    statusBadge(status)
                }

                HStack(spacing: 6) {
                    if !item.modeLabel.isEmpty {
                        Text(item.modeLabel)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.14), in: Capsule())
                            .lineLimit(1)
                    }

                    Text(
                        L10n.pick(
                            en: "\(item.paperWidth.millimeterWidth)mm",
                            de: "\(item.paperWidth.millimeterWidth) mm",
                            ru: "\(item.paperWidth.millimeterWidth) мм",
                            language: lang
                        )
                    )
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.blue.opacity(0.10), in: Capsule())
                    .monospacedDigit()
                }

                if !item.previewSnippet.isEmpty {
                    Text(item.previewSnippet)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                HStack {
                    Spacer()
                    compactCopiesStepper(for: item, title: displayTitle)
                }
                .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
    }

    private func statusBadge(_ status: CartItemRunStatus) -> some View {
        let tint = statusTint(for: status)
        return HStack(spacing: 4) {
            if status == .printing {
                ProgressView()
                    .controlSize(.mini)
            } else {
                Image(systemName: statusIcon(for: status))
                    .font(.caption2.weight(.semibold))
            }
            Text(statusTitle(for: status))
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(tint.opacity(0.13), in: Capsule())
        .lineLimit(1)
    }

    private func compactCopiesStepper(for item: PrintCartItem, title: String) -> some View {
        let canDecrease = item.copies > PrintCartStore.minCopies && !isBatchActive
        let canIncrease = item.copies < PrintCartStore.maxCopies && !isBatchActive

        return HStack(spacing: 0) {
            Button {
                HapticEngine.impactLight()
                appState.updateCartCopies(
                    id: item.id,
                    copies: max(PrintCartStore.minCopies, item.copies - 1)
                )
            } label: {
                Image(systemName: "minus")
                    .font(.caption2.weight(.bold))
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(!canDecrease)
            .accessibilityLabel(
                L10n.pick(
                    en: "Decrease copies for \(title)",
                    de: "Kopien für \(title) verringern",
                    ru: "Уменьшить количество копий для «\(title)»",
                    language: lang
                )
            )

            Text("\(item.copies)×")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .frame(minWidth: 28)
                .accessibilityLabel(
                    L10n.pick(
                        en: "\(item.copies) copies",
                        de: "\(item.copies) Kopien",
                        ru: "\(item.copies) \(russianCopyWord(item.copies))",
                        language: lang
                    )
                )

            Button {
                HapticEngine.impactLight()
                appState.updateCartCopies(
                    id: item.id,
                    copies: min(PrintCartStore.maxCopies, item.copies + 1)
                )
            } label: {
                Image(systemName: "plus")
                    .font(.caption2.weight(.bold))
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(!canIncrease)
            .accessibilityLabel(
                L10n.pick(
                    en: "Increase copies for \(title)",
                    de: "Kopien für \(title) erhöhen",
                    ru: "Увеличить количество копий для «\(title)»",
                    language: lang
                )
            )
        }
        .background(Color.secondary.opacity(0.12), in: Capsule())
    }

    // MARK: - Bottom Floating Liquid Glass Action Bar

    private var bottomActionBar: some View {
        AdaptiveGlassContainer(spacing: 8) {
            Button {
                HapticEngine.impactMedium()
                Task { @MainActor in
                    await appState.startBatchCartPrint()
                }
            } label: {
                HStack(spacing: 8) {
                    if appState.isPrintingCart {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                        Text(L10n.t(.printing, lang))
                            .font(.body.weight(.semibold))
                    } else {
                        Image(systemName: "printer.fill")
                            .font(.body.weight(.semibold))
                        Text(printAllButtonTitle)
                            .font(.body.weight(.semibold))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .adaptiveGlassButton(prominent: true, tint: .blue)
            .disabled(appState.cartItems.isEmpty || isBatchActive || appState.isPrinting)
            .frame(maxWidth: 560)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Actions

    private func deleteItems(at offsets: IndexSet) {
        let idsToRemove = offsets.compactMap { index in
            appState.cartItems.indices.contains(index) ? appState.cartItems[index].id : nil
        }
        guard !idsToRemove.isEmpty else { return }
        HapticEngine.warning()
        for id in idsToRemove {
            appState.removeCartItem(id: id)
        }
    }

    // MARK: - Status & Localized Copy Helpers

    private func statusTint(for status: CartItemRunStatus) -> Color {
        switch status {
        case .queued:
            .secondary
        case .printing:
            .blue
        case .done:
            .green
        case .failed:
            .red
        }
    }

    private func statusIcon(for status: CartItemRunStatus) -> String {
        switch status {
        case .queued:
            "clock"
        case .printing:
            "printer"
        case .done:
            "checkmark.circle.fill"
        case .failed:
            "exclamationmark.circle.fill"
        }
    }

    private func statusTitle(for status: CartItemRunStatus) -> String {
        switch status {
        case .queued:
            L10n.pick(en: "Queued", de: "Wartend", ru: "В очереди", language: lang)
        case .printing:
            L10n.pick(en: "Printing", de: "Druckt", ru: "Печать", language: lang)
        case .done:
            L10n.pick(en: "Done", de: "Fertig", ru: "Готово", language: lang)
        case .failed:
            L10n.pick(en: "Failed", de: "Fehler", ru: "Ошибка", language: lang)
        }
    }

    private var cutModeFooterText: String {
        switch appState.cartCutMode {
        case .cutAfterEach:
            L10n.pick(
                en: "Each queued job is fed and cut separately so receipts, notes, and labels stay easy to hand out.",
                de: "Jeder Auftrag wird einzeln vorgeschoben und abgeschnitten, damit Belege, Notizen und Etiketten getrennt bleiben.",
                ru: "Каждое задание подаётся и отрезается отдельно, чтобы чеки, заметки и этикетки оставались раздельными.",
                language: lang
            )
        case .continuousRoll:
            L10n.pick(
                en: "Jobs print back-to-back with dotted roll separators and a single final cut at the end.",
                de: "Aufträge werden fortlaufend mit gepunkteten Trennlinien und nur einem Schnitt am Ende gedruckt.",
                ru: "Задания печатаются подряд с пунктирными разделителями и одним общим отрезом в конце.",
                language: lang
            )
        }
    }

    private var queueHeaderCountText: String {
        let jobs = appState.cartItems.count
        let copies = totalCopies
        if copies > jobs {
            return L10n.pick(
                en: "\(jobs) \(jobs == 1 ? "job" : "jobs") • \(copies) copies",
                de: "\(jobs) \(jobs == 1 ? "Auftrag" : "Aufträge") • \(copies) Kopien",
                ru: "\(jobs) \(russianJobWord(jobs)) • \(copies) \(russianCopyWord(copies))",
                language: lang
            )
        }
        return L10n.pick(
            en: "\(jobs) \(jobs == 1 ? "job" : "jobs")",
            de: "\(jobs) \(jobs == 1 ? "Auftrag" : "Aufträge")",
            ru: "\(jobs) \(russianJobWord(jobs))",
            language: lang
        )
    }

    private var printAllButtonTitle: String {
        let count = appState.cartItems.count
        if count == 0 {
            return L10n.pick(
                en: "Print All",
                de: "Alle drucken",
                ru: "Печатать всё",
                language: lang
            )
        }
        return L10n.pick(
            en: "Print All (\(count) \(count == 1 ? "job" : "jobs"))",
            de: "Alle drucken (\(count) \(count == 1 ? "Auftrag" : "Aufträge"))",
            ru: "Печатать всё (\(count) \(russianJobWord(count)))",
            language: lang
        )
    }

    private var clearConfirmButtonTitle: String {
        let count = appState.cartItems.count
        return L10n.pick(
            en: count == 1 ? "Clear 1 Queued Job" : "Clear \(count) Queued Jobs",
            de: count == 1 ? "1 Auftrag entfernen" : "\(count) Aufträge entfernen",
            ru: "Удалить \(count) \(russianJobWord(count))",
            language: lang
        )
    }

    private func russianJobWord(_ count: Int) -> String {
        let mod100 = count % 100
        if (11...14).contains(mod100) {
            return "заданий"
        }
        switch count % 10 {
        case 1:
            return "задание"
        case 2...4:
            return "задания"
        default:
            return "заданий"
        }
    }

    private func russianCopyWord(_ count: Int) -> String {
        let mod100 = count % 100
        if (11...14).contains(mod100) {
            return "копий"
        }
        switch count % 10 {
        case 1:
            return "копия"
        case 2...4:
            return "копии"
        default:
            return "копий"
        }
    }
}
