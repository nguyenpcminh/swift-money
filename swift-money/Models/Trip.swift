import Foundation
import SwiftData
import SwiftUI

nonisolated struct RecordedSettlement: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var from: String
    var to: String
    var amount: Double
    var date: Date = Date()
}

@Model
final class Trip {
    var id: UUID
    var name: String
    var emoji: String
    var colorName: String
    var currencyRaw: String
    var exchangeRateToVND: Double
    var budget: Double
    var startDate: Date
    var endDate: Date?
    var participants: [String]
    var settlements: [RecordedSettlement] = []
    var isArchived: Bool
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \Expense.trip)
    var expenses: [Expense] = []

    init(
        id: UUID = UUID(),
        name: String,
        emoji: String = "✈️",
        colorName: String = TripAccentColor.blue.rawValue,
        currency: CurrencyCode = .vnd,
        exchangeRateToVND: Double? = nil,
        budget: Double = 0,
        startDate: Date = Date(),
        endDate: Date? = nil,
        participants: [String] = [],
        settlements: [RecordedSettlement] = [],
        isArchived: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.colorName = colorName
        self.currencyRaw = currency.rawValue
        self.exchangeRateToVND = exchangeRateToVND ?? currency.defaultRateToVND
        self.budget = budget
        self.startDate = startDate
        self.endDate = endDate
        self.participants = participants
        self.settlements = settlements
        self.isArchived = isArchived
        self.createdAt = createdAt
    }

    var currency: CurrencyCode {
        get { CurrencyCode(rawValue: currencyRaw) ?? .vnd }
        set { currencyRaw = newValue.rawValue }
    }

    var accentColor: Color {
        (TripAccentColor(rawValue: colorName) ?? .blue).color
    }

    var isGroupTrip: Bool {
        participants.count > 1
    }

    var startOfTripDay: Date {
        Calendar.current.startOfDay(for: startDate)
    }

    func hasNotStarted(asOf referenceDate: Date = Date()) -> Bool {
        startOfTripDay > Calendar.current.startOfDay(for: referenceDate)
    }

    func daysUntilStart(asOf referenceDate: Date = Date()) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: referenceDate)
        return max(0, calendar.dateComponents([.day], from: today, to: startOfTripDay).day ?? 0)
    }

    func canAddExpenses(asOf referenceDate: Date = Date()) -> Bool {
        !isArchived && !hasNotStarted(asOf: referenceDate)
    }

    var totalSpent: Double {
        expenses.reduce(0) { $0 + $1.amount }
    }

    var totalSpentVND: Double {
        totalSpent * exchangeRateToVND
    }

    var sortedExpenses: [Expense] {
        expenses.sorted { lhs, rhs in
            if lhs.date != rhs.date {
                return lhs.date > rhs.date
            }
            return lhs.createdAt > rhs.createdAt
        }
    }

    var activeDayCount: Int {
        let calendar = Calendar.current
        let uniqueDays = Set(expenses.map { calendar.startOfDay(for: $0.date) })
        return max(1, uniqueDays.count)
    }

    var dailyAverage: Double {
        guard !expenses.isEmpty else { return 0 }
        return totalSpent / Double(activeDayCount)
    }

    var budgetProgress: Double? {
        guard budget > 0 else { return nil }
        return totalSpent / budget
    }

    var remainingBudget: Double? {
        guard budget > 0 else { return nil }
        return budget - totalSpent
    }
}
