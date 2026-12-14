import Foundation
import SwiftData
import SwiftUI

struct TripEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let tripToEdit: Trip?
    var onSaved: ((Trip) -> Void)?

    @State private var name: String = ""
    @State private var emoji: String = "✈️"
    @State private var colorName: String = TripAccentColor.blue.rawValue
    @State private var currency: CurrencyCode = .vnd
    @State private var exchangeRateText: String = "1"
    @State private var budgetText: String = ""
    @State private var startDate: Date = Date()
    @State private var hasEndDate: Bool = false
    @State private var endDate: Date = Date()
    @State private var participants: [String] = []
    @State private var newParticipantName: String = ""

    private let emojiChoices = ["✈️", "🏖️", "🏔️", "🌲", "🍜", "🚗", "🇯🇵", "🇰🇷", "🇹🇭", "🏕️", "🛍️", "💳"]

    private var selectedAccent: Color {
        (TripAccentColor(rawValue: colorName) ?? .blue).color
    }

    private var isEditing: Bool {
        tripToEdit != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin chuyến đi") {
                    TextField("Tên chuyến đi (vd: Phú Quốc, Nhật Bản...)", text: $name)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(emojiChoices, id: \.self) { item in
                                Button {
                                    emoji = item
                                } label: {
                                    Text(item)
                                        .font(.title2)
                                        .frame(width: 40, height: 40)
                                        .background(
                                            emoji == item ? selectedAccent.opacity(0.2) : AppTheme.tertiaryBackground,
                                            in: Circle()
                                        )
                                        .overlay(
                                            Circle().strokeBorder(emoji == item ? selectedAccent : .clear, lineWidth: 2)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(TripAccentColor.allCases) { accent in
                                Button {
                                    colorName = accent.rawValue
                                } label: {
                                    Circle()
                                        .fill(accent.color)
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                                .opacity(colorName == accent.rawValue ? 1 : 0)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Tiền tệ & Ngân sách") {
                    Picker("Tiền tệ", selection: $currency) {
                        ForEach(CurrencyCode.allCases) { code in
                            Text(code.name).tag(code)
                        }
                    }
                    .onChange(of: currency) { _, newValue in
                        if newValue == .vnd {
                            exchangeRateText = "1"
                        } else {
                            exchangeRateText = formatRate(newValue.defaultRateToVND)
                        }
                    }

                    if currency != .vnd {
                        HStack {
                            Text("1 \(currency.rawValue) =")
                                .foregroundStyle(.secondary)
                            TextField("Tỷ giá", text: $exchangeRateText)
                                .decimalKeyboardIfAvailable()
                                .multilineTextAlignment(.trailing)
                            Text("₫")
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Text("Ngân sách (\(currency.symbol))")
                        Spacer()
                        TextField("Không giới hạn", text: $budgetText)
                            .decimalKeyboardIfAvailable()
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section {
                    DatePicker("Bắt đầu", selection: $startDate, displayedComponents: .date)
                    Toggle("Có ngày kết thúc", isOn: $hasEndDate)
                    if hasEndDate {
                        DatePicker("Kết thúc", selection: $endDate, in: startDate..., displayedComponents: .date)
                    }
                } header: {
                    Text("Thời gian")
                } footer: {
                    if Calendar.current.startOfDay(for: startDate) > Calendar.current.startOfDay(for: Date()) {
                        Text("Ngày bắt đầu ở tương lai — chỉ có thể nhập chi tiêu từ ngày \(startDate.formatted(.dateTime.day().month().year())) trở đi.")
                    }
                }

                Section {
                    HStack(spacing: 8) {
                        TextField("Thêm thành viên (vd: Minh, Lan...)", text: $newParticipantName)
                            .submitLabel(.done)
                            .onSubmit {
                                addParticipant()
                            }

                        Button("Thêm") {
                            addParticipant()
                        }
                        .buttonStyle(.borderless)
                        .fontWeight(.semibold)
                        .disabled(newParticipantName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    ForEach(participants, id: \.self) { person in
                        HStack {
                            Image(systemName: "person.circle.fill")
                                .foregroundStyle(selectedAccent)
                            Text(person)
                            Spacer()
                            Button {
                                removeParticipant(person)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                } header: {
                    Text("Chia tiền nhóm (Tuỳ chọn)")
                } footer: {
                    if participants.count == 1 {
                        Text("Cần ít nhất 2 thành viên để bật chia tiền nhóm.")
                            .foregroundStyle(.orange)
                    } else {
                        Text("Để trống nếu đi một mình. Có thể nhập nhiều tên cách nhau bằng dấu phẩy. Khi thêm người đầu tiên, \"Tôi\" sẽ được thêm tự động.")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .dismissKeyboardOnTapOutside()
            .keyboardDoneToolbar()
            .navigationTitle(isEditing ? "Sửa chuyến đi" : "Chuyến đi mới")
            .inlineNavigationTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Lưu" : "Tạo") {
                        saveTrip()
                    }
                    .fontWeight(.bold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                loadInitialValues()
            }
        }
    }

    private func loadInitialValues() {
        guard let trip = tripToEdit else { return }
        name = trip.name
        emoji = trip.emoji
        colorName = trip.colorName
        currency = trip.currency
        exchangeRateText = formatRate(trip.exchangeRateToVND)
        budgetText = trip.budget > 0 ? String(format: "%.0f", trip.budget) : ""
        startDate = trip.startDate
        if let end = trip.endDate {
            hasEndDate = true
            endDate = end
        } else {
            hasEndDate = false
            endDate = trip.startDate
        }
        participants = trip.participants
    }

    private func addParticipant() {
        let names = newParticipantName
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !names.isEmpty else { return }

        if participants.isEmpty && !names.contains(where: { $0.caseInsensitiveCompare("Tôi") == .orderedSame }) {
            participants.append("Tôi")
        }
        for name in names {
            if !participants.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
                participants.append(name)
            }
        }
        newParticipantName = ""
    }

    private func removeParticipant(_ name: String) {
        participants.removeAll { $0 == name }
        if participants.count == 1 && participants.first == "Tôi" {
            participants.removeAll()
        }
    }

    private func saveTrip() {
        if !newParticipantName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            addParticipant()
        }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        let parsedRate: Double
        if currency == .vnd {
            parsedRate = 1
        } else {
            let cleaned = exchangeRateText.replacingOccurrences(of: ",", with: ".")
            parsedRate = max(0.01, Double(cleaned) ?? currency.defaultRateToVND)
        }

        let cleanedBudget = budgetText
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: ",", with: "")
        let parsedBudget = max(0, Double(cleanedBudget) ?? 0)

        if let trip = tripToEdit {
            trip.name = trimmedName
            trip.emoji = emoji
            trip.colorName = colorName
            trip.currency = currency
            trip.exchangeRateToVND = parsedRate
            trip.budget = parsedBudget
            trip.startDate = startDate
            trip.endDate = hasEndDate ? endDate : nil
            trip.participants = participants
            if participants.count > 1, let defaultPayer = participants.first {
                for expense in trip.expenses where expense.paidBy.isEmpty {
                    expense.paidBy = defaultPayer
                }
            }
            try? modelContext.save()
            onSaved?(trip)
        } else {
            let newTrip = Trip(
                name: trimmedName,
                emoji: emoji,
                colorName: colorName,
                currency: currency,
                exchangeRateToVND: parsedRate,
                budget: parsedBudget,
                startDate: startDate,
                endDate: hasEndDate ? endDate : nil,
                participants: participants
            )
            modelContext.insert(newTrip)
            try? modelContext.save()
            onSaved?(newTrip)
        }

        dismiss()
    }

    private func formatRate(_ rate: Double) -> String {
        if abs(rate.truncatingRemainder(dividingBy: 1)) < 0.001 {
            return String(format: "%.0f", rate)
        }
        return String(format: "%.2f", rate)
    }
}
