#if os(macOS)
import SwiftUI

/// What the menu bar can do in the window in front.
struct MenuActions {
    let add: () -> Void
    /// Follows the page, like the + button.
    let addTitle: LocalizedStringKey
    let show: (AppSection) -> Void
    let search: () -> Void
    /// Nil opens today, and a number moves that many days.
    let moveDay: (Int?) -> Void
    let openSettings: () -> Void
}

extension FocusedValues {
    @Entry var menuActions: MenuActions?
}

/// The menu bar, with the shortcuts a Mac app is expected to have.
struct MenuCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @FocusedValue(\.menuActions) private var actions

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            button(actions?.addTitle ?? "New Task") { $0.add() }.keyboardShortcut("n")
            Button("New Window") { openWindow(id: "main") }.keyboardShortcut("n", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .appSettings) {
            button("Settings…") { $0.openSettings() }.keyboardShortcut(",")
        }
        CommandGroup(after: .textEditing) {
            button("Search Everything") { $0.search() }.keyboardShortcut("f")
        }
        CommandGroup(before: .toolbar) {
            button("Reminders") { $0.show(.reminders) }.keyboardShortcut("1")
            button("To Do") { $0.show(.toDo) }.keyboardShortcut("2")
            button("Calendar") { $0.show(.calendar) }.keyboardShortcut("3")
            button("AI") { $0.show(.assistant) }.keyboardShortcut("4")
            Divider()
            button("Today") { $0.moveDay(nil) }.keyboardShortcut("t")
            button("Previous Day") { $0.moveDay(-1) }.keyboardShortcut("[")
            button("Next Day") { $0.moveDay(1) }.keyboardShortcut("]")
            Divider()
        }
    }

    private func button(_ title: LocalizedStringKey, action: @escaping (MenuActions) -> Void) -> some View {
        Button(title) {
            // Not behind an open sheet.
            if let actions, NSApp.keyWindow?.sheetParent == nil { action(actions) }
        }
        .disabled(actions == nil)
    }
}
#endif
