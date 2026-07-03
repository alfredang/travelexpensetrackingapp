import SwiftUI
import SwiftData
import MapKit

/// Edit sheet for one itinerary stop — fix typos, retime it, or change the place.
struct ItineraryEditView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var item: ItineraryItem

    @State private var search = LocationSearchModel()

    var body: some View {
        NavigationStack {
            Form {
                Section("Stop") {
                    TextField("Title", text: $item.title)
                    DatePicker("When", selection: $item.date)
                }

                Section("Place (Apple Maps)") {
                    TextField("Search for a place…", text: $search.query)
                    ForEach(search.results, id: \.self) { completion in
                        Button {
                            Task {
                                let place = await search.resolve(completion)
                                item.locationName = place.name
                                item.latitude = place.latitude
                                item.longitude = place.longitude
                                search.query = ""
                            }
                        } label: {
                            VStack(alignment: .leading) {
                                Text(completion.title)
                                Text(completion.subtitle)
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if item.hasLocation {
                        Button {
                            AppleMaps.open(name: item.locationName,
                                           latitude: item.latitude,
                                           longitude: item.longitude)
                        } label: {
                            Label(item.locationName, systemImage: "map.fill")
                        }
                        Button("Remove location", role: .destructive) {
                            item.locationName = ""
                            item.latitude = nil
                            item.longitude = nil
                        }
                    }
                }

                Section("Notes") {
                    TextField("Notes (optional)", text: $item.notes, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle("Edit Stop")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        try? item.modelContext?.save()
                        if let ctx = item.modelContext { CloudBackup.backup(ctx) }
                        dismiss()
                    }
                }
            }
        }
    }
}
