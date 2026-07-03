import SwiftUI
import SwiftData
import MapKit

/// Form to add one itinerary stop, with Apple Maps place autocomplete.
struct AddItineraryItemView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var date = Date()
    @State private var notes = ""
    @State private var locationName = ""
    @State private var latitude: Double?
    @State private var longitude: Double?

    @State private var search = LocationSearchModel()

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Stop") {
                    TextField("What are you doing? e.g. teamLab Planets", text: $title)
                    DatePicker("When", selection: $date)
                }

                Section("Place (Apple Maps)") {
                    TextField("Search for a place…", text: $search.query)
                    ForEach(search.results, id: \.self) { completion in
                        Button {
                            Task {
                                let place = await search.resolve(completion)
                                locationName = place.name
                                latitude = place.latitude
                                longitude = place.longitude
                                if title.isEmpty { title = place.name }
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
                    if !locationName.isEmpty {
                        Label(locationName, systemImage: "mappin.and.ellipse")
                            .foregroundStyle(Theme.accent)
                    }
                }

                Section("Notes") {
                    TextField("Notes (optional)", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .navigationTitle("Add Stop")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let item = ItineraryItem(title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                                                 date: date,
                                                 notes: notes,
                                                 locationName: locationName,
                                                 latitude: latitude,
                                                 longitude: longitude)
                        modelContext.insert(item)
                        try? modelContext.save()
                        CloudBackup.backup(modelContext)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }
}
