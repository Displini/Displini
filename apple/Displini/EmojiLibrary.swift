import SwiftUI

/// Every emoji, by group, with a search field.
struct EmojiLibrary: View {
    struct Entry: Identifiable, Sendable {
        let emoji: String
        let name: String
        var id: String { emoji }
    }

    struct Group: Identifiable, Sendable {
        let name: String
        var entries: [Entry]
        var id: String { name }
    }

    /// `Emojis.txt` holds the names and order from Unicode, through the MIT-licensed package unicode-emoji-json 0.9.0.
    /// It stops at the emojis that the oldest system Displini runs on can draw.
    static let groups: [Group] = {
        guard let url = Bundle.main.url(forResource: "Emojis", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        var groups: [Group] = []
        for line in text.split(separator: "\n") {
            // The emoji "keycap #" also starts with that sign, but not with a space behind it.
            if line.hasPrefix("# ") {
                groups.append(Group(name: String(line.dropFirst(2)), entries: []))
            } else if let space = line.firstIndex(of: " "), !groups.isEmpty {
                let entry = Entry(emoji: String(line[..<space]), name: String(line[line.index(after: space)...]))
                groups[groups.count - 1].entries.append(entry)
            }
        }
        return groups
    }()

    @Environment(\.dismiss) private var dismiss
    let suggestions: [String]
    @Binding var selection: String
    @State private var search = ""

    var body: some View {
        VStack(spacing: 0) {
            // Not the system's search field, which stays hidden in a sheet on some iPads. It stands next to the list,
            // not in it: the list is replaced at the first letter, and would take the keyboard away with it.
            searchField
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 4) {
                    if search.isBlank {
                        Section { ForEach(suggestions, id: \.self) { cell($0, name: $0) } } header: { header("Suggestions") }
                        ForEach(Self.groups) { group in
                            Section {
                                ForEach(group.entries) { cell($0.emoji, name: $0.name) }
                            } header: {
                                header(LocalizedStringKey(group.name))
                            }
                        }
                    } else {
                        // Also what the keyboard typed, such as another skin tone.
                        ForEach(typed, id: \.self) { cell($0, name: $0) }
                        ForEach(found) { cell($0.emoji, name: $0.name) }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom)
                if !search.isBlank && typed.isEmpty && found.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            // Starts at the top again. Someone who had scrolled down would look below the few that were found.
            .id(search.isBlank)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .pageLook()
        .navigationTitle("Icon")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.muted).accessibilityHidden(true)
            TextField("Search", text: $search, prompt: Text("Search or type an emoji").foregroundStyle(Color.muted))
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .accessibilityIdentifier("emojiSearch")
            if !search.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { search = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(RoomyButtonStyle())
                    .foregroundStyle(Color.muted)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(Color("Card"), in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color("Track")) }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color("Page"))
    }

    private var typed: [String] {
        search.filter(\.isDrawnAsEmoji).map(String.init).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private var found: [Entry] {
        let words = search.split(separator: " ")
        return Self.groups.flatMap(\.entries).filter { entry in
            !typed.contains(entry.emoji) && words.allSatisfy { entry.name.localizedStandardContains($0) }
        }
    }

    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 16)
            .accessibilityAddTraits(.isHeader)
    }

    private func cell(_ emoji: String, name: String) -> some View {
        Button {
            Haptics.play(.selection)
            selection = emoji
            dismiss()
        } label: {
            Text(emoji)
                .font(.title)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(emoji == selection ? Color("Track") : .clear, in: .rect(cornerRadius: 8))
                .contentShape(.rect)
        }
        .buttonStyle(.press)
        .accessibilityLabel(name)
        .accessibilityAddTraits(emoji == selection ? .isSelected : [])
    }
}

private extension Character {
    /// Digits and signs such as "#" count as emoji too, but only look like one with a second part.
    var isDrawnAsEmoji: Bool {
        guard let first = unicodeScalars.first else { return false }
        return first.properties.isEmojiPresentation || (first.properties.isEmoji && unicodeScalars.count > 1)
    }
}
