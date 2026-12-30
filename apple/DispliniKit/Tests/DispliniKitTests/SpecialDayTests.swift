import Testing
@testable import DispliniKit

struct SpecialDayTests {
    @Test(arguments: ["Birthdays", "Verjaardagen", "Geburtstage", "Cumpleaños", "Family birthdays"])
    func birthdayCalendarsAreRecognized(calendar: String) {
        #expect(SpecialDay(title: "Sam", calendar: calendar, isAllDay: true) == .birthday)
    }

    @Test(arguments: [
        "Nederlandse feestdagen", "Holidays in the Netherlands", "Dutch Holidays", "US Holidays",
        "Christelijke feestdagen", "Jours fériés en France", "Feiertage in Deutschland",
    ])
    func holidayCalendarsAreRecognized(calendar: String) {
        #expect(SpecialDay(title: "Christmas Day", calendar: calendar, isAllDay: true) == .holiday)
    }

    @Test(arguments: ["Sam’s Birthday", "Sam's 40th birthday", "Verjaardag van Sam", "Sam is jarig"])
    func birthdaysInOtherCalendarsAreRecognized(title: String) {
        #expect(SpecialDay(title: title, calendar: "Home", isAllDay: true) == .birthday)
    }

    @Test func ordinaryEventsStayOrdinary() {
        #expect(SpecialDay(title: "Buy a birthday present", calendar: "Home", isAllDay: true) == nil)
        #expect(SpecialDay(title: "Holiday in Spain", calendar: "Family", isAllDay: true) == nil)
        #expect(SpecialDay(title: "Dentist", calendar: "Work", isAllDay: false) == nil)
        #expect(SpecialDay(title: "Dinner for Sam's birthday", calendar: "Birthdays", isAllDay: false) == nil)
    }

    @Test func aBirthdayFromContactsNeedsNoName() {
        #expect(SpecialDay(title: "Sam", calendar: "", isAllDay: true, isFromContacts: true) == .birthday)
        #expect(SpecialDay.birthday.emoji(title: "Christmas") == "🎂")
    }

    @Test(arguments: [
        ("New Year's Day", "🎉"), ("Nieuwjaarsdag", "🎉"), ("New Year’s Eve", "🎆"), ("Oudejaarsavond", "🎆"),
        ("Chinees Nieuwjaar", "🧧"), ("Koningsdag", "👑"), ("King's Birthday", "👑"), ("Goede Vrijdag", "✝️"),
        ("Eerste paasdag", "🐣"), ("Tweede paasdag", "🐣"), ("Easter Monday", "🐣"), ("Dodenherdenking", "🕯️"),
        ("Bevrijdingsdag", "🕊️"), ("Hemelvaartsdag", "☁️"), ("Tweede Pinksterdag", "🕊️"), ("Whit Monday", "🕊️"),
        ("Moederdag", "💐"), ("Father's Day", "👔"), ("Eid al-Fitr", "🌙"), ("Suikerfeest", "🌙"),
        ("Sinterklaas", "🎁"), ("Eerste kerstdag", "🎄"), ("Christmas Eve", "🎄"), ("Kerstvakantie", "🎄"),
        ("Halloween", "🎃"), ("Zomervakantie Zuid", "🏖️"), ("Holiday (observed)", "🗓️"),
    ])
    func holidaysGetTheirOwnEmoji(title: String, emoji: String) {
        #expect(SpecialDay.holiday.emoji(title: title) == emoji)
    }
}
