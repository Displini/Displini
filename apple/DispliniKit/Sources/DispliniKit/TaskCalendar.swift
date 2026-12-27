import Foundation
import SwiftData

/// A calendar the person made in Displini, such as Family, to group tasks.
@Model
public final class TaskCalendar {
    public var id: UUID = UUID()
    public var name: String = ""
    public var colorHex: String = "30C4FF"
    /// Hides its tasks on the Calendar tab. They stay on To Do.
    public var isHidden: Bool = false
    public var createdAt: Date = Date()

    public init(name: String = "", colorHex: String) {
        self.name = name
        self.colorHex = colorHex
    }
}
