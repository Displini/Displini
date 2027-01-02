import Foundation
import SwiftData

/// Everything that is stored, and whether it may leave the device.
public enum DispliniSchema {
    /// Goes to the person's own iCloud once sync is on.
    public static var synced: [any StoredModel.Type] {
        [
            PlannerTask.self, TaskPhoto.self, SavedTask.self, TaskCalendar.self,
            WeeklyBlock.self, SleepSchedule.self, JournalEntry.self, Habit.self,
        ]
    }

    /// Never leaves the device.
    ///
    /// Apple's App Review Guidelines (5.1.3) don't allow health information in iCloud. Every iPhone
    /// counts its own steps, and mail accounts work only where their password is.
    public static var local: [any StoredModel.Type] {
        [
            Medication.self, CycleDay.self, Meal.self, SavedFood.self, SavedMeal.self, WaterDrink.self, StepDay.self,
            MailAccount.self, EventSuggestion.self,
        ]
    }

    public static var models: [any PersistentModel.Type] { persistent(synced + local) }

    static func persistent(_ types: [any StoredModel.Type]) -> [any PersistentModel.Type] {
        types.map { $0 as any PersistentModel.Type }
    }
}

/// A model that can move to another database.
public protocol StoredModel: PersistentModel where ID == UUID {
    /// The same values in a new object. A test fails when a property is missing.
    func copyForMove() -> Self
}

extension PlannerTask: StoredModel {
    public func copyForMove() -> PlannerTask {
        let copy = PlannerTask(title: title)
        copy.id = id
        copy.emoji = emoji
        copy.colorHex = colorHex
        copy.notes = notes
        copy.isImportant = isImportant
        copy.dayString = dayString
        copy.startMinute = startMinute
        copy.durationMinutes = durationMinutes
        copy.alertMinutesBefore = alertMinutesBefore
        copy.extraAlerts = extraAlerts
        copy.calendarID = calendarID
        copy.createdAt = createdAt
        copy.completedAt = completedAt
        copy.repeatRaw = repeatRaw
        copy.repeatEndString = repeatEndString
        copy.repeatWeekdays = repeatWeekdays
        copy.repeatInterval = repeatInterval
        copy.afterDoneUnitRaw = afterDoneUnitRaw
        copy.completedDays = completedDays
        copy.skippedDays = skippedDays
        copy.checklist = checklist
        copy.checkedItems = checkedItems
        copy.placeName = placeName
        copy.placeAddress = placeAddress
        copy.placeLatitude = placeLatitude
        copy.placeLongitude = placeLongitude
        return copy
    }
}

extension SavedTask: StoredModel {
    public func copyForMove() -> SavedTask {
        let copy = SavedTask(title: title)
        copy.id = id
        copy.emoji = emoji
        copy.colorHex = colorHex
        copy.notes = notes
        copy.isImportant = isImportant
        copy.durationMinutes = durationMinutes
        copy.alertMinutesBefore = alertMinutesBefore
        copy.checklist = checklist
        copy.createdAt = createdAt
        copy.placeName = placeName
        copy.placeAddress = placeAddress
        copy.placeLatitude = placeLatitude
        copy.placeLongitude = placeLongitude
        return copy
    }
}

extension TaskPhoto: StoredModel {
    public func copyForMove() -> TaskPhoto {
        let copy = TaskPhoto(id: id, taskID: taskID, position: position, data: data)
        copy.createdAt = createdAt
        return copy
    }
}

extension TaskCalendar: StoredModel {
    public func copyForMove() -> TaskCalendar {
        let copy = TaskCalendar(name: name, colorHex: colorHex)
        copy.id = id
        copy.isHidden = isHidden
        copy.createdAt = createdAt
        return copy
    }
}

extension WeeklyBlock: StoredModel {
    public func copyForMove() -> WeeklyBlock {
        let copy = WeeklyBlock(kind: kind, firstDay: DayKey(Date()))
        copy.id = id
        copy.kindRaw = kindRaw
        copy.name = name
        copy.emoji = emoji
        copy.colorHex = colorHex
        copy.detail = detail
        copy.start = start
        copy.end = end
        copy.weekdays = weekdays
        copy.breaks = breaks
        copy.checklist = checklist
        copy.isActive = isActive
        copy.alertMinutesBefore = alertMinutesBefore
        copy.remindsToStand = remindsToStand
        copy.remindsToRestEyes = remindsToRestEyes
        copy.remindsToCheckPosture = remindsToCheckPosture
        copy.daysOff = daysOff
        copy.firstDay = firstDay
        copy.createdAt = createdAt
        copy.doneDays = doneDays
        copy.checkedItems = checkedItems
        return copy
    }
}

extension SleepSchedule: StoredModel {
    public func copyForMove() -> SleepSchedule {
        let copy = SleepSchedule()
        copy.id = id
        copy.name = name
        copy.wake = wake
        copy.bedtime = bedtime
        copy.weekdays = weekdays
        copy.isActive = isActive
        copy.hasAlerts = hasAlerts
        copy.startUp = startUp
        copy.windDown = windDown
        copy.startUpColorHex = startUpColorHex
        copy.windDownColorHex = windDownColorHex
        copy.startUpSteps = startUpSteps
        copy.windDownSteps = windDownSteps
        copy.startUpActivities = startUpActivities
        copy.windDownActivities = windDownActivities
        copy.createdAt = createdAt
        copy.doneRoutines = doneRoutines
        copy.checkedItems = checkedItems
        return copy
    }
}

extension JournalEntry: StoredModel {
    public func copyForMove() -> JournalEntry {
        let copy = JournalEntry(day: DayKey(Date()), minute: minute)
        copy.id = id
        copy.title = title
        copy.text = text
        copy.dayString = dayString
        copy.moodRaw = moodRaw
        copy.tags = tags
        copy.placeName = placeName
        copy.placeAddress = placeAddress
        copy.placeLatitude = placeLatitude
        copy.placeLongitude = placeLongitude
        return copy
    }
}

extension Habit: StoredModel {
    public func copyForMove() -> Habit {
        let copy = Habit(name: name, start: start)
        copy.id = id
        copy.emoji = emoji
        copy.colorHex = colorHex
        copy.notes = notes
        copy.goal = goal
        copy.unit = unit
        copy.step = step
        copy.startString = startString
        copy.plans = plans
        copy.pauses = pauses
        copy.entries = entries
        copy.alertMinute = alertMinute
        copy.showsStreak = showsStreak
        copy.createdAt = createdAt
        return copy
    }
}

extension Medication: StoredModel {
    public func copyForMove() -> Medication {
        let copy = Medication(firstDay: DayKey(Date()))
        copy.id = id
        copy.name = name
        copy.dosage = dosage
        copy.emoji = emoji
        copy.colorHex = colorHex
        copy.times = times
        copy.isAsNeeded = isAsNeeded
        copy.isActive = isActive
        copy.hasAlerts = hasAlerts
        copy.firstDay = firstDay
        copy.createdAt = createdAt
        copy.taken = taken
        return copy
    }
}

extension CycleDay: StoredModel {
    public func copyForMove() -> CycleDay {
        let copy = CycleDay(day: DayKey(Date()))
        copy.id = id
        copy.dayString = dayString
        copy.flowRaw = flowRaw
        copy.isOvulation = isOvulation
        copy.symptoms = symptoms
        copy.symptomLevels = symptomLevels
        copy.moodRaw = moodRaw
        copy.notes = notes
        return copy
    }
}

extension Meal: StoredModel {
    public func copyForMove() -> Meal {
        let copy = copy(kind: kind, day: DayKey(Date()))
        copy.id = id
        copy.healthID = healthID
        copy.healthSource = healthSource
        copy.kindRaw = kindRaw
        copy.dayString = dayString
        copy.createdAt = createdAt
        return copy
    }
}

extension SavedFood: StoredModel {
    public func copyForMove() -> SavedFood {
        let copy = SavedFood(name: name)
        copy.id = id
        copy.barcode = barcode
        copy.calories = calories
        copy.protein = protein
        copy.carbs = carbs
        copy.fat = fat
        copy.portionGrams = portionGrams
        copy.isDrink = isDrink
        copy.createdAt = createdAt
        return copy
    }
}

extension SavedMeal: StoredModel {
    public func copyForMove() -> SavedMeal {
        let copy = SavedMeal(name: name, kind: .snack, parts: parts)
        copy.id = id
        copy.kindRaw = kindRaw
        copy.createdAt = createdAt
        return copy
    }
}

extension WaterDrink: StoredModel {
    public func copyForMove() -> WaterDrink {
        let copy = WaterDrink(ml: ml, day: DayKey(Date()))
        copy.id = id
        copy.dayString = dayString
        copy.createdAt = createdAt
        return copy
    }
}

extension StepDay: StoredModel {
    public func copyForMove() -> StepDay {
        let copy = StepDay(day: DayKey(Date()))
        copy.id = id
        copy.dayString = dayString
        copy.counted = counted
        copy.added = added
        return copy
    }
}

extension MailAccount: StoredModel {
    public func copyForMove() -> MailAccount {
        let copy = MailAccount(address: address, host: host)
        // The password in the keychain is found by this id.
        copy.id = id
        copy.lastMessageID = lastMessageID
        copy.inboxValidity = inboxValidity
        copy.lastChecked = lastChecked
        copy.usedModel = usedModel
        copy.createdAt = createdAt
        return copy
    }
}

extension EventSuggestion: StoredModel {
    public func copyForMove() -> EventSuggestion {
        let event = MailEvent(title: title, emoji: emoji, day: DayKey(Date()), startMinute: startMinute)
        let copy = EventSuggestion(event, accountID: accountID, sender: sender, subject: subject)
        copy.id = id
        copy.title = title
        copy.dayString = dayString
        copy.durationMinutes = durationMinutes
        copy.location = location
        copy.invitationID = invitationID
        copy.callLink = callLink
        copy.repeatRaw = repeatRaw
        copy.repeatEndString = repeatEndString
        copy.stateRaw = stateRaw
        copy.createdAt = createdAt
        return copy
    }
}
