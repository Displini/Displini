import DispliniKit
import PhotosUI
import SwiftData
import SwiftUI
#if os(iOS)
import AVFoundation
#endif

/// Logs what is in a photo of a meal. The model only suggests: the person ticks what is right and sets the amounts.
struct FoodScanView: View {
    private enum Phase { case waiting, looking, done }

    private struct Row: Identifiable {
        let id = UUID()
        /// What the model called it, or empty.
        var seen = ""
        var food: FoodItem?
        var isOn = false
        var grams = 0

        init(seen: String = "", food: FoodItem?, isOn: Bool = false) {
            (self.seen, self.food, self.isOn) = (seen, food, isOn)
            grams = food?.portionGrams ?? 0
        }

        var calories: Int { Int((food?.per100.amount(grams: grams).calories ?? 0).rounded()) }
        var counts: Bool { isOn && food != nil && grams > 0 }
    }

    /// The row that gets another food, or a new one.
    private struct Change: Identifiable {
        let id = UUID()
        var row: UUID?
        var query = ""
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage(Setting.showsFood) private var showsFood = false
    @State private var phase = Phase.waiting
    @State private var photo: PhotoDraft?
    @State private var rows: [Row] = []
    @State private var extras: [Row] = []
    @State private var change: Change?
    @State private var picked: PhotosPickerItem?
    @State private var problem: LocalizedStringKey?
    /// Keeps the answer for an earlier photo from replacing that of a later one.
    @State private var work: Task<Void, Never>?
    #if os(iOS)
    @State private var showsCamera = false
    #endif
    /// Keeps the names and amounts below each other, next to the ticks.
    @ScaledMetric private var tickWidth = 24.0
    let kind: Meal.Kind
    let day: DayKey

    private var chosen: [Row] { (rows + extras).filter(\.counts) }

    var body: some View {
        NavigationStack {
            CardForm {
                photoSection
                if phase == .done { results }
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle("Scan Food")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add", action: save).disabled(chosen.isEmpty) }
            }
        }
        .sheet(item: $change) { change in
            FoodPicker(query: change.query) { use($0, in: change.row) }
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            start { try? await item.loadTransferable(type: Data.self) }
        }
        .onAppear {
            if FoodScanner.sample != nil, phase == .waiting { start { Data() } }
        }
        .onDisappear { work?.cancel() }
        #if os(macOS)
        .frame(width: 460, height: 600)
        #endif
    }

    private var photoSection: some View {
        // Made here, because the picker builds its label outside the main actor.
        let choose = FieldLabel("Choose Photo", symbol: "photo.on.rectangle")
        return Section {
            if let photo { PhotoThumbnail(photo: photo, side: 120).accessibilityLabel("Your photo") }
            if phase == .looking {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Looking at your photo").foregroundStyle(Color.muted)
                }
            } else {
                #if os(iOS)
                if UIImagePickerController.isSourceTypeAvailable(.camera) { cameraButton }
                #endif
                PhotosPicker(selection: $picked, matching: .images) { choose }
                .tint(.primary)
            }
        } footer: {
            if let problem {
                Text(problem)
            } else if phase == .waiting {
                Text("Your photo stays on your device and isn't kept.")
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        Section {
            ForEach($rows) { $row in rowView($row) }
            Button("Add Something Else", systemImage: "plus") { change = Change() }.tint(.primary)
        } header: {
            Text("What do you see?")
        } footer: {
            Text(rows.isEmpty
                ? "No food found. Add it yourself, or try another photo."
                : "These are guesses and can be wrong. Tick what is right, and check the amount.")
        }
        Section {
            ForEach($extras) { $row in rowView($row) }
        } header: {
            Text("Easy to miss")
        } footer: {
            Text("A photo doesn't show what your food was cooked in or dressed with.")
        }
        if !chosen.isEmpty {
            LabeledContent("Total", value: "\(chosen.reduce(0) { $0 + $1.calories }) kcal").font(.headline)
        }
    }

    @ViewBuilder
    private func rowView(_ row: Binding<Row>) -> some View {
        let value = row.wrappedValue
        HStack(spacing: 12) {
            if let food = value.food {
                Button {
                    Haptics.play(.selection)
                    withAnimation(.feedback) { row.wrappedValue.isOn.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: value.isOn ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(value.isOn ? Color.brandText : Color.muted)
                            .frame(width: tickWidth)
                            .accessibilityHidden(true)
                        names(food.name, seen: value.seen)
                        Spacer()
                        Text("\(value.calories) kcal").foregroundStyle(Color.muted).monospacedDigit()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(value.isOn ? .isSelected : [])
            } else {
                Color.clear.frame(width: tickWidth, height: 1).accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text(value.seen)
                    Text("Not in the list").font(.caption).foregroundStyle(Color.muted)
                }
                Spacer()
            }
            if !value.seen.isEmpty {
                Button("Choose another food for \(value.food?.name ?? value.seen)", systemImage: "pencil") {
                    change = Change(row: value.id, query: value.food == nil ? "" : value.seen)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(RoomyButtonStyle())
                .foregroundStyle(Color.muted)
            }
        }
        if value.isOn, let food = value.food {
            AmountField("Amount", value: row.grams, unit: food.isDrink ? "ml" : "g").padding(.leading, tickWidth + 12)
            PortionButtons(portion: food.portionGrams) { row.wrappedValue.grams = $0 }.padding(.leading, tickWidth + 12)
        }
    }

    private func names(_ name: String, seen: String) -> some View {
        VStack(alignment: .leading) {
            Text(name)
            if !seen.isEmpty, !isSame(name, seen) {
                Text("Seen as \(seen)").font(.caption).foregroundStyle(Color.muted)
            }
        }
    }

    /// "Banana" and "Bananas" are the same to a reader.
    private func isSame(_ name: String, _ seen: String) -> Bool {
        name.localizedCaseInsensitiveContains(seen) || seen.lowercased() == name.lowercased() + "s"
    }

    private func start(_ load: @escaping @MainActor () async -> Data?) {
        work?.cancel()
        problem = nil
        (photo, rows, extras) = (nil, [], [])
        phase = .looking
        work = Task {
            let data = await load()
            guard !Task.isCancelled else { return }
            guard let data else { return fail("That photo could not be read. Check your connection and try again.") }
            if !data.isEmpty { photo = PhotoDraft(data: data) }
            do {
                let seen: [String]
                if let sample = FoodScanner.sample { seen = sample } else {
                    switch OnDeviceModel().availability {
                    case .ready: seen = try await FoodScanner.names(in: data)
                    case .needsAppleIntelligence: return fail("Turn on Apple Intelligence in your device's settings to scan food.")
                    case .downloading: return fail("Apple Intelligence is still downloading. Try again later.")
                    case .unsupported: return fail("This device can't scan food.")
                    }
                }
                guard !Task.isCancelled else { return }
                show(seen)
            } catch {
                guard !Task.isCancelled else { return }
                fail("The photo could not be scanned. Try another one, or search the food instead.")
            }
        }
    }

    private func fail(_ message: LocalizedStringKey) {
        problem = message
        phase = .waiting
    }

    private func show(_ seen: [String]) {
        var known: Set<String> = []
        rows = seen.filter { !FoodGuess.isWater($0) }.compactMap { name in
            let food = FoodGuess.item(for: name)
            // Two names can be the same food, such as "fries" and "french fries".
            guard known.insert(food?.name ?? name.lowercased()).inserted else { return nil }
            return Row(seen: name.prefix(1).uppercased() + name.dropFirst(), food: food)
        }
        extras = FoodGuess.easyToMiss.filter { !known.contains($0.name) }.map { Row(food: $0) }
        phase = .done
    }

    private func use(_ food: FoodItem, in id: UUID?) {
        if let index = rows.firstIndex(where: { $0.id == id }) {
            (rows[index].food, rows[index].grams, rows[index].isOn) = (food, food.portionGrams, true)
        } else {
            rows.append(Row(food: food, isOn: true))
        }
    }

    private func save() {
        for row in chosen {
            guard let food = row.food else { continue }
            let meal = Meal(food, kind: kind, day: day)
            meal.setGrams(row.grams)
            context.insert(meal)
        }
        context.saveNow()
        showsFood = true
        Haptics.play(.success)
        dismiss()
    }

    #if os(iOS)
    private var cameraButton: some View {
        Button {
            Task {
                // The camera would open black without access.
                if await AVCaptureDevice.requestAccess(for: .video) {
                    showsCamera = true
                } else {
                    problem = "Displini can't use the camera. You can allow it in the Settings app."
                }
            }
        } label: {
            FieldLabel("Take Photo", symbol: "camera")
        }
        .tint(.primary)
        .fullScreenCover(isPresented: $showsCamera) {
            Camera { data in start { data } }.ignoresSafeArea()
        }
    }
    #endif
}

/// Picks one food or drink, from the person's own or from the list.
private struct FoodPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SavedFood.createdAt, order: .reverse) private var saved: [SavedFood]
    @State var query: String
    let onPick: (FoodItem) -> Void

    var body: some View {
        let found = FoodSearch.matches(query, in: saved.map(\.item) + FoodLibrary.foods + FoodLibrary.drinks) {
            "\($0.name) \($0.otherNames)"
        }
        NavigationStack {
            CardForm {
                Section { PromptField("Search a food or drink", text: $query).autocorrectionDisabled() }
                Section {
                    if found.isEmpty {
                        Text("Nothing found. Try another word, or close the scanner and add a new food.")
                            .foregroundStyle(Color.muted)
                    }
                    ForEach(Array(found.enumerated()), id: \.offset) { _, food in
                        Button {
                            Haptics.play(.selection)
                            onPick(food)
                            dismiss()
                        } label: {
                            Text(food.name).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle("Choose Food")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        #if os(macOS)
        .frame(width: 420, height: 520)
        #endif
    }
}
