import Foundation
import SwiftData
import SwiftUI

struct MainTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Trip.createdAt, order: .reverse) private var trips: [Trip]

    @AppStorage("activeTripID") private var activeTripIDString: String = ""
    @State private var selectedTab: Int = 0
    @State private var showTripListSheet = false
    @State private var showTripEditorSheet = false
    @State private var showCreateNewTripSheet = false

    private var activeTrip: Trip? {
        if let uuid = UUID(uuidString: activeTripIDString),
           let matched = trips.first(where: { $0.id == uuid }) {
            return matched
        }
        return trips.first(where: { !$0.isArchived }) ?? trips.first
    }

    var body: some View {
        Group {
            if let trip = activeTrip {
                TabView(selection: $selectedTab) {
                    QuickEntryView(
                        trip: trip,
                        onOpenTrips: { showTripListSheet = true },
                        onOpenTripSettings: { showTripEditorSheet = true },
                        onCreateNewTrip: { showCreateNewTripSheet = true },
                        onSwitchToSummary: { selectedTab = 2 }
                    )
                    .tag(0)
                    .tabItem {
                        Label("Chi nhanh", systemImage: "bolt.fill")
                    }

                    ExpenseHistoryView(
                        trip: trip,
                        onOpenTrips: { showTripListSheet = true },
                        onSwitchToQuickEntry: { selectedTab = 0 }
                    )
                    .tag(1)
                    .tabItem {
                        Label("Lịch sử", systemImage: "list.bullet.rectangle.portrait")
                    }

                    TripSummaryView(
                        trip: trip,
                        onOpenTrips: { showTripListSheet = true },
                        onOpenTripSettings: { showTripEditorSheet = true },
                        onSwitchToQuickEntry: { selectedTab = 0 },
                        onCreateNewTrip: { showCreateNewTripSheet = true }
                    )
                    .tag(2)
                    .tabItem {
                        Label("Tổng quan", systemImage: "chart.pie.fill")
                    }
                }
                .tint(trip.accentColor)
                .sheet(isPresented: $showTripListSheet) {
                    TripListSheet(activeTripIDString: $activeTripIDString)
                }
                .sheet(isPresented: $showTripEditorSheet) {
                    TripEditorSheet(tripToEdit: trip)
                }
                .sheet(isPresented: $showCreateNewTripSheet) {
                    TripEditorSheet(tripToEdit: nil) { createdTrip in
                        activeTripIDString = createdTrip.id.uuidString
                        selectedTab = 0
                    }
                }
            } else {
                ProgressView("Đang khởi tạo sổ chi...")
            }
        }
        .onAppear {
            bootstrapInitialTripIfNeeded()
        }
    }

    private func bootstrapInitialTripIfNeeded() {
        if trips.isEmpty {
            let initial = SampleDataFactory.ensureInitialTrip(in: modelContext)
            activeTripIDString = initial.id.uuidString
        } else if activeTripIDString.isEmpty || activeTrip == nil {
            if let firstActive = trips.first(where: { !$0.isArchived }) ?? trips.first {
                activeTripIDString = firstActive.id.uuidString
            }
        }
    }
}
