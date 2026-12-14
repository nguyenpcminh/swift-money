import Foundation
import SwiftData
import SwiftUI

struct ExpenseHistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    let trip: Trip
    let onOpenTrips: () -> Void
    let onSwitchToQuickEntry: () -> Void

    @State private var searchText = ""
    @State private var selectedCategoryFilter: ExpenseCategory?
    @State private var selectedPayerFilter: String?
    @State private var referenceDate: Date = Date()
    @State private var editingExpense: Expense?
    @State private var toast: ToastMessage?
    @State private var toastDismissTask: Task<Void, Never>?

    private struct DayGroup: Identifiable {
        let id: Date
        let date: Date
        let dayNumber: Int
        let subtotal: Double
        let expenses: [Expense]
    }

    private var categoryCounts: [ExpenseCategory: Int] {
        var counts: [ExpenseCategory: Int] = [:]
        for expense in trip.expenses {
            counts[expense.category, default: 0] += 1
        }
        return counts
    }

    private var activeCategories: [ExpenseCategory] {
        ExpenseCategory.allCases.filter { (categoryCounts[$0] ?? 0) > 0 }
    }

    private var filteredExpenses: [Expense] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()

        return trip.sortedExpenses.filter { expense in
            if let filter = selectedCategoryFilter, expense.category != filter {
                return false
            }
            if trip.isGroupTrip, let payerFilter = selectedPayerFilter {
                if expense.effectivePayer(in: trip) != payerFilter {
                    return false
                }
            }
            if !query.isEmpty {
                let noteNorm = expense.note
                    .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
                    .lowercased()
                let catNorm = expense.category.title
                    .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
                    .lowercased()
                let payerNorm = (trip.isGroupTrip ? expense.effectivePayer(in: trip) : expense.paidBy)
                    .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
                    .lowercased()

                return noteNorm.contains(query) || catNorm.contains(query) || payerNorm.contains(query)
            }
            return true
        }
    }

    private var dayGroups: [DayGroup] {
        let calendar = Calendar.current
        let tripStartDay = calendar.startOfDay(for: trip.startDate)
        let grouped = Dictionary(grouping: filteredExpenses) { calendar.startOfDay(for: $0.date) }

        return grouped.keys.sorted(by: >).map { day in
            let items = grouped[day] ?? []
            let subtotal = items.reduce(0) { $0 + $1.amount }
            let dayOffset = calendar.dateComponents([.day], from: tripStartDay, to: day).day ?? 0
            return DayGroup(
                id: day,
                date: day,
                dayNumber: dayOffset + 1,
                subtotal: subtotal,
                expenses: items
            )
        }
    }

    var body: some View {
        ZStack(alignment: .top) {
            AppTheme.groupedBackground.ignoresSafeArea()

            VStack(spacing: 10) {
                TripPillHeader(trip: trip, onTapTrip: onOpenTrips) {
                    Text("\(trip.expenses.count) khoản")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppTheme.cardBackground, in: Capsule())
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)

                HStack(spacing: 8) {
                    searchBar
                    if trip.isGroupTrip {
                        payerFilterMenu
                    }
                }
                .padding(.horizontal, 14)

                if !activeCategories.isEmpty {
                    categoryFilterBar
                }

                if trip.expenses.isEmpty {
                    emptyTripState
                } else if dayGroups.isEmpty {
                    emptyFilterState
                } else {
                    List {
                        ForEach(dayGroups) { group in
                            Section {
                                ForEach(group.expenses) { expense in
                                    expenseRow(expense)
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            editingExpense = expense
                                        }
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button(role: .destructive) {
                                                deleteExpense(expense)
                                            } label: {
                                                Label("Xoá", systemImage: "trash")
                                            }
                                        }
                                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                            if trip.canAddExpenses(asOf: referenceDate) {
                                                Button {
                                                    duplicateExpense(expense)
                                                } label: {
                                                    Label("Chi lại", systemImage: "doc.on.doc.fill")
                                                }
                                                .tint(.blue)
                                            }
                                        }
                                }
                            } header: {
                                HStack {
                                    Text(sectionTitle(for: group))
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text(trip.currency.format(group.subtotal))
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(.primary)
                                }
                                .textCase(nil)
                            }
                        }
                    }
                    .insetGroupedListStyleIfAvailable()
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                }
            }

            if let toast {
                UndoToastView(
                    message: toast,
                    onUndo: nil,
                    onDismiss: { dismissToast() }
                )
                .padding(.top, 52)
                .padding(.horizontal, 16)
                .zIndex(10)
            }
        }
        .dismissKeyboardOnTapOutside()
        .keyboardDoneToolbar()
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: toast)
        .onAppear {
            referenceDate = Date()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                referenceDate = Date()
            }
        }
        .onChange(of: trip.id) { _, _ in
            selectedPayerFilter = nil
            referenceDate = Date()
        }
        .sheet(item: $editingExpense) { expense in
            ExpenseEditSheet(expense: expense, trip: trip)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            TextField("Tìm ghi chú, danh mục...", text: $searchText)
                .font(.subheadline)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var payerFilterMenu: some View {
        Menu {
            Button {
                selectedPayerFilter = nil
            } label: {
                if selectedPayerFilter == nil {
                    Label("Tất cả", systemImage: "checkmark")
                } else {
                    Text("Tất cả")
                }
            }

            Divider()

            ForEach(trip.participants, id: \.self) { person in
                Button {
                    selectedPayerFilter = person
                } label: {
                    if selectedPayerFilter == person {
                        Label(person, systemImage: "checkmark")
                    } else {
                        Text(person)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "person.fill")
                    .font(.caption2.weight(.semibold))
                Text(selectedPayerFilter ?? "Tất cả")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(selectedPayerFilter != nil ? .white : trip.accentColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                selectedPayerFilter != nil ? trip.accentColor : AppTheme.cardBackground,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(
                    title: "Tất cả",
                    icon: nil,
                    color: trip.accentColor,
                    isSelected: selectedCategoryFilter == nil
                ) {
                    selectedCategoryFilter = nil
                }

                ForEach(activeCategories) { category in
                    let count = categoryCounts[category] ?? 0
                    filterChip(
                        title: "\(category.shortTitle) (\(count))",
                        icon: category.icon,
                        color: category.color,
                        isSelected: selectedCategoryFilter == category
                    ) {
                        if selectedCategoryFilter == category {
                            selectedCategoryFilter = nil
                        } else {
                            selectedCategoryFilter = category
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private func filterChip(
        title: String,
        icon: String?,
        color: Color,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.caption2.weight(.semibold))
                }
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(isSelected ? .white : .primary)
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background(isSelected ? color : AppTheme.cardBackground, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func expenseRow(_ expense: Expense) -> some View {
        HStack(spacing: 12) {
            CategoryBadge(category: expense.category, size: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(expense.displayTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(expense.date.formatted(date: .omitted, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if !expense.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("· \(expense.category.shortTitle)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if trip.isGroupTrip {
                        let payer = expense.effectivePayer(in: trip)
                        if !payer.isEmpty {
                            Text(payer)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(trip.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(trip.accentColor.opacity(0.12), in: Capsule())
                        }
                        if let splitLabel = expense.splitSummaryLabel(in: trip) {
                            Text(splitLabel)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(AppTheme.tertiaryBackground, in: Capsule())
                        }
                    }
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text(trip.currency.format(expense.amount))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(.primary)

                if trip.currency != .vnd {
                    Text("≈ \(CurrencyCode.vnd.formatCompact(expense.amount * trip.exchangeRateToVND))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var emptyTripState: some View {
        let isUpcoming = trip.hasNotStarted(asOf: referenceDate)
        return ContentUnavailableView {
            Label(
                isUpcoming ? "Chuyến đi chưa bắt đầu" : "Chưa có khoản chi nào",
                systemImage: isUpcoming ? "calendar.badge.clock" : "tray"
            )
        } description: {
            if isUpcoming {
                Text("Bắt đầu từ \(trip.startDate.formatted(.dateTime.day().month().year())). Bạn chỉ có thể nhập khoản chi từ ngày này trở đi.")
            } else {
                Text("Ghi nhanh từng ly cà phê, cuốc xe hay bữa ăn trong chuyến đi của bạn.")
            }
        } actions: {
            if trip.canAddExpenses(asOf: referenceDate) {
                Button {
                    onSwitchToQuickEntry()
                } label: {
                    Label("Chi nhanh ngay", systemImage: "bolt.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(trip.accentColor)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var emptyFilterState: some View {
        ContentUnavailableView {
            Label("Không tìm thấy khoản chi", systemImage: "magnifyingglass")
        } description: {
            Text("Thử đổi từ khoá hoặc bỏ bộ lọc danh mục.")
        } actions: {
            Button("Xoá bộ lọc") {
                searchText = ""
                selectedCategoryFilter = nil
                selectedPayerFilter = nil
            }
            .buttonStyle(.bordered)
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Helpers & Actions

    private func sectionTitle(for group: DayGroup) -> String {
        let calendar = Calendar.current
        let dayLabel: String
        if calendar.isDateInToday(group.date) {
            dayLabel = "Hôm nay"
        } else if calendar.isDateInYesterday(group.date) {
            dayLabel = "Hôm qua"
        } else {
            dayLabel = group.date.formatted(.dateTime.weekday(.abbreviated).day().month())
        }

        if group.dayNumber >= 1 {
            return "\(dayLabel) · Ngày \(group.dayNumber)"
        }
        return dayLabel
    }

    private func deleteExpense(_ expense: Expense) {
        modelContext.delete(expense)
        try? modelContext.save()
    }

    private func duplicateExpense(_ expense: Expense) {
        guard trip.canAddExpenses(asOf: Date()) else { return }
        let copy = Expense(
            amount: expense.amount,
            category: expense.category,
            note: expense.note,
            date: Date(),
            paidBy: expense.paidBy,
            splitAmong: expense.splitAmong,
            customSplits: expense.customSplits,
            trip: trip
        )
        modelContext.insert(copy)
        try? modelContext.save()

        showToast(
            ToastMessage(
                title: "Đã lặp lại \(trip.currency.format(copy.amount)) · \(copy.displayTitle)",
                icon: "doc.on.doc.fill",
                tint: .blue,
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
            try? await Task.sleep(for: .seconds(2.8))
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
}
