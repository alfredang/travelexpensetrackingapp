import SwiftUI
import SwiftData
import MapKit

/// Trip itinerary: planned stops on an Apple Maps (MapKit) map, grouped by day, with
/// one-tap Apple Maps directions for each stop.
struct ItineraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ItineraryItem.date) private var items: [ItineraryItem]

    @State private var showAddSheet = false
    @State private var editingItem: ItineraryItem?

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView {
                        Label("Plan your trip", systemImage: "map")
                    } description: {
                        Text("Add stops with places from Apple Maps and see them on the map and day by day.")
                    } actions: {
                        Button("Add a stop") { showAddSheet = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    itineraryList
                }
            }
            .navigationTitle("Itinerary")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAddSheet = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add itinerary stop")
                }
            }
            .sheet(isPresented: $showAddSheet) {
                AddItineraryItemView()
            }
            .sheet(item: $editingItem) { item in
                ItineraryEditView(item: item)
            }
            .task {
                // Verification hook: `simctl launch … -demoItinerary` seeds two mapped stops.
                if ProcessInfo.processInfo.arguments.contains("-demoItinerary"), items.isEmpty {
                    let cal = Calendar.current
                    let morning = cal.date(bySettingHour: 10, minute: 0, second: 0, of: .now) ?? .now
                    modelContext.insert(ItineraryItem(title: "Tokyo Tower",
                                                      date: morning,
                                                      notes: "Buy observation deck tickets",
                                                      locationName: "Tokyo Tower",
                                                      latitude: 35.6586, longitude: 139.7454))
                    let tomorrow = cal.date(byAdding: .day, value: 1, to: morning) ?? .now
                    modelContext.insert(ItineraryItem(title: "teamLab Planets",
                                                      date: cal.date(bySettingHour: 14, minute: 0, second: 0, of: tomorrow) ?? tomorrow,
                                                      notes: "",
                                                      locationName: "teamLab Planets TOKYO",
                                                      latitude: 35.6490, longitude: 139.7890))
                    try? modelContext.save()
                }
            }
        }
    }

    private var itineraryList: some View {
        List {
            if !mappedItems.isEmpty {
                Section {
                    itineraryMap
                        .listRowInsets(EdgeInsets())
                }
            }
            ForEach(groupedByDay, id: \.day) { group in
                Section(sectionTitle(for: group.day)) {
                    ForEach(group.items) { item in
                        ItineraryRow(item: item) { editingItem = item }
                    }
                    .onDelete { offsets in
                        for i in offsets { modelContext.delete(group.items[i]) }
                        try? modelContext.save()
                        CloudBackup.backup(modelContext)
                    }
                }
            }
        }
    }

    private var itineraryMap: some View {
        Map(interactionModes: [.pan, .zoom]) {
            ForEach(mappedItems) { item in
                Marker(item.title,
                       coordinate: CLLocationCoordinate2D(latitude: item.latitude ?? 0,
                                                          longitude: item.longitude ?? 0))
                .tint(Theme.accent)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .including([.hotel, .restaurant, .museum, .nationalPark])))
        .frame(height: 230)
    }

    private var mappedItems: [ItineraryItem] {
        items.filter(\.hasCoordinate)
    }

    private var groupedByDay: [(day: Date, items: [ItineraryItem])] {
        let groups = Dictionary(grouping: items) { Calendar.current.startOfDay(for: $0.date) }
        return groups.keys.sorted().map { (day: $0, items: (groups[$0] ?? []).sorted { $0.date < $1.date }) }
    }

    private func sectionTitle(for day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInTomorrow(day) { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.wide).day().month())
    }
}

// MARK: - Row

private struct ItineraryRow: View {
    let item: ItineraryItem
    var onTap: () -> Void = {}

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onTap) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.date.formatted(date: .omitted, time: .shortened))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                Text(item.title)
                    .font(.body.weight(.medium))
                if item.hasLocation {
                    Label(item.locationName, systemImage: "mappin.and.ellipse")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if !item.notes.isEmpty {
                    Text(item.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            }
            .buttonStyle(.plain)
            Spacer()
            if item.hasLocation || item.hasCoordinate {
                Button {
                    AppleMaps.open(name: item.locationName.isEmpty ? item.title : item.locationName,
                                   latitude: item.latitude,
                                   longitude: item.longitude)
                } label: {
                    Image(systemName: "arrow.triangle.turn.up.right.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Directions in Apple Maps")
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: [Expense.self, ItineraryItem.self], inMemory: true)
}
