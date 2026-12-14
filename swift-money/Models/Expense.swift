import Foundation
import SwiftData

@Model
final class Expense {
    var id: UUID
    var amount: Double
    var categoryRaw: String
    var note: String
    var date: Date
    var paidBy: String
    var splitAmong: [String]
    var createdAt: Date
    var trip: Trip?

    init(
        id: UUID = UUID(),
        amount: Double,
        category: ExpenseCategory = .food,
        note: String = "",
        date: Date = Date(),
        paidBy: String = "",
        splitAmong: [String] = [],
        createdAt: Date = Date(),
        trip: Trip? = nil
    ) {
        self.id = id
        self.amount = amount
        self.categoryRaw = category.rawValue
        self.note = note
        self.date = date
        self.paidBy = paidBy
        self.splitAmong = splitAmong
        self.createdAt = createdAt
        self.trip = trip
    }

    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var displayTitle: String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? category.title : trimmed
    }
}
