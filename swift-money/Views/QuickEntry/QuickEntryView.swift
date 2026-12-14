import Foundation
import SwiftData
import SwiftUI

struct QuickEntryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    let trip: Trip
    let onOpenTrips: () -> Void
    let onOpenTripSettings: () -> Void
    let onCreateNewTrip: () -> Void
    let onSwitchToSummary: () -> Void

    @State private var engine = KeypadExpressionEngine()
    @State private var selectedCategory: ExpenseCategory = .food
    @State private var note: String = ""
    @State private var selectedDate: Date = Date()
    @State private var referenceDate: Date = Date()
    @State private var selectedPayer: String = ""
    @State private var splitMode: SplitMode = .equal
    @State private var selectedSplitMembers: Set<String> = []
    @State private var customSplitAmounts: [String: Double] = [:]
    @State private var showSplitSheet = false

    @State private var showSmartInput = false
    @State private var smartInputText = ""
    @FocusState private var smartInputFocused: Bool
    @FocusState private var noteFocused: Bool

    @State private var showDateSheet = false
    @State private var editingRecentExpense: Expense?

    @State private var toast: ToastMessage?
    @State private var undoSnapshot: UndoSnapshot?
    @State private var toastDismissTask: Task<Void, Never>?

    @State private var saveFeedbackCount = 0
    @State private var categoryFeedbackCount = 0

    private struct QuickPreset: Identifiable {
        let id: String
        let category: ExpenseCategory
        let note: String
        let amount: Double
    }

    private struct UndoSnapshot {
        let expenseID: UUID
        let amount: Double
        let category: ExpenseCategory
        let note: String
        let date: Date
        let paidBy: String
        let splitAmong: [String]
        let customSplits: [String: Double]
    }

    private var isUpcomingTrip: Bool {
        trip.hasNotStarted(asOf: referenceDate)
    }

    private var canAddExpenses: Bool {
        trip.canAddExpenses(asOf: referenceDate)
    }

    private var currentAmount: Double {
        engine.evaluate()
    }

    private var effectivePayer: String {
        if trip.participants.contains(selectedPayer) {
            return selectedPayer
        }
        return trip.participants.first ?? ""
    }

    private var validSelectedSplitMembers: [String] {
        let valid = trip.participants.filter { selectedSplitMembers.contains($0) }
        return valid.isEmpty ? trip.participants : valid
    }

    private var validCustomSplitAmounts: [String: Double] {
        let memberSet = Set(trip.participants)
        var result: [String: Double] = [:]
        for (person, amount) in customSplitAmounts where memberSet.contains(person) && amount > 0 {
            result[person] = amount
        }
        return result
    }

    private var isCustomSplitActive: Bool {
        splitMode == .custom && !validCustomSplitAmounts.isEmpty
    }

    private var isSubsetEqualSplitActive: Bool {
        splitMode == .equal && validSelectedSplitMembers.count < trip.participants.count
    }

    private var splitButtonLabel: String {
        if isCustomSplitActive {
            return "Chia riêng (\(validCustomSplitAmounts.count))"
        }
        let selected = validSelectedSplitMembers
        if selected.count < trip.participants.count {
            if selected.count == 1 {
                return "Riêng \(selected[0])"
            }
            return "Chia \(selected.count)/\(trip.participants.count)"
        }
        return "Chia đều (\(trip.participants.count))"
    }

    private var parsedSmartExpense: ParsedQuickExpense? {
        QuickExpenseParser.parse(
            smartInputText,
            currency: trip.currency,
            fallbackCategory: selectedCategory
        )
    }

    private var quickPresets: [QuickPreset] {
        var presets: [QuickPreset] = []
        var seenKeys = Set<String>()

        // Learn up to 3 frequent/recent templates from the current trip
        var counts: [String: (count: Int, latest: Date, category: ExpenseCategory, note: String, amount: Double)] = [:]
        for expense in trip.expenses {
            let trimmedNote = expense.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let label = trimmedNote.isEmpty ? expense.category.shortTitle : trimmedNote
            let roundedAmt = expense.amount
            let key = "\(expense.category.rawValue)|\(label.lowercased())|\(Int(roundedAmt))"
            if var existing = counts[key] {
                existing.count += 1
                if expense.date > existing.latest { existing.latest = expense.date }
                counts[key] = existing
            } else {
                counts[key] = (1, expense.date, expense.category, label, roundedAmt)
            }
        }

        let learned = counts.values
            .sorted {
                if $0.count != $1.count { return $0.count > $1.count }
                return $0.latest > $1.latest
            }
            .prefix(3)

        for item in learned {
            let key = "\(item.category.rawValue)|\(item.note.lowercased())|\(Int(item.amount))"
            seenKeys.insert(key)
            presets.append(QuickPreset(id: key, category: item.category, note: item.note, amount: item.amount))
        }

        for item in trip.currency.defaultPresets {
            let key = "\(item.category.rawValue)|\(item.note.lowercased())|\(Int(item.amount))"
            if !seenKeys.contains(key) {
                seenKeys.insert(key)
                presets.append(QuickPreset(id: key, category: item.category, note: item.note, amount: item.amount))
            }
        }

        return Array(presets.prefix(5))
    }

    var body: some View {
        ZStack(alignment: .top) {
            AppTheme.groupedBackground.ignoresSafeArea()

            VStack(spacing: 8) {
                headerSection
                if trip.isArchived {
                    endedTripStateView
                } else if isUpcomingTrip {
                    upcomingTripStateView
                } else {
                    if showSmartInput {
                        smartInputCard
                    } else {
                        smartInputHintBar
                    }

                    Spacer(minLength: 2)

                    amountHeroSection

                    Spacer(minLength: 2)

                    quickActionStrip
                    metadataRow
                    if trip.isGroupTrip {
                        groupSplitRow
                    }
                    categoryGrid

                    CustomKeypadView(
                        currency: trip.currency,
                        accentColor: trip.accentColor,
                        canSave: currentAmount > 0,
                        onDigit: { digit in
                            dismissKeyboardIfNeeded()
                            engine.appendDigit(digit)
                        },
                        onQuickKey: {
                            dismissKeyboardIfNeeded()
                            switch trip.currency {
                            case .vnd, .krw:
                                engine.appendTripleZero()
                            case .jpy:
                                engine.appendDoubleZero()
                            case .usd, .thb, .sgd, .eur, .twd:
                                engine.appendDecimal()
                            }
                        },
                        onBackspace: {
                            dismissKeyboardIfNeeded()
                            engine.backspace()
                        },
                        onClear: {
                            dismissKeyboardIfNeeded()
                            engine.clear()
                        },
                        onSave: {
                            dismissKeyboardIfNeeded()
                            saveExpense(
                                amount: currentAmount,
                                category: selectedCategory,
                                note: note,
                                date: selectedDate,
                                resetPad: true
                            )
                        }
                    )
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 8)

            if let toast {
                UndoToastView(
                    message: toast,
                    onEdit: toast.canEdit ? { openEditForLastExpense() } : nil,
                    onUndo: toast.canUndo ? { undoLastExpense() } : nil,
                    onDismiss: { dismissToast() }
                )
                .padding(.top, 52)
                .padding(.horizontal, 16)
                .zIndex(10)
            }
        }
        .dismissKeyboardOnTapOutside()
        .keyboardDoneToolbar()
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: showSmartInput)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: toast)
        .sensoryFeedback(.success, trigger: saveFeedbackCount)
        .sensoryFeedback(.selection, trigger: categoryFeedbackCount)
        .onChange(of: trip.id) { _, _ in
            refreshStartDateState()
            resetGroupSplitState()
        }
        .onChange(of: trip.startDate) { _, _ in
            refreshStartDateState()
        }
        .onChange(of: trip.participants) { _, _ in
            syncGroupSplitState()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                refreshStartDateState()
            }
        }
        .onAppear {
            refreshStartDateState()
            syncGroupSplitState()
        }
        .sheet(isPresented: $showDateSheet) {
            datePickerSheet
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showSplitSheet) {
            SplitConfigSheet(
                trip: trip,
                totalAmount: currentAmount,
                splitMode: $splitMode,
                selectedSplitMembers: $selectedSplitMembers,
                customSplitAmounts: $customSplitAmounts,
                onCustomTotalComputed: { total in
                    engine.setValue(total)
                }
            )
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $editingRecentExpense) { expense in
            ExpenseEditSheet(expense: expense, trip: trip)
        }
    }

    // MARK: - Subviews

    private var headerSection: some View {
        VStack(spacing: 6) {
            TripPillHeader(trip: trip, onTapTrip: onOpenTrips) {
                if canAddExpenses {
                    Button {
                        withAnimation {
                            showSmartInput.toggle()
                            if showSmartInput {
                                smartInputFocused = true
                            } else {
                                smartInputFocused = false
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: showSmartInput ? "keyboard.chevron.compact.down" : "bolt.fill")
                                .font(.caption.weight(.bold))
                            Text(showSmartInput ? "Đóng" : "Gõ nhanh")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(showSmartInput ? Color.secondary : trip.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            showSmartInput ? AppTheme.cardBackground : trip.accentColor.opacity(0.14),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if let progress = trip.budgetProgress {
                Button(action: onOpenTripSettings) {
                    VStack(spacing: 3) {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(AppTheme.tertiaryBackground)
                                Capsule()
                                    .fill(progressColor(progress))
                                    .frame(width: min(geo.size.width, max(0, geo.size.width * progress)))
                            }
                        }
                        .frame(height: 4)

                        HStack {
                            Text("Ngân sách \(Int((progress * 100).rounded()))%")
                            Spacer()
                            if let remaining = trip.remainingBudget {
                                Text(remaining >= 0
                                     ? "Còn \(trip.currency.formatCompact(remaining))"
                                     : "Vượt \(trip.currency.formatCompact(abs(remaining)))")
                                    .foregroundStyle(remaining >= 0 ? Color.secondary : Color.red)
                            }
                        }
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 4)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var endedTripStateView: some View {
        VStack {
            Spacer()

            VStack(spacing: 16) {
                Image(systemName: "flag.checkered.circle.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(trip.accentColor)

                VStack(spacing: 6) {
                    Text("Chuyến đi đã kết thúc")
                        .font(.title3.weight(.bold))

                    Text("\(trip.emoji) \(trip.name) · \(trip.expenses.count) khoản · \(trip.currency.format(trip.totalSpent))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 10) {
                    Button {
                        onCreateNewTrip()
                    } label: {
                        Label("Tạo chuyến đi mới", systemImage: "plus.circle.fill")
                            .font(.headline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(trip.accentColor)

                    HStack(spacing: 10) {
                        Button {
                            onSwitchToSummary()
                        } label: {
                            Label("Xem tổng kết", systemImage: "chart.pie.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                        }
                        .buttonStyle(.bordered)
                        .tint(trip.accentColor)

                        Button {
                            trip.isArchived = false
                            try? modelContext.save()
                        } label: {
                            Label("Mở lại", systemImage: "arrow.uturn.backward")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)
                    }
                }
                .padding(.top, 4)
            }
            .padding(22)
            .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

            Spacer()
        }
    }

    private var upcomingTripStateView: some View {
        let days = trip.daysUntilStart(asOf: referenceDate)
        let countdownText = days <= 1
            ? "Còn 1 ngày nữa · Bạn có thể nhập chi tiêu từ ngày mai."
            : "Còn \(days) ngày nữa · Chỉ có thể nhập chi tiêu từ ngày bắt đầu trở đi."

        return VStack {
            Spacer()

            VStack(spacing: 16) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 52))
                    .foregroundStyle(trip.accentColor)

                VStack(spacing: 6) {
                    Text("Chuyến đi chưa bắt đầu")
                        .font(.title3.weight(.bold))

                    Text("\(trip.emoji) \(trip.name) · Bắt đầu \(trip.startDate.formatted(.dateTime.day().month().year()))")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    Text(countdownText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 10) {
                    Button {
                        onOpenTripSettings()
                    } label: {
                        Label("Đổi ngày bắt đầu", systemImage: "calendar")
                            .font(.headline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(trip.accentColor)

                    HStack(spacing: 10) {
                        Button {
                            onOpenTrips()
                        } label: {
                            Label("Chuyến khác", systemImage: "list.bullet")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                        }
                        .buttonStyle(.bordered)
                        .tint(trip.accentColor)

                        Button {
                            onCreateNewTrip()
                        } label: {
                            Label("Tạo mới", systemImage: "plus.circle")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)
                    }
                }
                .padding(.top, 4)
            }
            .padding(22)
            .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

            Spacer()
        }
    }

    private var smartInputHintBar: some View {
        Button {
            withAnimation {
                showSmartInput = true
                smartInputFocused = true
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundStyle(trip.accentColor)
                Text("Nhập 1 dòng: vd \"cf 45k\", \"grab 120k\", \"1tr2 ks\"")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(AppTheme.cardBackground.opacity(0.8), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var smartInputCard: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "bolt.circle.fill")
                    .foregroundStyle(trip.accentColor)
                    .font(.title3)

                TextField("vd: cf 45k, grab 120k, 1tr2 phòng...", text: $smartInputText)
                    .font(.subheadline)
                    .focused($smartInputFocused)
                    .submitLabel(.done)
                    .onSubmit {
                        submitSmartInput()
                    }

                if !smartInputText.isEmpty {
                    Button {
                        smartInputText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if let parsed = parsedSmartExpense {
                HStack(spacing: 8) {
                    CategoryBadge(category: parsed.category, size: 28)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(trip.currency.format(parsed.amount))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                        Text(parsed.note.isEmpty ? parsed.category.title : "\(parsed.category.shortTitle) · \(parsed.note)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer()

                    Button {
                        submitSmartInput()
                    } label: {
                        Text("Lưu nhanh")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(trip.accentColor, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(trip.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    private var amountHeroSection: some View {
        VStack(spacing: 2) {
            HStack(spacing: 8) {
                Text(engine.formattedDisplay(currency: trip.currency))
                    .font(.system(size: 42, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(currentAmount > 0 ? .primary : .tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .contentTransition(.numericText())

                if currentAmount > 0 {
                    Button {
                        dismissKeyboardIfNeeded()
                        categoryFeedbackCount += 1
                        engine.clear()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if trip.currency != .vnd && currentAmount > 0 {
                let vndAmount = currentAmount * trip.exchangeRateToVND
                Text("≈ \(CurrencyCode.vnd.format(vndAmount))")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 2)
    }

    private var quickActionStrip: some View {
        let dynamicSuggestions = engine.suggestedAmounts(for: trip.currency)

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if !dynamicSuggestions.isEmpty {
                    ForEach(dynamicSuggestions, id: \.self) { suggested in
                        Button {
                            dismissKeyboardIfNeeded()
                            saveExpense(
                                amount: suggested,
                                category: selectedCategory,
                                note: note,
                                date: selectedDate,
                                resetPad: true
                            )
                        } label: {
                            Text(trip.currency.format(suggested))
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(trip.accentColor, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                } else if currentAmount == 0 {
                    ForEach(quickPresets) { preset in
                        Button {
                            dismissKeyboardIfNeeded()
                            saveExpense(
                                amount: preset.amount,
                                category: preset.category,
                                note: preset.note,
                                date: selectedDate,
                                resetPad: false
                            )
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: preset.category.icon)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(preset.category.color)
                                Text(preset.note)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(trip.currency.formatCompact(preset.amount))
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(trip.accentColor)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(AppTheme.cardBackground, in: Capsule())
                            .overlay(
                                Capsule().strokeBorder(preset.category.color.opacity(0.22), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                ForEach(trip.currency.quickAddAmounts, id: \.self) { quickAmt in
                    Button {
                        dismissKeyboardIfNeeded()
                        categoryFeedbackCount += 1
                        engine.addQuickAmount(quickAmt)
                    } label: {
                        Text("+\(trip.currency.formatCompact(quickAmt))")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(trip.accentColor)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(trip.accentColor.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
        .animation(.easeOut(duration: 0.15), value: dynamicSuggestions)
    }

    private var metadataRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "pencil")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                TextField("Ghi chú nhanh...", text: $note)
                    .font(.subheadline)
                    .focused($noteFocused)
                    .submitLabel(.done)
                    .onChange(of: note) { _, newValue in
                        if let detected = ExpenseCategory.detect(from: newValue) {
                            selectedCategory = detected
                        }
                    }

                if !note.isEmpty {
                    Button {
                        note = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            Button {
                dismissKeyboardIfNeeded()
                showDateSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "calendar")
                        .font(.caption2)
                    Text(shortDateLabel(selectedDate))
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private var groupSplitRow: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(trip.participants, id: \.self) { person in
                    Button {
                        selectedPayer = person
                    } label: {
                        if person == effectivePayer {
                            Label(person, systemImage: "checkmark")
                        } else {
                            Text(person)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "person.fill")
                        .font(.caption2)
                    Text("Trả: \(effectivePayer)")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(trip.accentColor.opacity(0.75))
                }
                .foregroundStyle(trip.accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(trip.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Button {
                dismissKeyboardIfNeeded()
                showSplitSheet = true
            } label: {
                let isCustomized = isCustomSplitActive || isSubsetEqualSplitActive
                HStack(spacing: 5) {
                    Image(systemName: "person.2.fill")
                        .font(.caption2)
                    Text(splitButtonLabel)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 10, weight: .semibold))
                        .opacity(0.75)
                }
                .foregroundStyle(isCustomized ? trip.accentColor : Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    isCustomized ? trip.accentColor.opacity(0.12) : AppTheme.cardBackground,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var categoryGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)
        return LazyVGrid(columns: columns, spacing: 6) {
            ForEach(ExpenseCategory.allCases) { category in
                let isSelected = selectedCategory == category
                VStack(spacing: 3) {
                    Image(systemName: category.icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isSelected ? .white : category.color)
                    Text(category.shortTitle)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    isSelected ? category.color : AppTheme.cardBackground,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isSelected ? category.color : Color.primary.opacity(0.06), lineWidth: 1)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    dismissKeyboardIfNeeded()
                    categoryFeedbackCount += 1
                    selectedCategory = category
                }
                .onLongPressGesture(minimumDuration: 0.35) {
                    dismissKeyboardIfNeeded()
                    selectedCategory = category
                    if currentAmount > 0 {
                        saveExpense(
                            amount: currentAmount,
                            category: category,
                            note: note,
                            date: selectedDate,
                            resetPad: true
                        )
                    } else {
                        categoryFeedbackCount += 1
                    }
                }
            }
        }
    }

    private var datePickerSheet: some View {
        let minDate = trip.startOfTripDay
        let calendar = Calendar.current
        let today = Date()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: today)

        return NavigationStack {
            VStack(spacing: 16) {
                HStack(spacing: 10) {
                    if calendar.startOfDay(for: today) >= minDate {
                        quickDateChip("Hôm nay", date: today)
                    }
                    if let yesterday, calendar.startOfDay(for: yesterday) >= minDate {
                        quickDateChip("Hôm qua", date: yesterday)
                    }
                    if let twoDaysAgo, calendar.startOfDay(for: twoDaysAgo) >= minDate {
                        quickDateChip("2 ngày trước", date: twoDaysAgo)
                    }
                }
                .padding(.horizontal)

                DatePicker(
                    "Thời gian chi",
                    selection: $selectedDate,
                    in: minDate...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.graphical)
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top)
            .navigationTitle("Chọn ngày chi")
            .inlineNavigationTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") {
                        showDateSheet = false
                    }
                }
            }
        }
    }

    private func quickDateChip(_ title: String, date: Date) -> some View {
        let isSameDay = Calendar.current.isDate(selectedDate, inSameDayAs: date)
        return Button {
            selectedDate = date
            showDateSheet = false
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSameDay ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    isSameDay ? trip.accentColor : AppTheme.cardBackground,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func submitSmartInput() {
        guard let parsed = parsedSmartExpense else { return }
        selectedCategory = parsed.category
        saveExpense(
            amount: parsed.amount,
            category: parsed.category,
            note: parsed.note,
            date: selectedDate,
            resetPad: false
        )
        smartInputText = ""
    }

    private func saveExpense(
        amount: Double,
        category: ExpenseCategory,
        note: String,
        date: Date,
        resetPad: Bool
    ) {
        guard amount > 0 else { return }
        guard trip.canAddExpenses(asOf: Date()),
              Calendar.current.startOfDay(for: date) >= trip.startOfTripDay else {
            return
        }

        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let payer = effectivePayer

        var finalSplitAmong: [String] = []
        var finalCustomSplits: [String: Double] = [:]

        if trip.isGroupTrip {
            let eps = SettlementCalculator.epsilon(for: trip.currency)
            if splitMode == .custom {
                let validCustom = validCustomSplitAmounts
                let customSum = validCustom.values.reduce(0, +)
                if !validCustom.isEmpty && abs(customSum - amount) <= eps {
                    finalCustomSplits = validCustom
                }
            } else {
                let selected = validSelectedSplitMembers
                if !selected.isEmpty && selected.count < trip.participants.count {
                    finalSplitAmong = selected
                }
            }
        }

        let expense = Expense(
            amount: amount,
            category: category,
            note: trimmedNote,
            date: date,
            paidBy: payer,
            splitAmong: finalSplitAmong,
            customSplits: finalCustomSplits,
            trip: trip
        )
        modelContext.insert(expense)
        try? modelContext.save()

        saveFeedbackCount += 1

        undoSnapshot = UndoSnapshot(
            expenseID: expense.id,
            amount: amount,
            category: category,
            note: trimmedNote,
            date: date,
            paidBy: payer,
            splitAmong: finalSplitAmong,
            customSplits: finalCustomSplits
        )

        let compactAmount = trip.currency.format(amount)
        let label = trimmedNote.isEmpty ? category.shortTitle : trimmedNote
        showToast(
            ToastMessage(
                title: "Đã lưu \(compactAmount) · \(label)",
                icon: "checkmark.circle.fill",
                tint: .green,
                canEdit: true,
                canUndo: true
            )
        )

        if resetPad {
            engine.clear()
            self.note = ""
            resetSplitSelectionOnly()
        } else if !finalCustomSplits.isEmpty {
            resetSplitSelectionOnly()
        }
    }

    private func refreshStartDateState() {
        let now = Date()
        referenceDate = now
        if trip.hasNotStarted(asOf: now) {
            showSmartInput = false
            dismissKeyboardIfNeeded()
        } else if Calendar.current.startOfDay(for: selectedDate) < trip.startOfTripDay {
            selectedDate = max(now, trip.startOfTripDay)
        }
    }

    private func resetGroupSplitState() {
        selectedPayer = trip.participants.first ?? ""
        resetSplitSelectionOnly()
    }

    private func resetSplitSelectionOnly() {
        splitMode = .equal
        selectedSplitMembers = Set(trip.participants)
        customSplitAmounts = [:]
    }

    private func syncGroupSplitState() {
        if !trip.participants.contains(selectedPayer) {
            selectedPayer = trip.participants.first ?? ""
        }
        let memberSet = Set(trip.participants)
        let filteredSelected = selectedSplitMembers.intersection(memberSet)
        selectedSplitMembers = filteredSelected.isEmpty ? memberSet : filteredSelected

        let filteredCustom = customSplitAmounts.filter { memberSet.contains($0.key) && $0.value > 0 }
        customSplitAmounts = filteredCustom
        if splitMode == .custom && filteredCustom.isEmpty {
            splitMode = .equal
        }
    }

    private func openEditForLastExpense() {
        guard let snapshot = undoSnapshot else { return }
        let targetID = snapshot.expenseID
        let descriptor = FetchDescriptor<Expense>(
            predicate: #Predicate { $0.id == targetID }
        )
        if let target = (try? modelContext.fetch(descriptor))?.first {
            dismissToast()
            editingRecentExpense = target
        }
    }

    private func undoLastExpense() {
        guard let snapshot = undoSnapshot else { return }
        let targetID = snapshot.expenseID
        let descriptor = FetchDescriptor<Expense>(
            predicate: #Predicate { $0.id == targetID }
        )
        if let target = (try? modelContext.fetch(descriptor))?.first {
            modelContext.delete(target)
            try? modelContext.save()
        }

        engine.setValue(snapshot.amount)
        selectedCategory = snapshot.category
        note = snapshot.note
        selectedDate = snapshot.date
        if !snapshot.paidBy.isEmpty {
            selectedPayer = snapshot.paidBy
        }
        if !snapshot.customSplits.isEmpty {
            splitMode = .custom
            customSplitAmounts = snapshot.customSplits
            selectedSplitMembers = Set(snapshot.customSplits.keys)
        } else if !snapshot.splitAmong.isEmpty {
            splitMode = .equal
            customSplitAmounts = [:]
            selectedSplitMembers = Set(snapshot.splitAmong)
        } else {
            resetSplitSelectionOnly()
        }

        undoSnapshot = nil
        showToast(
            ToastMessage(
                title: "Đã hoàn tác khoản chi",
                icon: "arrow.uturn.backward.circle.fill",
                tint: .orange,
                canUndo: false
            )
        )
    }

    private func showToast(_ message: ToastMessage) {
        toastDismissTask?.cancel()
        withAnimation {
            toast = message
        }
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(4.0))
            guard !Task.isCancelled else { return }
            withAnimation {
                toast = nil
            }
        }
    }

    private func dismissToast() {
        toastDismissTask?.cancel()
        withAnimation {
            toast = nil
        }
    }

    private func dismissKeyboardIfNeeded() {
        smartInputFocused = false
        noteFocused = false
        AppTheme.dismissKeyboard()
    }

    private func shortDateLabel(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Hôm nay"
        } else if calendar.isDateInYesterday(date) {
            return "Hôm qua"
        } else {
            return date.formatted(.dateTime.day().month())
        }
    }

    private func progressColor(_ progress: Double) -> Color {
        if progress > 1.0 { return .red }
        if progress >= 0.8 { return .orange }
        return trip.accentColor
    }
}
