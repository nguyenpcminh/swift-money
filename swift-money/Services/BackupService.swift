import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

nonisolated struct BackupPayload: Codable, Sendable {
    var version: Int
    var exportedAt: Date
    var trips: [TripBackupDTO]

    init(version: Int = 1, exportedAt: Date = Date(), trips: [TripBackupDTO]) {
        self.version = version
        self.exportedAt = exportedAt
        self.trips = trips
    }

    var totalExpensesCount: Int {
        trips.reduce(0) { $0 + $1.expenses.count }
    }
}

nonisolated struct TripBackupDTO: Codable, Sendable {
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
    var settlements: [RecordedSettlement]?
    var isArchived: Bool
    var createdAt: Date
    var expenses: [ExpenseBackupDTO]
}

nonisolated struct ExpenseBackupDTO: Codable, Sendable {
    var id: UUID
    var amount: Double
    var categoryRaw: String
    var note: String
    var date: Date
    var paidBy: String
    var splitAmong: [String]
    var customSplits: [String: Double]?
    var createdAt: Date
}

nonisolated struct BackupDocument: FileDocument, Sendable {
    static var readableContentTypes: [UTType] { [.json] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let fileData = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = fileData
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

nonisolated enum RestoreMode: Sendable {
    case merge
    case replaceAll
}

nonisolated struct RestoreSummary: Sendable {
    let addedTrips: Int
    let addedExpenses: Int
    let totalTrips: Int
    let totalExpenses: Int
}

enum BackupService {
    static func defaultFilename(date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return "swift-money-backup-\(formatter.string(from: date))"
    }

    static func exportData(from context: ModelContext) throws -> Data {
        let descriptor = FetchDescriptor<Trip>(
            sortBy: [SortDescriptor(\Trip.createdAt, order: .forward)]
        )
        let trips = try context.fetch(descriptor)

        let tripDTOs: [TripBackupDTO] = trips.map { trip in
            let sortedExpenses = trip.expenses.sorted { $0.createdAt < $1.createdAt }
            let expenseDTOs = sortedExpenses.map { expense in
                ExpenseBackupDTO(
                    id: expense.id,
                    amount: expense.amount,
                    categoryRaw: expense.categoryRaw,
                    note: expense.note,
                    date: expense.date,
                    paidBy: expense.paidBy,
                    splitAmong: expense.splitAmong,
                    customSplits: expense.customSplits.isEmpty ? nil : expense.customSplits,
                    createdAt: expense.createdAt
                )
            }
            return TripBackupDTO(
                id: trip.id,
                name: trip.name,
                emoji: trip.emoji,
                colorName: trip.colorName,
                currencyRaw: trip.currencyRaw,
                exchangeRateToVND: trip.exchangeRateToVND,
                budget: trip.budget,
                startDate: trip.startDate,
                endDate: trip.endDate,
                participants: trip.participants,
                settlements: trip.settlements.isEmpty ? nil : trip.settlements,
                isArchived: trip.isArchived,
                createdAt: trip.createdAt,
                expenses: expenseDTOs
            )
        }

        let payload = BackupPayload(trips: tripDTOs)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    static func parseBackup(from url: URL) throws -> BackupPayload {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BackupPayload.self, from: data)
    }

    static func restore(
        _ payload: BackupPayload,
        mode: RestoreMode,
        in context: ModelContext
    ) throws -> RestoreSummary {
        switch mode {
        case .replaceAll:
            let existingTrips = try context.fetch(FetchDescriptor<Trip>())
            for trip in existingTrips {
                context.delete(trip)
            }
            let orphanExpenses = try context.fetch(FetchDescriptor<Expense>())
            for expense in orphanExpenses {
                context.delete(expense)
            }

            var addedExpenses = 0
            for dto in payload.trips {
                let trip = makeTrip(from: dto)
                context.insert(trip)

                for expDTO in dto.expenses {
                    let expense = makeExpense(from: expDTO, trip: trip)
                    context.insert(expense)
                    addedExpenses += 1
                }
            }

            try context.save()
            return RestoreSummary(
                addedTrips: payload.trips.count,
                addedExpenses: addedExpenses,
                totalTrips: payload.trips.count,
                totalExpenses: addedExpenses
            )

        case .merge:
            let existingTrips = try context.fetch(FetchDescriptor<Trip>())
            let existingExpenses = try context.fetch(FetchDescriptor<Expense>())

            var tripByID: [UUID: Trip] = Dictionary(uniqueKeysWithValues: existingTrips.map { ($0.id, $0) })
            var expenseIDs = Set(existingExpenses.map { $0.id })

            var addedTrips = 0
            var addedExpenses = 0

            for dto in payload.trips {
                let targetTrip: Trip
                if let existing = tripByID[dto.id] {
                    targetTrip = existing
                } else {
                    let newTrip = makeTrip(from: dto)
                    context.insert(newTrip)
                    tripByID[dto.id] = newTrip
                    targetTrip = newTrip
                    addedTrips += 1
                }

                for expDTO in dto.expenses {
                    guard !expenseIDs.contains(expDTO.id) else { continue }
                    let expense = makeExpense(from: expDTO, trip: targetTrip)
                    context.insert(expense)
                    expenseIDs.insert(expDTO.id)
                    addedExpenses += 1
                }
            }

            try context.save()
            let totalTrips = try context.fetch(FetchDescriptor<Trip>()).count
            let totalExpenses = try context.fetch(FetchDescriptor<Expense>()).count

            return RestoreSummary(
                addedTrips: addedTrips,
                addedExpenses: addedExpenses,
                totalTrips: totalTrips,
                totalExpenses: totalExpenses
            )
        }
    }

    private static func makeTrip(from dto: TripBackupDTO) -> Trip {
        let currency = CurrencyCode(rawValue: dto.currencyRaw) ?? .vnd
        return Trip(
            id: dto.id,
            name: dto.name,
            emoji: dto.emoji,
            colorName: dto.colorName,
            currency: currency,
            exchangeRateToVND: dto.exchangeRateToVND,
            budget: dto.budget,
            startDate: dto.startDate,
            endDate: dto.endDate,
            participants: dto.participants,
            settlements: dto.settlements ?? [],
            isArchived: dto.isArchived,
            createdAt: dto.createdAt
        )
    }

    private static func makeExpense(from dto: ExpenseBackupDTO, trip: Trip) -> Expense {
        let category = ExpenseCategory(rawValue: dto.categoryRaw) ?? .other
        return Expense(
            id: dto.id,
            amount: dto.amount,
            category: category,
            note: dto.note,
            date: dto.date,
            paidBy: dto.paidBy,
            splitAmong: dto.splitAmong,
            customSplits: dto.customSplits ?? [:],
            createdAt: dto.createdAt,
            trip: trip
        )
    }
}
