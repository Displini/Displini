import DispliniKit
import SwiftData
import SwiftUI

/// Everything Displini tracks besides tasks.
enum Feature: String, CaseIterable, Identifiable {
    case work, school, cycle, medication, water, food, sport, steps, sleep, journal

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .work: "Work"
        case .school: "School"
        case .cycle: "Menstrual Cycle"
        case .medication: "Medication"
        case .water: "Water"
        case .food: "Food"
        case .sport: "Sport"
        case .steps: "Steps"
        case .sleep: "Sleep"
        case .journal: "Journal"
        }
    }

    var symbol: String {
        switch self {
        case .work: "briefcase.fill"
        case .school: "graduationcap.fill"
        case .cycle: "heart.fill"
        case .medication: "pills.fill"
        case .water: "drop.fill"
        case .food: "fork.knife"
        case .sport: "dumbbell.fill"
        case .steps: "figure.walk"
        case .sleep: "moon.fill"
        case .journal: "book.fill"
        }
    }

    /// Carried over from the web app's design system.
    var colorHex: String {
        switch self {
        case .work: "00FF99"
        case .school: "FFD400"
        case .cycle: "FF3B5F"
        case .medication: "00CC7A"
        case .water: "3FD2FF"
        case .food: "F59E0B"
        case .sport: "FF7A1D"
        case .steps: "8B5CF6"
        case .sleep: "4B1DDB"
        case .journal: "C69C6D"
        }
    }

    var color: Color { Color(hex: colorHex) }

    static var groups: [(title: LocalizedStringKey, features: [Feature])] {
        [
            ("Productivity", [.work, .school]),
            ("Health & Wellness", [.cycle, .medication]),
            ("Food & Hydration", [.water, .food]),
            ("Sport", [.sport, .steps]),
            ("Rest & Reflect", [.sleep, .journal]),
        ]
    }
}

/// The menu with every tracker, statistics and settings.
struct FeaturesView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var habits: [Habit]
    @State private var newHabit: HabitRequest?

    var body: some View {
        NavigationStack {
            CardList {
                Section {
                    NavigationLink { SearchView(onClose: { dismiss() }).closesOnMac(dismiss) } label: {
                        Label { Text("Search") } icon: { FeatureIcon(symbol: "magnifyingglass") }
                    }
                    .accessibilityIdentifier("searchLink")
                }
                .tint(.primary)
                Section("Habits") {
                    NavigationLink { HabitsView().closesOnMac(dismiss) } label: {
                        HStack {
                            Label { Text("Your Habits") } icon: { FeatureIcon(symbol: "flame.fill") }
                            Spacer()
                            if !habits.isEmpty { Text(habits.count.formatted()).foregroundStyle(Color.muted) }
                        }
                    }
                    .accessibilityIdentifier("feature-habits")
                    Button { newHabit = .new(nil) } label: {
                        Label { Text("New Habit") } icon: { FeatureIcon(symbol: "plus") }
                    }
                    .accessibilityIdentifier("newHabit")
                }
                .tint(.primary)
                ForEach(Feature.groups, id: \.features) { group in
                    Section(group.title) {
                        ForEach(group.features) { feature in
                            NavigationLink(value: feature) {
                                Label {
                                    Text(feature.title)
                                } icon: {
                                    FeatureIcon(symbol: feature.symbol)
                                }
                            }
                            .accessibilityIdentifier("feature-\(feature.rawValue)")
                        }
                    }
                }
                Section {
                    NavigationLink { MailView().closesOnMac(dismiss) } label: {
                        Label { Text("Events from Email") } icon: { FeatureIcon(symbol: "envelope") }
                    }
                    NavigationLink { StatisticsView().closesOnMac(dismiss) } label: {
                        Label { Text("Statistics") } icon: { FeatureIcon(symbol: "chart.bar") }
                    }
                    NavigationLink { SettingsView().closesOnMac(dismiss) } label: {
                        Label { Text("Settings") } icon: { FeatureIcon(symbol: "gearshape") }
                    }
                }
                .tint(.primary)
            }
            .pageLook()
            .sheet(item: $newHabit) { HabitEditor(request: $0) }
            .navigationTitle("Features")
            .navigationDestination(for: Feature.self) { FeatureScreen(feature: $0).closesOnMac(dismiss) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .offersUndo()
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }
}

struct FeatureIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.subheadline)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(.primary)
            .frame(width: 32, height: 32)
            .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color("Track")) }
    }
}

struct FeatureScreen: View {
    let feature: Feature

    var body: some View {
        Group {
            switch feature {
            case .work: WorkView()
            case .school: SchoolView()
            case .cycle: CycleView()
            case .medication: MedicationView()
            case .water: WaterView()
            case .food: FoodView()
            case .sport: SportView()
            case .steps: StepsView()
            case .sleep: SleepView()
            case .journal: JournalView()
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle(feature.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// A tracker opened by itself, such as from the timeline.
struct FeatureSheet: View {
    @Environment(\.dismiss) private var dismiss
    let feature: Feature

    var body: some View {
        NavigationStack {
            FeatureScreen(feature: feature)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
        }
        .offersUndo()
        #if os(macOS)
        .frame(width: 480, height: 560)
        #endif
    }
}

private extension View {
    /// A sheet on a Mac can't be swiped away, so each page in it needs its own way out.
    @ViewBuilder
    func closesOnMac(_ dismiss: DismissAction) -> some View {
        #if os(macOS)
        toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
        #else
        self
        #endif
    }
}

extension View {
    /// Adds the button that opens the features menu.
    func featuresMenu() -> some View { modifier(FeaturesMenu()) }
}

private struct FeaturesMenu: ViewModifier {
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .navigation) { FeaturesButton(isPresented: $isPresented).tint(.primary) }
            }
            .sheet(isPresented: $isPresented) { FeaturesView() }
    }
}

/// Opens the features menu. The view around it shows the menu, because a toolbar can't.
struct FeaturesButton: View {
    @Binding var isPresented: Bool

    var body: some View {
        Button("Features", systemImage: "line.3.horizontal") {
            Haptics.play(.tap)
            isPresented = true
        }
        .accessibilityIdentifier("featuresButton")
    }
}
