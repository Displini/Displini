import Testing
@testable import DispliniKit

struct ClashTests {
    private func item(_ title: String, _ kind: ClashItem.Kind, _ spans: (Int, Int)...) -> ClashItem {
        ClashItem(id: title, title: title, kind: kind, spans: spans.map { TimeSpan(start: $0.0, end: $0.1) })
    }

    private var work: ClashItem { item("Work", .work, (540, 720), (750, 1020)) }

    @Test func anAppointmentClashesWithWork() {
        let dentist = item("Dentist", .appointment, (600, 630))
        let found = Clashes.find(in: [dentist, work])
        #expect(found.map(\.first.title) == ["Work"])
        #expect(found.map(\.second.title) == ["Dentist"])
        #expect(found.first?.id == "Dentist|Work")
    }

    @Test func aBreakAndTasksDuringWorkAreFine() {
        #expect(Clashes.find(in: [work, item("Barber", .appointment, (720, 750))]).isEmpty)
        #expect(Clashes.find(in: [work, item("Write report", .task, (600, 660))]).isEmpty)
        #expect(Clashes.find(in: [work, item("School", .work, (900, 1080))]).isEmpty)
    }

    @Test func overlappingPlansClashOnce() {
        let gym = item("Gym", .task, (600, 660)), call = item("Call", .task, (650, 670)), later = item("Shop", .task, (670, 700))
        #expect(Clashes.find(in: [later, call, gym]).map(\.id) == ["Call|Gym"])
        // The same thing in two calendars.
        let copy = ClashItem(id: "2", title: "gym", kind: .appointment, spans: [TimeSpan(start: 600, end: 660)])
        #expect(Clashes.find(in: [gym, copy]).isEmpty)
    }

    @Test func aNewTimeAvoidsEverythingElse() {
        let dentist = item("Dentist", .appointment, (600, 630)), gym = item("Gym", .task, (1020, 1080))
        let all = [work, dentist, gym]
        #expect(Clashes.freeStart(for: dentist, among: all, from: 480, until: 1380) == 720)
        let long = item("Hospital", .appointment, (600, 660))
        #expect(Clashes.freeStart(for: long, among: [work, long, gym], from: 420, until: 1380) == 1080)
        #expect(Clashes.freeStart(for: long, among: [work, long, gym], from: 420, until: 1080) == 480)
        #expect(Clashes.freeStart(for: long, among: [work, long, gym], from: 500, until: 1080) == nil)
    }

    @Test(arguments: ["Tandarts", "Dentist appointment", "Afspraak huisarts", "Arts", "Job interview"])
    func appointmentsAreRecognized(title: String) {
        #expect(Clashes.isAppointment(title: title))
        #expect(!Clashes.isWork(title: title, calendar: "Work"))
    }

    @Test(arguments: ["Write report", "Start party plan", "Smart goals", "Buy flowers"])
    func ordinaryTasksAreNot(title: String) { #expect(!Clashes.isAppointment(title: title)) }

    @Test func workInACalendarBelongsToWork() {
        #expect(Clashes.isWork(title: "Late dienst", calendar: "Home"))
        #expect(Clashes.isWork(title: "Avonddienst", calendar: "Home"))
        #expect(Clashes.isWork(title: "Planning", calendar: "Werk"))
        #expect(!Clashes.isWork(title: "Pizza sessie", calendar: "Home"))
        #expect(!Clashes.isWork(title: "Lesson plan party", calendar: "Home"))
    }

    @Test func aDayOffInACalendarIsRecognized() {
        #expect(Clashes.isDayOff(title: "Vrije dag"))
        #expect(!Clashes.isDayOff(title: "Pizza sessie"))
    }

    @Test func aDayOffIsNoWorkDay() throws {
        let day = try #require(DayKey("2026-12-30"))
        let block = WeeklyBlock(kind: .work, firstDay: day)
        block.weekdays = Array(0..<7)
        #expect(block.occurs(on: day))
        block.setDayOff(true, on: day)
        #expect(!block.occurs(on: day))
        #expect(block.occurs(on: day.adding(days: 1)))
        block.setDayOff(false, on: day)
        #expect(block.occurs(on: day))
    }
}
