import Testing
@testable import DispliniKit

struct CycleDayTests {
    @Test func keepsHowBadASymptomWas() {
        let entry = CycleDay(day: DayKey("2026-12-01")!)
        entry.setLevel(.mild, of: "cramps")
        entry.setLevel(.severe, of: "cramps")
        entry.setLevel(.mild, of: "acne")
        #expect(entry.symptoms == ["cramps", "acne"])
        #expect(entry.level(of: "cramps") == .severe)
        entry.setLevel(nil, of: "cramps")
        #expect(entry.symptoms == ["acne"])
        #expect(entry.symptomLevels == ["acne@1"])
        // From before it was asked.
        entry.symptoms.append("nausea")
        #expect(entry.level(of: "nausea") == nil)
        #expect(entry.log?.symptoms.count == 2)
    }

    @Test func spottingIsNoPeriod() {
        let entry = CycleDay(day: DayKey("2026-12-01")!)
        #expect(!entry.isPeriod)
        entry.flowRaw = "spotting"
        #expect(!entry.isPeriod)
        #expect(!entry.isEmpty)
        entry.flowRaw = "light"
        #expect(entry.isPeriod)
    }
}
