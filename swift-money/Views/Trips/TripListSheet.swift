import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct TripListSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \Trip.createdAt, order: .reverse) private var trips: [Trip]

    @Binding var activeTripIDString: String

    @AppStorage("lastBackupTimestamp") private var lastBackupTimestamp: Double = 0

    @State private var showCreateTrip = false
    @State private var editingTrip: Trip?

    @State private var exportDocument: BackupDocument?
    @State private var showFileExporter = false
    @State private var showFileImporter = false
    @State private var pendingRestorePayload: BackupPayload?
    @State private var showRestoreModeDialog = false
    @State private var statusAlertTitle = ""
    @State private var statusAlertMessage = ""
    @State private var showStatusAlert = false

    private var activeTrips: [Trip] {
        trips.filter { !$0.isArchived }
    }

    private var archivedTrips: [Trip] {
        trips.filter { $0.isArchived }
    }

    var body: some View {
        NavigationStack {
            List {
                if !activeTrips.isEmpty {
                    Section("Đang hoạt động") {
                        ForEach(activeTrips) { trip in
                            tripRow(trip)
                        }
                    }
                }

                if !archivedTrips.isEmpty {
                    Section("Đã kết thúc") {
                        ForEach(archivedTrips) { trip in
                            tripRow(trip)
                        }
                    }
                }

                Section {
                    Button {
                        let sample = SampleDataFactory.createSampleDalatTrip(in: modelContext)
                        activeTripIDString = sample.id.uuidString
                        dismiss()
                    } label: {
                        Label("Tạo chuyến đi mẫu (Đà Lạt 3N2Đ)", systemImage: "wand.and.stars")
                            .font(.subheadline.weight(.medium))
                    }
                } footer: {
                    Text("Tạo nhanh dữ liệu mẫu 3 ngày & 3 thành viên để thử biểu đồ và chia tiền nhóm.")
                }

                Section {
                    Button {
                        startBackupExport()
                    } label: {
                        Label("Sao lưu ra file JSON", systemImage: "icloud.and.arrow.up")
                            .font(.subheadline.weight(.medium))
                    }

                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Khôi phục từ file JSON", systemImage: "arrow.down.doc")
                            .font(.subheadline.weight(.medium))
                    }
                } header: {
                    Text("Sao lưu & Khôi phục (iCloud Drive / Files)")
                } footer: {
                    if lastBackupTimestamp > 0 {
                        let date = Date(timeIntervalSince1970: lastBackupTimestamp)
                        Text("Sao lưu gần nhất: \(date.formatted(date: .abbreviated, time: .shortened))")
                    } else {
                        Text("Lưu file JSON vào iCloud Drive hoặc Files để sao lưu an toàn khi đổi máy.")
                    }
                }
            }
            .insetGroupedListStyleIfAvailable()
            .navigationTitle("Chuyến đi & Sổ chi")
            .inlineNavigationTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        showCreateTrip = true
                    } label: {
                        Label("Tạo mới", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showCreateTrip) {
                TripEditorSheet(tripToEdit: nil) { createdTrip in
                    activeTripIDString = createdTrip.id.uuidString
                    dismiss()
                }
            }
            .sheet(item: $editingTrip) { trip in
                TripEditorSheet(tripToEdit: trip)
            }
            .fileExporter(
                isPresented: $showFileExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: BackupService.defaultFilename()
            ) { result in
                handleExportResult(result)
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImportResult(result)
            }
            .confirmationDialog(
                "Khôi phục dữ liệu?",
                isPresented: $showRestoreModeDialog,
                titleVisibility: .visible
            ) {
                Button("Gộp thêm (giữ dữ liệu hiện có)") {
                    performRestore(mode: .merge)
                }
                Button("Thay thế toàn bộ dữ liệu hiện tại", role: .destructive) {
                    performRestore(mode: .replaceAll)
                }
                Button("Huỷ", role: .cancel) {
                    pendingRestorePayload = nil
                }
            } message: {
                if let payload = pendingRestorePayload {
                    Text("File sao lưu có \(payload.trips.count) chuyến đi và \(payload.totalExpensesCount) khoản chi.")
                }
            }
            .alert(statusAlertTitle, isPresented: $showStatusAlert) {
                Button("Đóng", role: .cancel) {}
            } message: {
                Text(statusAlertMessage)
            }
        }
    }

    private func tripRow(_ trip: Trip) -> some View {
        let isCurrent = trip.id.uuidString == activeTripIDString

        return Button {
            activeTripIDString = trip.id.uuidString
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Text(trip.emoji)
                    .font(.title2)
                    .frame(width: 40, height: 40)
                    .background(trip.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(trip.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        if trip.isGroupTrip {
                            Text("\(trip.participants.count) người")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(trip.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(trip.accentColor.opacity(0.12), in: Capsule())
                        }
                        if trip.isArchived {
                            Text("Đã kết thúc")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(AppTheme.tertiaryBackground, in: Capsule())
                        } else if trip.hasNotStarted() {
                            Text("Sắp tới")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        }
                    }

                    Text("\(trip.expenses.count) khoản · \(trip.currency.format(trip.totalSpent))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if isCurrent {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(trip.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                deleteTrip(trip)
            } label: {
                Label("Xoá", systemImage: "trash")
            }

            Button {
                toggleArchive(trip)
            } label: {
                Label(
                    trip.isArchived ? "Mở lại" : "Kết thúc",
                    systemImage: trip.isArchived ? "arrow.uturn.backward" : "flag.checkered"
                )
            }
            .tint(.orange)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                editingTrip = trip
            } label: {
                Label("Sửa", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }

    private func toggleArchive(_ trip: Trip) {
        trip.isArchived.toggle()
        if trip.isArchived && trip.endDate == nil {
            trip.endDate = Date()
        }
        try? modelContext.save()

        if trip.isArchived && trip.id.uuidString == activeTripIDString {
            if let next = trips.first(where: { !$0.isArchived && $0.id != trip.id }) {
                activeTripIDString = next.id.uuidString
            }
        }
    }

    private func deleteTrip(_ trip: Trip) {
        let deletedID = trip.id
        modelContext.delete(trip)
        try? modelContext.save()

        if deletedID.uuidString == activeTripIDString {
            let remaining = trips.filter { $0.id != deletedID && !$0.isArchived }
            if let next = remaining.first {
                activeTripIDString = next.id.uuidString
            } else {
                let fresh = SampleDataFactory.ensureInitialTrip(in: modelContext)
                activeTripIDString = fresh.id.uuidString
            }
        }
    }

    // MARK: - Backup & Restore

    private func startBackupExport() {
        do {
            let data = try BackupService.exportData(from: modelContext)
            exportDocument = BackupDocument(data: data)
            showFileExporter = true
        } catch {
            presentAlert(
                title: "Không thể tạo file sao lưu",
                message: error.localizedDescription
            )
        }
    }

    private func handleExportResult(_ result: Result<URL, Error>) {
        exportDocument = nil
        switch result {
        case .success:
            lastBackupTimestamp = Date().timeIntervalSince1970
            presentAlert(
                title: "Đã sao lưu thành công",
                message: "Dữ liệu \(trips.count) chuyến đi đã được lưu thành file JSON."
            )
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain && nsError.code == CocoaError.userCancelled.rawValue {
                return
            }
            presentAlert(
                title: "Sao lưu thất bại",
                message: error.localizedDescription
            )
        }
    }

    private func handleImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let payload = try BackupService.parseBackup(from: url)
                pendingRestorePayload = payload
                showRestoreModeDialog = true
            } catch {
                presentAlert(
                    title: "File sao lưu không hợp lệ",
                    message: "Không thể đọc file JSON này (\(error.localizedDescription))."
                )
            }
        case .failure(let error):
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain && nsError.code == CocoaError.userCancelled.rawValue {
                return
            }
            presentAlert(
                title: "Không thể mở file",
                message: error.localizedDescription
            )
        }
    }

    private func performRestore(mode: RestoreMode) {
        guard let payload = pendingRestorePayload else { return }
        pendingRestorePayload = nil

        do {
            let summary = try BackupService.restore(payload, mode: mode, in: modelContext)
            syncActiveTripAfterRestore()

            switch mode {
            case .merge:
                presentAlert(
                    title: "Đã gộp dữ liệu",
                    message: "Đã thêm \(summary.addedTrips) chuyến đi và \(summary.addedExpenses) khoản chi mới. Hiện có \(summary.totalTrips) chuyến đi."
                )
            case .replaceAll:
                presentAlert(
                    title: "Đã khôi phục thành công",
                    message: "Đã khôi phục \(summary.totalTrips) chuyến đi và \(summary.totalExpenses) khoản chi."
                )
            }
        } catch {
            presentAlert(
                title: "Khôi phục thất bại",
                message: error.localizedDescription
            )
        }
    }

    private func syncActiveTripAfterRestore() {
        let descriptor = FetchDescriptor<Trip>(
            sortBy: [SortDescriptor(\Trip.createdAt, order: .reverse)]
        )
        let fetched = (try? modelContext.fetch(descriptor)) ?? []

        if let currentUUID = UUID(uuidString: activeTripIDString),
           fetched.contains(where: { $0.id == currentUUID }) {
            return
        }

        if let next = fetched.first(where: { !$0.isArchived }) ?? fetched.first {
            activeTripIDString = next.id.uuidString
        } else {
            let fresh = SampleDataFactory.ensureInitialTrip(in: modelContext)
            activeTripIDString = fresh.id.uuidString
        }
    }

    private func presentAlert(title: String, message: String) {
        statusAlertTitle = title
        statusAlertMessage = message
        showStatusAlert = true
    }
}
