import Foundation
import SwiftData

/// Something the person can take with them. Every stored model is one, and a test checks that no property is left out.
public protocol Exportable {
    /// The stored properties by name.
    var exported: [String: (any Encodable)?] { get }
}

/// Everything someone has in Displini as one readable JSON file, for the right to a copy of your data.
public enum DataExport {
    /// - Parameter settings: Values as `UserDefaults` returns them.
    public static func file(from context: ModelContext, settings: [String: Any], date: Date = Date()) throws -> Data {
        var items: [String: Any] = [:]
        for type in DispliniSchema.models { items["\(type)"] = try rows(type, from: context) }
        let everything: [String: Any] = [
            "app": "Displini",
            "exportedAt": date.ISO8601Format(),
            "items": items,
            "settings": settings.compactMapValues(readable),
        ]
        return try JSONSerialization.data(
            withJSONObject: everything, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )
    }

    private static func rows<Model: PersistentModel>(_ type: Model.Type, from context: ModelContext) throws -> Any {
        let rows = try context.fetch(FetchDescriptor<Model>()).map { model in
            guard let model = model as? any Exportable else { throw CocoaError(.coderInvalidValue) }
            return model.exported.mapValues(Field.init)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try JSONSerialization.jsonObject(with: encoder.encode(rows))
    }

    /// Some settings are stored as data, which JSON can't hold.
    private static func readable(_ value: Any) -> Any? {
        if let data = value as? Data {
            return (try? JSONSerialization.jsonObject(with: data)) ?? data.base64EncodedString()
        }
        return JSONSerialization.isValidJSONObject([value]) ? value : nil
    }

    private struct Field: Encodable {
        let value: (any Encodable)?

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            if let value { try container.encode(value) } else { try container.encodeNil() }
        }
    }
}

extension PlannerTask: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "title": title, "emoji": emoji, "colorHex": colorHex, "notes": notes,
            "isImportant": isImportant, "dayString": dayString, "startMinute": startMinute,
            "durationMinutes": durationMinutes, "alertMinutesBefore": alertMinutesBefore, "calendarID": calendarID,
            "extraAlerts": extraAlerts, "createdAt": createdAt, "completedAt": completedAt, "repeatRaw": repeatRaw,
            "repeatWeekdays": repeatWeekdays, "repeatInterval": repeatInterval, "repeatEndString": repeatEndString,
            "afterDoneUnitRaw": afterDoneUnitRaw, "completedDays": completedDays, "skippedDays": skippedDays, "checklist": checklist,
            "checkedItems": checkedItems, "placeName": placeName, "placeAddress": placeAddress,
            "placeLatitude": placeLatitude, "placeLongitude": placeLongitude,
        ]
    }
}

extension TaskCalendar: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "name": name, "colorHex": colorHex, "isHidden": isHidden, "createdAt": createdAt,
        ]
    }
}

extension Medication: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "name": name, "dosage": dosage, "emoji": emoji, "colorHex": colorHex, "times": times,
            "isAsNeeded": isAsNeeded, "isActive": isActive, "hasAlerts": hasAlerts, "firstDay": firstDay,
            "createdAt": createdAt, "taken": taken,
        ]
    }
}

extension WeeklyBlock: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "kindRaw": kindRaw, "name": name, "emoji": emoji, "colorHex": colorHex, "detail": detail,
            "start": start, "end": end, "weekdays": weekdays, "breaks": breaks, "checklist": checklist,
            "isActive": isActive, "alertMinutesBefore": alertMinutesBefore, "remindsToStand": remindsToStand,
            "remindsToRestEyes": remindsToRestEyes, "remindsToCheckPosture": remindsToCheckPosture, "daysOff": daysOff,
            "firstDay": firstDay, "createdAt": createdAt, "doneDays": doneDays, "checkedItems": checkedItems,
        ]
    }
}

extension SleepSchedule: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "name": name, "wake": wake, "bedtime": bedtime, "weekdays": weekdays, "isActive": isActive,
            "hasAlerts": hasAlerts, "startUp": startUp, "windDown": windDown, "startUpColorHex": startUpColorHex,
            "windDownColorHex": windDownColorHex, "startUpSteps": startUpSteps, "windDownSteps": windDownSteps,
            "startUpActivities": startUpActivities, "windDownActivities": windDownActivities, "createdAt": createdAt,
            "doneRoutines": doneRoutines, "checkedItems": checkedItems,
        ]
    }
}

extension JournalEntry: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "title": title, "text": text, "dayString": dayString, "minute": minute, "moodRaw": moodRaw,
            "tags": tags, "placeName": placeName, "placeAddress": placeAddress, "placeLatitude": placeLatitude,
            "placeLongitude": placeLongitude,
        ]
    }
}

extension Habit: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "name": name, "emoji": emoji, "colorHex": colorHex, "notes": notes, "goal": goal, "unit": unit,
            "step": step, "startString": startString, "plans": plans, "pauses": pauses, "entries": entries,
            "alertMinute": alertMinute, "showsStreak": showsStreak, "createdAt": createdAt,
        ]
    }
}

extension CycleDay: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "dayString": dayString, "flowRaw": flowRaw, "isOvulation": isOvulation, "symptoms": symptoms,
            "symptomLevels": symptomLevels, "moodRaw": moodRaw, "notes": notes,
        ]
    }
}

extension Meal: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "name": name, "kindRaw": kindRaw, "dayString": dayString, "createdAt": createdAt,
            "calories": calories, "protein": protein, "carbs": carbs, "fat": fat, "grams": grams,
            "portionGrams": portionGrams, "caloriesPer100": caloriesPer100, "proteinPer100": proteinPer100,
            "carbsPer100": carbsPer100, "fatPer100": fatPer100, "formRaw": formRaw,
            "healthID": healthID, "healthSource": healthSource,
        ]
    }
}

extension SavedFood: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "name": name, "barcode": barcode, "calories": calories, "protein": protein, "carbs": carbs,
            "fat": fat, "portionGrams": portionGrams, "isDrink": isDrink, "createdAt": createdAt,
        ]
    }
}

extension SavedMeal: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "name": name, "kindRaw": kindRaw, "parts": parts, "createdAt": createdAt,
        ]
    }
}

extension WaterDrink: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "dayString": dayString, "ml": ml, "createdAt": createdAt,
        ]
    }
}

extension StepDay: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "dayString": dayString, "counted": counted, "added": added,
        ]
    }
}

extension SavedTask: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "title": title, "emoji": emoji, "colorHex": colorHex, "notes": notes,
            "isImportant": isImportant, "durationMinutes": durationMinutes, "alertMinutesBefore": alertMinutesBefore,
            "checklist": checklist, "createdAt": createdAt,
            "placeName": placeName, "placeAddress": placeAddress, "placeLatitude": placeLatitude,
            "placeLongitude": placeLongitude,
        ]
    }
}

extension TaskPhoto: Exportable {
    /// The photo itself becomes Base64 text.
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "taskID": taskID, "position": position, "createdAt": createdAt, "data": data,
        ]
    }
}

extension MailAccount: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "address": address, "host": host, "lastMessageID": lastMessageID,
            "inboxValidity": inboxValidity, "lastChecked": lastChecked, "usedModel": usedModel, "createdAt": createdAt,
        ]
    }
}

extension EventSuggestion: Exportable {
    public var exported: [String: (any Encodable)?] {
        [
            "id": id, "accountID": accountID, "title": title, "emoji": emoji, "dayString": dayString,
            "startMinute": startMinute, "durationMinutes": durationMinutes, "location": location,
            "invitationID": invitationID, "callLink": callLink, "repeatRaw": repeatRaw,
            "repeatEndString": repeatEndString, "sender": sender, "subject": subject, "stateRaw": stateRaw,
            "createdAt": createdAt,
        ]
    }
}
