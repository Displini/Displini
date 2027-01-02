import SwiftUI

enum CycleInfo {
    static let pregnancyBleeding = "https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/vaginal-bleeding/"
}

/// General information about periods. It never looks at what someone logged, because that would be a diagnosis.
struct CycleInfoView: View {
    var body: some View {
        CardForm {
            Section {
                Text("General information from the British health service, the NHS, in our own words. It doesn't replace a doctor, and it isn't about what you logged.")
                    .foregroundStyle(Color.muted)
            }
            topic(
                "Period pain",
                "Warmth on your belly, a warm bath, a massage and gentle exercise can help. So can paracetamol or ibuprofen. Don't take ibuprofen if you have asthma or trouble with your stomach, heart, kidneys or liver, unless a doctor says it is fine.",
                doctor: [
                    "The pain stops you from doing what you usually do.",
                    "Your periods become more painful, heavier or irregular.",
                    "You have pain during sex, or when you pee or poo.",
                ],
                urgent: "Call a doctor the same day if the pain is severe or worse than usual and painkillers don't help.",
                links: [
                    ("NHS: period pain", "https://www.nhs.uk/conditions/period-pain/"),
                    ("NHS: period problems", "https://www.nhs.uk/conditions/periods/period-problems/"),
                ]
            )
            topic(
                "Heavy periods",
                "A period can be called heavy when you change a pad or tampon every 1 to 2 hours, need two products at once, bleed through your clothes, lose clots larger than about 2.5 cm, or bleed for more than 7 days.",
                doctor: [
                    "Heavy periods affect your life, or you have had them for some time.",
                    "You have severe pain during your period.",
                    "You bleed between periods or after sex.",
                ],
                links: [("NHS: heavy periods", "https://www.nhs.uk/conditions/heavy-periods/")]
            )
            topic(
                "Late or missed periods",
                "Common causes are pregnancy, stress, a sudden change in weight, a lot of exercise, hormonal contraception, breastfeeding and the years before menopause.",
                doctor: [
                    "You missed three periods in a row.",
                    "Your periods have become irregular.",
                    "You also gained or lost weight, are very tired, or have more hair on your face.",
                    "You are 15 or older and never had a period.",
                ],
                links: [("NHS: missed or late periods", "https://www.nhs.uk/conditions/missed-or-late-periods/")]
            )
            topic(
                "Before your period (PMS)",
                "Mood swings, tiredness, headaches, a bloated belly and sore breasts can come in the two weeks before a period, and get better once it starts. Exercise, enough sleep and less stress can help.",
                doctor: [
                    "It affects your daily life, or nothing you try helps. Keep a diary for at least two cycles and take it with you. The overview for your doctor does that for you.",
                ],
                links: [("NHS: PMS", "https://www.nhs.uk/conditions/pre-menstrual-syndrome/")]
            )
            topic(
                "Hormonal contraception",
                "With a combined pill you bleed because of the break in the pack, and that is not the same as a period. Other kinds can give spotting, irregular bleeding or none at all. Some of them stop ovulation.",
                links: [(
                    "Healthdirect Australia: contraceptives and periods",
                    "https://www.healthdirect.gov.au/hormonal-contraceptives-and-periods"
                )]
            )
            topic(
                "Bleeding while pregnant",
                "Always contact your midwife or doctor right away, also about a little blood.",
                urgent: "Call the emergency number if you lose a lot of blood, have severe pain in your belly or pain in your shoulder, or feel faint.",
                links: [("NHS: bleeding in pregnancy", CycleInfo.pregnancyBleeding)]
            )
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Good to know")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func topic(
        _ title: LocalizedStringKey, _ text: LocalizedStringKey, doctor: [LocalizedStringKey] = [],
        urgent: LocalizedStringKey? = nil, links: [(name: String, address: String)]
    ) -> some View {
        Section {
            Text(text)
            if !doctor.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("See a doctor if").fontWeight(.semibold)
                    ForEach(doctor.indices, id: \.self) { index in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("•").accessibilityHidden(true)
                            Text(doctor[index])
                        }
                    }
                }
            }
            if let urgent { Text(urgent).fontWeight(.semibold) }
            ForEach(links, id: \.address) { link in
                if let url = URL(string: link.address) { Link(link.name, destination: url) }
            }
        } header: {
            Text(title)
        }
    }
}
