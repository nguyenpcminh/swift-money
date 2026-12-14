import SwiftUI

struct SplitConfigSheet: View {
    @Environment(\.dismiss) private var dismiss

    let trip: Trip
    let totalAmount: Double
    @Binding var splitMode: SplitMode
    @Binding var selectedSplitMembers: Set<String>
    @Binding var customSplitAmounts: [String: Double]
    var onCustomTotalComputed: ((Double) -> Void)? = nil

    @State private var draftMode: SplitMode
    @State private var draftSplitAll: Bool
    @State private var draftSelectedMembers: Set<String>
    @State private var customAmountTexts: [String: String]

    init(
        trip: Trip,
        totalAmount: Double,
        splitMode: Binding<SplitMode>,
        selectedSplitMembers: Binding<Set<String>>,
        customSplitAmounts: Binding<[String: Double]>,
        onCustomTotalComputed: ((Double) -> Void)? = nil
    ) {
        self.trip = trip
        self.totalAmount = totalAmount
        self._splitMode = splitMode
        self._selectedSplitMembers = selectedSplitMembers
        self._customSplitAmounts = customSplitAmounts
        self.onCustomTotalComputed = onCustomTotalComputed

        let validSelected = Set(trip.participants.filter { selectedSplitMembers.wrappedValue.contains($0) })
        let initialSelected = validSelected.isEmpty ? Set(trip.participants) : validSelected

        self._draftMode = State(initialValue: splitMode.wrappedValue)
        self._draftSplitAll = State(initialValue: initialSelected.count == trip.participants.count)
        self._draftSelectedMembers = State(initialValue: initialSelected)

        var texts: [String: String] = [:]
        for person in trip.participants {
            if let amt = customSplitAmounts.wrappedValue[person], amt > 0 {
                texts[person] = Self.formatInputNumber(amt, allowsDecimals: trip.currency.allowsDecimals)
            } else {
                texts[person] = ""
            }
        }
        self._customAmountTexts = State(initialValue: texts)
    }

    private var eps: Double {
        SettlementCalculator.epsilon(for: trip.currency)
    }

    private var parsedCustomAmounts: [String: Double] {
        var result: [String: Double] = [:]
        for person in trip.participants {
            if let value = Self.parseAmountText(customAmountTexts[person] ?? "", allowsDecimals: trip.currency.allowsDecimals),
               value > 0 {
                result[person] = value
            }
        }
        return result
    }

    private var allocatedSum: Double {
        parsedCustomAmounts.values.reduce(0, +)
    }

    private var remainingAmount: Double {
        totalAmount - allocatedSum
    }

    private var canConfirm: Bool {
        switch draftMode {
        case .equal:
            return draftSplitAll || !draftSelectedMembers.isEmpty
        case .custom:
            if totalAmount > 0 {
                return allocatedSum > eps && abs(allocatedSum - totalAmount) <= eps
            } else {
                return allocatedSum > eps
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Cách chia", selection: $draftMode) {
                        ForEach(SplitMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if draftMode == .equal {
                    equalSplitSection
                } else {
                    customSplitSection
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .keyboardDoneToolbar()
            .navigationTitle("Chia tiền")
            .inlineNavigationTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") {
                        applyAndDismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(!canConfirm)
                }
            }
        }
    }

    private var equalSplitSection: some View {
        Section {
            Toggle("Chia đều tất cả (\(trip.participants.count) người)", isOn: $draftSplitAll)

            if !draftSplitAll {
                let selectedCount = max(1, draftSelectedMembers.count)
                let perPerson = totalAmount > 0 ? totalAmount / Double(selectedCount) : 0

                ForEach(trip.participants, id: \.self) { person in
                    let isSelected = draftSelectedMembers.contains(person)
                    Button {
                        toggleMember(person)
                    } label: {
                        HStack {
                            Text(person)
                                .foregroundStyle(.primary)
                            Spacer()
                            if isSelected && totalAmount > 0 {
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
        } footer: {
            if totalAmount > 0 {
                let count = draftSplitAll ? trip.participants.count : max(1, draftSelectedMembers.count)
                let perPerson = totalAmount / Double(count)
                Text("Mỗi người \(trip.currency.format(perPerson)) (\(count) người)")
            }
        }
    }

    private var customSplitSection: some View {
        Section {
            if totalAmount > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Tổng khoản chi")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(trip.currency.format(totalAmount))
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    }
                    .font(.subheadline)

                    HStack {
                        Text("Đã phân bổ")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(trip.currency.format(allocatedSum))
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(abs(remainingAmount) <= eps ? Color.green : Color.primary)
                    }
                    .font(.subheadline)

                    if abs(remainingAmount) > eps {
                        HStack {
                            Text(remainingAmount > 0 ? "Còn thiếu" : "Vượt quá")
                                .foregroundStyle(remainingAmount > 0 ? Color.orange : Color.red)
                            Spacer()
                            Text(trip.currency.format(abs(remainingAmount)))
                                .fontWeight(.bold)
                                .monospacedDigit()
                                .foregroundStyle(remainingAmount > 0 ? Color.orange : Color.red)
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.vertical, 2)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Tổng đã nhập")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(trip.currency.format(allocatedSum))
                            .fontWeight(.bold)
                            .monospacedDigit()
                            .foregroundStyle(trip.accentColor)
                    }
                    .font(.subheadline)
                    Text("Tổng các phần sẽ tự điền vào số tiền khoản chi.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }

            HStack(spacing: 12) {
                if totalAmount > 0 {
                    Button {
                        fillEqualCustomAmounts()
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

                    if totalAmount > 0 && remainingAmount > eps {
                        Button {
                            let current = parsedCustomAmounts[person] ?? 0
                            let next = current + remainingAmount
                            customAmountTexts[person] = Self.formatInputNumber(
                                next,
                                allowsDecimals: trip.currency.allowsDecimals
                            )
                        } label: {
                            Text("+\(trip.currency.formatCompact(remainingAmount))")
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

    private func bindingForPerson(_ person: String) -> Binding<String> {
        Binding(
            get: { customAmountTexts[person] ?? "" },
            set: { customAmountTexts[person] = $0 }
        )
    }

    private func toggleMember(_ member: String) {
        if draftSelectedMembers.contains(member) {
            if draftSelectedMembers.count > 1 {
                draftSelectedMembers.remove(member)
            }
        } else {
            draftSelectedMembers.insert(member)
        }
    }

    private func fillEqualCustomAmounts() {
        customAmountTexts = Self.equalCustomAmountTexts(
            total: totalAmount,
            participants: trip.participants,
            allowsDecimals: trip.currency.allowsDecimals
        )
    }

    nonisolated static func equalCustomAmountTexts(
        total: Double,
        participants: [String],
        allowsDecimals: Bool
    ) -> [String: String] {
        guard total > 0, !participants.isEmpty else { return [:] }
        var texts: [String: String] = [:]
        let count = participants.count
        if allowsDecimals {
            let centsTotal = Int((total * 100).rounded())
            let baseCents = centsTotal / count
            var remainder = centsTotal % count
            for person in participants {
                let extra = remainder > 0 ? 1 : 0
                if remainder > 0 { remainder -= 1 }
                let value = Double(baseCents + extra) / 100.0
                texts[person] = formatInputNumber(value, allowsDecimals: true)
            }
        } else {
            let intTotal = Int(total.rounded())
            let base = intTotal / count
            var remainder = intTotal % count
            for person in participants {
                let extra = remainder > 0 ? 1 : 0
                if remainder > 0 { remainder -= 1 }
                texts[person] = formatInputNumber(Double(base + extra), allowsDecimals: false)
            }
        }
        return texts
    }

    private func applyAndDismiss() {
        splitMode = draftMode
        switch draftMode {
        case .equal:
            customSplitAmounts = [:]
            if draftSplitAll {
                selectedSplitMembers = Set(trip.participants)
            } else {
                let valid = Set(trip.participants.filter { draftSelectedMembers.contains($0) })
                selectedSplitMembers = valid.isEmpty ? Set(trip.participants) : valid
            }
        case .custom:
            let parsed = parsedCustomAmounts
            customSplitAmounts = parsed
            selectedSplitMembers = Set(parsed.keys)
            if totalAmount <= 0, allocatedSum > eps {
                onCustomTotalComputed?(allocatedSum)
            }
        }
        dismiss()
    }

    nonisolated static func parseAmountText(_ text: String, allowsDecimals: Bool) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let cleaned = trimmed
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: allowsDecimals ? "." : "")
        if let value = Double(cleaned), value > 0 {
            return allowsDecimals ? (value * 100).rounded() / 100 : value.rounded()
        }
        return nil
    }

    nonisolated static func formatInputNumber(_ value: Double, allowsDecimals: Bool) -> String {
        if allowsDecimals {
            let rounded = (value * 100).rounded() / 100
            if abs(rounded.truncatingRemainder(dividingBy: 1)) < 0.001 {
                return String(format: "%.0f", rounded)
            }
            var formatted = String(format: "%.2f", rounded)
            while formatted.hasSuffix("0") {
                formatted.removeLast()
            }
            if formatted.hasSuffix(".") {
                formatted.removeLast()
            }
            return formatted
        }
        return String(format: "%.0f", value.rounded())
    }
}
