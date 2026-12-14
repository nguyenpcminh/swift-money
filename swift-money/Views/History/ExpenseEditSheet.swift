import Foundation
import SwiftData
import SwiftUI

struct ExpenseEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let expense: Expense
    let trip: Trip

    @State private var amountText: String = ""
    @State private var category: ExpenseCategory = .food
    @State private var note: String = ""
    @State private var date: Date = Date()
    @State private var paidBy: String = ""
    @State private var splitAll: Bool = true
    @State private var selectedSplitMembers: Set<String> = []

    private var parsedAmount: Double? {
        let cleaned = amountText
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: trip.currency.allowsDecimals ? "." : "")
        if let value = Double(cleaned), value > 0 {
            return trip.currency.allowsDecimals ? value : value.rounded()
        }
        return nil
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
                    DatePicker("Thời gian", selection: $date, displayedComponents: [.date, .hourAndMinute])
                }

                if trip.isGroupTrip {
                    Section("Chia tiền nhóm") {
                        Picker("Người trả", selection: $paidBy) {
                            ForEach(trip.participants, id: \.self) { person in
                                Text(person).tag(person)
                            }
                        }

                        Toggle("Chia đều tất cả (\(trip.participants.count) người)", isOn: $splitAll)

                        if !splitAll {
                            ForEach(trip.participants, id: \.self) { person in
                                Button {
                                    toggleMember(person)
                                } label: {
                                    HStack {
                                        Text(person)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: selectedSplitMembers.contains(person) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(selectedSplitMembers.contains(person) ? trip.accentColor : .secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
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
                    .disabled(parsedAmount == nil)
                }
            }
            .onAppear {
                loadInitialState()
            }
        }
    }

    private func loadInitialState() {
        if trip.currency.allowsDecimals {
            let rounded = (expense.amount * 100).rounded() / 100
            if abs(rounded.truncatingRemainder(dividingBy: 1)) < 0.001 {
                amountText = String(format: "%.0f", rounded)
            } else {
                amountText = String(format: "%.2f", rounded)
            }
        } else {
            amountText = String(format: "%.0f", expense.amount.rounded())
        }

        category = expense.category
        note = expense.note
        date = expense.date
        paidBy = trip.participants.contains(expense.paidBy)
            ? expense.paidBy
            : (trip.participants.first ?? "")

        if expense.splitAmong.isEmpty {
            splitAll = true
            selectedSplitMembers = Set(trip.participants)
        } else {
            splitAll = false
            selectedSplitMembers = Set(expense.splitAmong)
        }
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

    private func saveChanges() {
        guard let newAmount = parsedAmount else { return }
        expense.amount = newAmount
        expense.category = category
        expense.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        expense.date = date

        if trip.isGroupTrip {
            expense.paidBy = paidBy
            if splitAll || selectedSplitMembers.count == trip.participants.count {
                expense.splitAmong = []
            } else {
                expense.splitAmong = trip.participants.filter { selectedSplitMembers.contains($0) }
            }
        }

        try? modelContext.save()
        dismiss()
    }
}
