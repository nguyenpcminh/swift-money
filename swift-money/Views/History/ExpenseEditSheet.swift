import Foundation
import SwiftData
import SwiftUI

struct ExpenseEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let expense: Expense
    let trip: Trip

    @State private var amountText: String
    @State private var category: ExpenseCategory
    @State private var note: String
    @State private var date: Date
    @State private var paidBy: String
    @State private var splitMode: SplitMode
    @State private var splitAll: Bool
    @State private var selectedSplitMembers: Set<String>
    @State private var customAmountTexts: [String: String]

    init(expense: Expense, trip: Trip) {
        self.expense = expense
        self.trip = trip

        let formattedAmount = SplitConfigSheet.formatInputNumber(
            expense.amount,
            allowsDecimals: trip.currency.allowsDecimals
        )
        let validPayer = trip.participants.contains(expense.paidBy)
            ? expense.paidBy
            : (trip.participants.first ?? "")

        let validCustom = expense.validCustomSplits(in: trip)
        let validSplit = expense.validSplitAmong(in: trip)

        let initialMode: SplitMode = validCustom.isEmpty ? .equal : .custom
        let initialSplitAll = validSplit.isEmpty || validSplit.count == trip.participants.count
        let initialSelected = initialSplitAll ? Set(trip.participants) : Set(validSplit)

        var texts: [String: String] = [:]
        for person in trip.participants {
            if let amt = validCustom[person], amt > 0 {
                texts[person] = SplitConfigSheet.formatInputNumber(
                    amt,
                    allowsDecimals: trip.currency.allowsDecimals
                )
            } else {
                texts[person] = ""
            }
        }

        _amountText = State(initialValue: formattedAmount)
        _category = State(initialValue: expense.category)
        _note = State(initialValue: expense.note)
        _date = State(initialValue: expense.date)
        _paidBy = State(initialValue: validPayer)
        _splitMode = State(initialValue: initialMode)
        _splitAll = State(initialValue: initialSplitAll)
        _selectedSplitMembers = State(initialValue: initialSelected)
        _customAmountTexts = State(initialValue: texts)
    }

    private var eps: Double {
        SettlementCalculator.epsilon(for: trip.currency)
    }

    private var parsedAmount: Double? {
        SplitConfigSheet.parseAmountText(amountText, allowsDecimals: trip.currency.allowsDecimals)
    }

    private var parsedCustomSplits: [String: Double] {
        var result: [String: Double] = [:]
        for person in trip.participants {
            if let val = SplitConfigSheet.parseAmountText(
                customAmountTexts[person] ?? "",
                allowsDecimals: trip.currency.allowsDecimals
            ), val > 0 {
                result[person] = val
            }
        }
        return result
    }

    private var allocatedSum: Double {
        parsedCustomSplits.values.reduce(0, +)
    }

    private var isCustomSplitValid: Bool {
        guard let total = parsedAmount else { return false }
        return allocatedSum > eps && abs(allocatedSum - total) <= eps
    }

    private var minEditableDate: Date {
        min(expense.date, trip.startOfTripDay)
    }

    private var canSave: Bool {
        guard parsedAmount != nil else { return false }
        if trip.isGroupTrip && splitMode == .custom {
            return isCustomSplitValid
        }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Số tiền (\(trip.currency.rawValue))") {
                    HStack {
                        Text(trip.currency.symbol)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.secondary)
                        TextField("0", text: $amountText)
                            .font(.title2.weight(.bold).monospacedDigit())
                            .decimalKeyboardIfAvailable()
                    }
                }

                Section("Danh mục") {
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(ExpenseCategory.allCases) { item in
                            let isSelected = category == item
                            Button {
                                category = item
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: item.icon)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(isSelected ? .white : item.color)
                                    Text(item.shortTitle)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(isSelected ? .white : .primary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    isSelected ? item.color : AppTheme.tertiaryBackground,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Chi tiết") {
                    TextField("Ghi chú", text: $note)
                    DatePicker("Thời gian", selection: $date, in: minEditableDate..., displayedComponents: [.date, .hourAndMinute])
                }

                if trip.isGroupTrip {
                    groupSplitSection
                }

                Section {
                    Button(role: .destructive) {
                        modelContext.delete(expense)
                        try? modelContext.save()
                        dismiss()
                    } label: {
                        HStack {
                            Spacer()
                            Label("Xoá khoản chi này", systemImage: "trash")
                            Spacer()
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .keyboardDoneToolbar()
            .navigationTitle("Sửa khoản chi")
            .inlineNavigationTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        saveChanges()
                    }
                    .fontWeight(.bold)
                    .disabled(!canSave)
                }
            }
        }
    }

    private var groupSplitSection: some View {
        Section("Chia tiền nhóm") {
            Picker("Người trả", selection: $paidBy) {
                ForEach(trip.participants, id: \.self) { person in
                    Text(person).tag(person)
                }
            }

            Picker("Cách chia", selection: $splitMode) {
                ForEach(SplitMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if splitMode == .equal {
                Toggle("Chia đều tất cả (\(trip.participants.count) người)", isOn: $splitAll)

                if !splitAll {
                    let activeCount = max(1, trip.participants.filter { selectedSplitMembers.contains($0) }.count)
                    let perPerson = (parsedAmount ?? 0) / Double(activeCount)

                    ForEach(trip.participants, id: \.self) { person in
                        let isSelected = selectedSplitMembers.contains(person)
                        Button {
                            toggleMember(person)
                        } label: {
                            HStack {
                                Text(person)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if isSelected, parsedAmount != nil {
                                    Text(trip.currency.format(perPerson))
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isSelected ? trip.accentColor : .secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                let total = parsedAmount ?? 0
                let remaining = total - allocatedSum

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Đã phân bổ")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(trip.currency.format(allocatedSum))
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(total > 0 && abs(remaining) <= eps ? Color.green : Color.primary)
                    }
                    .font(.subheadline)

                    if total > 0 && abs(remaining) > eps {
                        HStack {
                            Text(remaining > 0 ? "Còn thiếu" : "Vượt quá")
                                .foregroundStyle(remaining > 0 ? Color.orange : Color.red)
                            Spacer()
                            Text(trip.currency.format(abs(remaining)))
                                .fontWeight(.bold)
                                .monospacedDigit()
                                .foregroundStyle(remaining > 0 ? Color.orange : Color.red)
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.vertical, 2)

                HStack(spacing: 12) {
                    if total > 0 {
                        Button {
                            fillEqualCustomAmounts(total: total)
                        } label: {
                            Label("Chia đều", systemImage: "equal.circle")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.borderless)
                    }

                    Spacer()

                    Button(role: .destructive) {
                        for person in trip.participants {
                            customAmountTexts[person] = ""
                        }
                    } label: {
                        Text("Xoá hết")
                            .font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.borderless)
                }

                ForEach(trip.participants, id: \.self) { person in
                    HStack(spacing: 8) {
                        Text(person)
                            .frame(minWidth: 70, alignment: .leading)

                        Spacer()

                        if total > 0 && remaining > eps {
                            Button {
                                let current = parsedCustomSplits[person] ?? 0
                                let next = current + remaining
                                customAmountTexts[person] = SplitConfigSheet.formatInputNumber(
                                    next,
                                    allowsDecimals: trip.currency.allowsDecimals
                                )
                            } label: {
                                Text("+\(trip.currency.formatCompact(remaining))")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(trip.accentColor)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .background(trip.accentColor.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.borderless)
                        }

                        TextField("0", text: bindingForPerson(person))
                            .decimalKeyboardIfAvailable()
                            .multilineTextAlignment(.trailing)
                            .font(.body.weight(.semibold).monospacedDigit())
                            .frame(maxWidth: 120)

                        Text(trip.currency.symbol)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func bindingForPerson(_ person: String) -> Binding<String> {
        Binding(
            get: { customAmountTexts[person] ?? "" },
            set: { customAmountTexts[person] = $0 }
        )
    }

    private func toggleMember(_ member: String) {
        if selectedSplitMembers.contains(member) {
            if selectedSplitMembers.count > 1 {
                selectedSplitMembers.remove(member)
            }
        } else {
            selectedSplitMembers.insert(member)
        }
    }

    private func fillEqualCustomAmounts(total: Double) {
        customAmountTexts = SplitConfigSheet.equalCustomAmountTexts(
            total: total,
            participants: trip.participants,
            allowsDecimals: trip.currency.allowsDecimals
        )
    }

    private func saveChanges() {
        guard let newAmount = parsedAmount else { return }
        expense.amount = newAmount
        expense.category = category
        expense.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        expense.date = date

        if trip.isGroupTrip {
            expense.paidBy = trip.participants.contains(paidBy)
                ? paidBy
                : (trip.participants.first ?? "")

            switch splitMode {
            case .custom:
                expense.customSplits = parsedCustomSplits
                expense.splitAmong = []
            case .equal:
                expense.customSplits = [:]
                let validMembers = trip.participants.filter { selectedSplitMembers.contains($0) }
                if splitAll || validMembers.isEmpty || validMembers.count == trip.participants.count {
                    expense.splitAmong = []
                } else {
                    expense.splitAmong = validMembers
                }
            }
        }

        try? modelContext.save()
        dismiss()
    }
}
