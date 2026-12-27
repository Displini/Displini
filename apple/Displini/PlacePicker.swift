import DispliniKit
import MapKit
import SwiftUI

/// Where a task is, in the task editor.
struct PlaceSection: View {
    @Binding var place: TaskPlace?

    var body: some View {
        Section {
            NavigationLink {
                PlaceSearch(selection: $place)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    if let place {
                        FieldLabel("\(place.name)", symbol: "mappin.and.ellipse")
                        if !place.address.isEmpty {
                            Text(place.address).font(.footnote).foregroundStyle(Color.muted)
                        }
                    } else {
                        FieldLabel("Add Location", symbol: "mappin.and.ellipse")
                    }
                }
            }
            .accessibilityIdentifier("location")
            if let place {
                if let latitude = place.latitude, let longitude = place.longitude {
                    PlaceMap(name: place.name, center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
                        // Otherwise the map stays at the place that was picked before.
                        .id(place)
                }
                Button("Remove Location", systemImage: "minus.circle") {
                    Haptics.play(.selection)
                    withAnimation(.move) { self.place = nil }
                }
                .tint(.primary)
            }
        } header: {
            Text("Location")
        }
    }
}

/// A small map to recognize the place by. It doesn't move, so it never holds up scrolling.
private struct PlaceMap: View {
    let name: String
    let center: CLLocationCoordinate2D

    var body: some View {
        Map(
            initialPosition: .region(MKCoordinateRegion(center: center, latitudinalMeters: 800, longitudinalMeters: 800)),
            interactionModes: []
        ) {
            Marker(name, coordinate: center).tint(Color.brand)
        }
        .frame(height: 140)
        .allowsHitTesting(false)
        .listRowInsets(EdgeInsets())
        .accessibilityHidden(true)
    }
}

/// Finds a place in Apple Maps, or takes the typed words as they are.
private struct PlaceSearch: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: TaskPlace?
    @State private var finder = PlaceFinder()
    @State private var search = ""
    @State private var isPicking = false
    @FocusState private var isFocused: Bool

    var body: some View {
        CardForm {
            Section {
                PromptField("Name or address", text: $search)
                    .autocorrectionDisabled()
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit(useTyped)
                    .accessibilityIdentifier("placeSearch")
            } footer: {
                Text("What you type is looked up in Apple Maps.")
            }
            if !search.isBlank {
                Section {
                    Button(action: useTyped) {
                        FieldLabel("Use \u{201C}\(search)\u{201D}", symbol: "text.cursor")
                    }
                    ForEach(finder.results, id: \.self) { result in
                        Button { pick(result) } label: { row(result) }
                    }
                }
                .tint(.primary)
                .disabled(isPicking)
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Location")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear { isFocused = true }
        .onChange(of: search) { finder.look(for: search) }
    }

    private func row(_ result: MKLocalSearchCompletion) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(result.title)
            if !result.subtitle.isEmpty {
                Text(result.subtitle).font(.footnote).foregroundStyle(Color.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func useTyped() {
        guard let typed = TaskPlace(name: search) else { return }
        use(typed)
    }

    private func pick(_ result: MKLocalSearchCompletion) {
        guard !isPicking else { return }
        isPicking = true
        Task {
            let place = await PlaceFinder.place(for: result)
            isPicking = false
            if let place { use(place) }
        }
    }

    private func use(_ place: TaskPlace) {
        Haptics.play(.selection)
        selection = place
        dismiss()
    }
}

/// Suggests places while someone types. It doesn't know or ask where the person is.
@MainActor
@Observable
private final class PlaceFinder: NSObject, MKLocalSearchCompleterDelegate {
    private(set) var results: [MKLocalSearchCompletion] = []
    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.resultTypes = [.address, .pointOfInterest]
        completer.delegate = self
    }

    func look(for text: String) {
        if text.isBlank {
            completer.cancel()
            results = []
        } else {
            completer.queryFragment = text
        }
    }

    // MapKit calls these on the main thread.
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated { results = self.completer.results }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        // Without a connection, the typed words can still be used.
        MainActor.assumeIsolated { results = [] }
    }

    /// Looks up where it is. Without a connection, the name and address still count.
    static func place(for result: MKLocalSearchCompletion) async -> TaskPlace? {
        let (title, subtitle) = (result.title, result.subtitle)
        let search = MKLocalSearch(request: MKLocalSearch.Request(completion: result))
        let position: (latitude: Double, longitude: Double)? = await withCheckedContinuation { continuation in
            search.start { response, _ in
                let coordinate = response?.mapItems.first?.placemark.coordinate
                continuation.resume(returning: coordinate.map { ($0.latitude, $0.longitude) })
            }
        }
        return TaskPlace(
            name: title, address: subtitle, latitude: position?.latitude, longitude: position?.longitude
        )
    }
}
