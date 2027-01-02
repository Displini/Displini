import DispliniKit
import SwiftData
import SwiftUI

// Form fields that the task editor and the trackers share.

/// The icon of something, which opens all emojis.
struct EmojiPicker: View {
    var title: LocalizedStringKey = "Icon"
    /// The ones that fit best, shown first.
    let choices: [String]
    @Binding var selection: String

    var body: some View {
        NavigationLink {
            EmojiLibrary(suggestions: choices, selection: $selection)
        } label: {
            LabeledContent(title) { Text(selection).font(.title3) }
        }
        .accessibilityIdentifier("icon")
    }
}

/// The icons that are used most, for a form that opens them on request.
struct EmojiGrid: View {
    let choices: [String]
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 4) {
            // Keeps an icon that is not in the list, so opening an editor never changes it.
            ForEach(choices.contains(selection) ? choices : [selection] + choices, id: \.self) { emoji in
                Button {
                    Haptics.play(.selection)
                    selection = emoji
                } label: {
                    Text(emoji)
                        .font(.title2)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(emoji == selection ? Color("Track") : .clear, in: .rect(cornerRadius: 8))
                        .contentShape(.rect)
                }
                .buttonStyle(.press)
                .accessibilityAddTraits(emoji == selection ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// The icon in front of a name, which opens the icons and colors.
struct LookButton: View {
    let emoji: String
    let colorHex: String
    @Binding var isOpen: Bool
    /// The icons need the room that the keyboard takes.
    let closeKeyboard: () -> Void

    var body: some View {
        Button {
            Haptics.play(.selection)
            if !isOpen { closeKeyboard() }
            withAnimation(.feedback) { isOpen.toggle() }
        } label: {
            EmojiBadge(emoji: emoji, color: Color(hex: colorHex))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .imageScale(.small)
                        .dynamicTypeSize(.large)
                        .foregroundStyle(.primary)
                        .frame(width: 20, height: 20)
                        .background(Color("Card"), in: .circle)
                        .overlay { Circle().strokeBorder(Color("Track")) }
                        .offset(x: 4, y: 4)
                }
                .contentShape(.circle)
        }
        .buttonStyle(.press)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityLabel("Icon and color")
        .accessibilityValue(emoji)
        .accessibilityIdentifier("iconAndColor")
    }
}

/// The icon and the name of something, at the top of its form. The icon opens more icons and the colors.
struct LookRows: View {
    let prompt: LocalizedStringKey
    /// The icons that fit best.
    let emojis: [String]
    @Binding var name: String
    @Binding var emoji: String
    @Binding var colorHex: String
    /// For the tests.
    let id: String
    let focus: FocusState<Bool>.Binding
    @State private var isOpen = false

    var body: some View {
        HStack(spacing: 12) {
            LookButton(emoji: emoji, colorHex: colorHex, isOpen: $isOpen) { focus.wrappedValue = false }
            TextField("Name", text: $name, prompt: Text(prompt).foregroundStyle(Color.muted))
                .labelsHidden()
                .textFieldStyle(.plain)
                .font(.title3.weight(.semibold))
                .minimumScaleFactor(0.5)
                .focused(focus)
                .submitLabel(.done)
                .accessibilityLabel("Name")
                .accessibilityIdentifier(id)
        }
        .padding(.vertical, 4)
        if isOpen {
            EmojiGrid(choices: emojis, selection: $emoji)
            NavigationLink("All emojis") { EmojiLibrary(suggestions: emojis, selection: $emoji) }
            PalettePicker("Color", selection: $colorHex)
        }
    }
}

/// A field that searches, above what it searches in.
struct SearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    /// For the tests.
    let id: String
    let focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.muted).accessibilityHidden(true)
            PromptField(prompt, text: $text)
                .focused(focus)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textFieldStyle(.plain)
                .accessibilityIdentifier(id)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") {
                    text = ""
                    focus.wrappedValue = true
                }
                .labelStyle(.iconOnly)
                .buttonStyle(RoomyButtonStyle())
                .foregroundStyle(Color.muted)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background { SoftSurface(shape: .capsule) }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

/// The name of a day or month, with an arrow to the one before and the one after it.
struct PageStepper: View {
    let title: String
    let previous: LocalizedStringKey
    let next: LocalizedStringKey
    /// Whether there is anything after this one.
    var hasNext = true
    /// Gets -1 or 1.
    let onTurn: (Int) -> Void

    var body: some View {
        HStack {
            button(previous, symbol: "chevron.left", by: -1)
            Spacer()
            Text(title).font(.headline)
            Spacer()
            button(next, symbol: "chevron.right", by: 1).disabled(!hasNext)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(RoomyButtonStyle())
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    private func button(_ title: LocalizedStringKey, symbol: String, by change: Int) -> some View {
        Button(title, systemImage: symbol) {
            Haptics.play(.selection)
            onTurn(change)
        }
    }
}

/// The name of a field, with its symbol in a column of its own so that all names line up.
struct FieldLabel: View {
    private let title: LocalizedStringKey
    private let symbol: String
    private let detail: String
    @ScaledMetric private var symbolWidth = 24.0

    /// `detail` is a smaller line below the name.
    init(_ title: LocalizedStringKey, symbol: String, detail: String = "") {
        self.title = title
        self.symbol = symbol
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(Color.muted)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(Color.muted) }
            }
        }
    }
}

/// The usual lengths as buttons, and the others in a menu.
struct DurationPicker: View {
    private static let usual = [15, 30, 45, 60]

    let choices: [Int]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Self.usual, id: \.self) { minutes in
                Button {
                    Haptics.play(.selection)
                    selection = minutes
                } label: {
                    chip(Text(TimeText.duration(minutes)), isOn: selection == minutes)
                }
                .buttonStyle(.press)
                .accessibilityAddTraits(selection == minutes ? .isSelected : [])
            }
            Menu {
                Picker("Length", selection: $selection) {
                    ForEach(choices, id: \.self) { Text(TimeText.duration($0)).tag($0) }
                }
                .pickerStyle(.inline)
            } label: {
                chip(
                    Self.usual.contains(selection) ? Text("More") : Text(TimeText.duration(selection)),
                    isOn: !Self.usual.contains(selection)
                )
            }
            .buttonStyle(.press)
            .accessibilityLabel("Other length")
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func chip(_ text: Text, isOn: Bool) -> some View {
        text
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(isOn ? Color.onBrand : Color.primary)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background { ButtonSurface(isOn: isOn) }
            .padding(.vertical, 4)
            .contentShape(.rect)
    }
}

struct PalettePicker: View {
    private let title: LocalizedStringKey
    @Binding private var selection: String

    init(_ title: LocalizedStringKey, selection: Binding<String>) {
        self.title = title
        _selection = selection
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            HStack(spacing: 0) {
                circles
                OwnColorWell(hex: $selection, isSelected: !Color.taskPalette.contains(selection))
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var circles: some View {
        ForEach(Color.taskPalette, id: \.self) { hex in
            Button {
                Haptics.play(.selection)
                selection = hex
            } label: {
                Circle()
                    .fill(Color(hex: hex))
                    .frame(width: 24, height: 24)
                    .overlay { Circle().stroke(.primary, lineWidth: hex == selection ? 2 : 0).padding(-4) }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(LocalizedStringKey(Color.taskPaletteNames[hex] ?? "Color"))
            .accessibilityAddTraits(hex == selection ? .isSelected : [])
        }
    }
}

/// Opens the system's colour wheel, for any colour that is not in the row before it.
struct OwnColorWell: View {
    @Environment(\.self) private var environment
    @Binding var hex: String
    let isSelected: Bool

    var body: some View {
        ColorPicker("Own color", selection: Binding(
            get: { Color(hex: hex) },
            set: { new in
                let color = new.resolve(in: environment)
                hex = RGB(red: Double(color.red), green: Double(color.green), blue: Double(color.blue)).hex
            }
        ), supportsOpacity: false)
        .labelsHidden()
        .overlay {
            Circle().stroke(.primary, lineWidth: isSelected ? 2 : 0).padding(-3).allowsHitTesting(false)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("ownColor")
    }
}

/// Picks how long before the start an alert comes.
struct AlertPicker: View {
    @Binding var selection: Int?
    var symbol: String?

    var body: some View {
        Picker(selection: $selection) {
            Text("None").tag(Int?.none)
            ForEach(Reminder.leadTimes, id: \.self) { Text(Reminder.leadTitle($0)).tag(Int?.some($0)) }
        } label: {
            if let symbol { FieldLabel("Alert", symbol: symbol) } else { Text("Alert") }
        }
    }
}

extension Reminder {
    /// "At start" or "15m before".
    static func leadTitle(_ minutes: Int) -> String {
        switch minutes {
        case 0: String(localized: "At start")
        case 1440: String(localized: "1 day before")
        default: String(localized: "\(TimeText.duration(minutes)) before")
        }
    }
}

/// Seven round buttons, starting on the person's first day of the week.
struct WeekdayPicker: View {
    /// See `DayKey.weekdayIndex`.
    @Binding var selection: [Int]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(DayKey(Date()).week(calendar: .planner), id: \.weekdayIndex) { day in
                let isOn = selection.contains(day.weekdayIndex)
                Button {
                    Haptics.play(.selection)
                    selection.set(day.weekdayIndex, !isOn)
                } label: {
                    Text(day.date().formatted(.dateTime.weekday(.narrow)))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isOn ? Color.onBrand : Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(isOn ? Color.brand : Color("Tile"), in: .circle)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(day.date().formatted(.dateTime.weekday(.wide)))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    /// Such as "Mon, Wed, Fri".
    static func text(_ days: [Int]) -> String {
        if Set(days).count == 7 { return String(localized: "Every day") }
        return DayKey(Date()).week(calendar: .planner)
            .filter { days.contains($0.weekdayIndex) }
            .map { $0.date().formatted(.dateTime.weekday(.abbreviated)) }
            .joined(separator: ", ")
    }
}

struct MinutePicker: View {
    private let title: LocalizedStringKey
    @Binding private var minute: Int

    init(_ title: LocalizedStringKey, minute: Binding<Int>) {
        self.title = title
        _minute = minute
    }

    var body: some View {
        DatePicker(
            title,
            selection: Binding(get: { TimeText.date(at: minute) }, set: { minute = TimeText.minute(of: $0) }),
            displayedComponents: .hourAndMinute
        )
    }
}

/// A list of times of day that can grow and shrink.
struct TimesEditor: View {
    @Binding var times: [Int]

    var body: some View {
        ForEach(times.indices, id: \.self) { index in
            HStack {
                MinutePicker("Time", minute: Binding(
                    // The row can be read once more after its time was removed.
                    get: { times.indices.contains(index) ? times[index] : 0 },
                    set: { if times.indices.contains(index) { times[index] = $0 } }
                ))
                RemoveButton { times.remove(at: index) }
            }
        }
        Button("Add Time", systemImage: "plus") {
            times.append(times.max().map { min($0 + 240, Timeline.minutesPerDay - 60) } ?? 9 * 60)
        }
        .tint(.primary)
    }
}

/// Edits what is on a checklist, and with `checked` also what is ticked.
struct StepsEditor: View {
    @Environment(\.showsRow) private var showsRow
    @Binding var steps: [ChecklistItem]
    var checked: Binding<Set<UUID>>?
    @FocusState private var focused: UUID?

    var body: some View {
        ForEach($steps) { $step in
            HStack {
                if let checked { checkButton(step, checked) }
                PromptField("Item", text: $step.text)
                    .focused($focused, equals: step.id)
                    .onSubmit(add)
                RemoveButton { steps.removeAll { $0.id == step.id } }
            }
        }
        Button("Add Item", systemImage: "plus", action: add).tint(.primary)
    }

    private func checkButton(_ step: ChecklistItem, _ checked: Binding<Set<UUID>>) -> some View {
        let isChecked = checked.wrappedValue.contains(step.id)
        return Button {
            Haptics.play(.selection)
            if isChecked { checked.wrappedValue.remove(step.id) } else { checked.wrappedValue.insert(step.id) }
        } label: {
            CheckMark(isDone: isChecked, font: .title3)
        }
        .buttonStyle(RoomyButtonStyle())
        .accessibilityLabel(isChecked ? "Uncheck \(step.text)" : "Check \(step.text)")
    }

    private func add() {
        // Return on an empty item ends the list instead of adding more empty ones.
        if let last = steps.last, last.text.isEmpty {
            write(in: last)
            return
        }
        let step = ChecklistItem()
        steps.append(step)
        write(in: step)
    }

    private func write(in step: ChecklistItem) {
        focused = step.id
        Task {
            // Behind the keyboard a row doesn't exist yet, so it can't take the focus and the keyboard would close.
            try? await Task.sleep(for: .milliseconds(100))
            guard focused != step.id, steps.contains(where: { $0.id == step.id }) else { return }
            showsRow(step.id)
            try? await Task.sleep(for: .milliseconds(50))
            focused = step.id
        }
    }
}

extension EnvironmentValues {
    /// Scrolls a form to one of its rows.
    @Entry var showsRow: @MainActor (UUID) -> Void = { _ in }
}

struct RemoveButton: View {
    let action: () -> Void

    var body: some View {
        Button("Remove", systemImage: "minus.circle", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(RoomyButtonStyle())
            .foregroundStyle(Color.muted)
    }
}

/// A text field that shows what to fill in inside the field. A form on a Mac puts that in front of it, like a name.
struct PromptField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    var axis = Axis.horizontal

    init(_ title: LocalizedStringKey, text: Binding<String>, axis: Axis = .horizontal) {
        self.title = title
        _text = text
        self.axis = axis
    }

    var body: some View {
        TextField(title, text: $text, prompt: Text(title).foregroundStyle(Color.muted), axis: axis)
            .labelsHidden()
            .multilineTextAlignment(.leading)
    }
}

/// For an icon next to other things in a row: easy to hit, without making the row higher.
struct RoomyButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.6 : 1)
            .animation(.feedback, value: configuration.isPressed)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
            .padding(.vertical, -12)
            .padding(.horizontal, -8)
    }
}

/// A whole number with its unit behind it.
struct AmountField: View {
    private let title: LocalizedStringKey
    private let unit: String
    @Binding private var value: Int
    @ScaledMetric private var width = 90.0

    init(_ title: LocalizedStringKey, value: Binding<Int>, unit: String) {
        self.title = title
        self.unit = unit
        _value = value
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                // Empty instead of 0, because typing 25 in front of a 0 would make 250.
                TextField(
                    title, value: Binding<Int?>(get: { value == 0 ? nil : value }, set: { value = max(0, $0 ?? 0) }),
                    format: .number, prompt: Text(verbatim: "0").foregroundStyle(Color.muted)
                )
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: width)
                    #if os(iOS)
                    // An iPad closes its number pad at a tap next to it, and that tap is lost: "Add" did nothing.
                    .keyboardType(UIDevice.current.userInterfaceIdiom == .pad ? .numbersAndPunctuation : .numberPad)
                    #endif
                Text(unit).foregroundStyle(Color.muted)
            }
        }
    }
}

/// How far someone is towards a daily goal.
struct GoalBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var size
    @ScaledMetric(relativeTo: .subheadline) private var symbolWidth = 24.0
    let title: LocalizedStringKey
    let symbol: String
    let value: Int
    let goal: Int
    let unit: String

    var body: some View {
        // Next to large text there is no room for the amount.
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 8))
        VStack(alignment: .leading, spacing: 12) {
            layout {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                        .foregroundStyle(Color.brandText)
                        .symbolEffect(.bounce, value: reduceMotion ? 0 : value)
                        .frame(width: symbolWidth)
                        .accessibilityHidden(true)
                    Text(title)
                }
                if !size.isAccessibilitySize { Spacer() }
                Text("\(value) of \(goal) \(unit)")
                    .foregroundStyle(Color.muted)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(value)))
                    .animation(.rolling, value: value)
            }
            .font(.subheadline)
            ProgressLine(value: value, goal: goal, height: 12)
        }
        .padding(.vertical, 4)
        // The line below starts at the icon, like the bar.
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .combine)
    }
}

/// The frame around a tracker's form.
///
/// Something new is only stored on Save. Changes to something that exists apply right away.
extension View {
    /// Shows Edit and Delete when a row in a list is swiped. A Mac has them in a menu.
    func swipesToEdit(
        _ record: some StoredModel, onEdit: @escaping () -> Void
    ) -> some View {
        modifier(RecordSwipe(record: record, onEdit: onEdit))
    }
}

private struct RecordSwipe<Record: StoredModel>: ViewModifier {
    @Environment(\.modelContext) private var context
    let record: Record
    let onEdit: () -> Void
    @State private var confirmsDelete = false

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                // Without the destructive role, because the row would go before the question is answered.
                Button("Delete", systemImage: "trash") { confirmsDelete = true }.tint(.red)
                Button("Edit", systemImage: "pencil", action: onEdit).tint(Color.brandDark)
            }
            .contextMenu {
                Button("Edit", systemImage: "pencil", action: onEdit)
                Button("Delete", systemImage: "trash", role: .destructive) { confirmsDelete = true }
            }
            .confirmationDialog("Delete this?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Haptics.play(.warning)
                    withAnimation(.move) { context.deleteWithUndo(record) }
                    context.saveNow()
                }
            }
    }
}

struct RecordEditor<Record: StoredModel, Fields: View>: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isNew: Bool
    @State private var confirmsDelete = false
    /// The record goes once the form is gone, because the form still reads it while closing.
    @State private var isDeleted = false
    private let title: LocalizedStringKey
    private let record: Record
    private let canSave: Bool
    private let wantsAlerts: Bool
    private let onSave: () -> Void
    private let fields: Fields

    /// `wantsAlerts` asks for permission when the person saves something that has alerts from the start.
    init(
        _ title: LocalizedStringKey,
        record: Record,
        canSave: Bool = true,
        wantsAlerts: Bool = false,
        onSave: @escaping () -> Void = {},
        @ViewBuilder fields: () -> Fields
    ) {
        self.title = title
        self.record = record
        self.canSave = canSave
        self.wantsAlerts = wantsAlerts
        self.onSave = onSave
        self.fields = fields()
        _isNew = State(initialValue: record.modelContext == nil)
    }

    var body: some View {
        NavigationStack {
            CardForm {
                fields
                if !isNew {
                    Button("Delete", role: .destructive) { confirmsDelete = true }
                        .confirmationDialog("Delete this?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                            Button("Delete", role: .destructive) {
                                Haptics.play(.warning)
                                isDeleted = true
                                dismiss()
                            }
                        }
                }
            }
            .formStyle(.grouped)
            .pageLook()
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                if isNew {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "Save" : "Done") {
                        if isNew {
                            Haptics.play(.success)
                            context.insert(record)
                        }
                        onSave()
                        context.saveNow()
                        if isNew && wantsAlerts {
                            Task {
                                if await Notifications.requestPermission() { Notifications.reschedule(from: context) }
                            }
                        }
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
        }
        .interactiveDismissDisabled(!isNew && !canSave)
        .onDisappear {
            guard !isNew else { return }
            if isDeleted { context.deleteWithUndo(record) }
            context.saveNow()
        }
        #if os(macOS)
        .frame(width: 460, height: 560)
        #endif
    }
}

extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
