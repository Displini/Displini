import SwiftUI
import UniformTypeIdentifiers

/// The privacy policy of the app. Apple asks for it inside the app, and the GDPR says what has to be in it.
///
/// It must match what the app really does. A feature that sends something, stores it elsewhere or asks for another
/// permission changes this text too, and the date under it.
struct PrivacyView: View {
    var body: some View {
        CardForm {
            Section {
                Text("What you enter in Displini is stored on your device. There is no account, and we can't see it. The app has no ads and doesn't track you or measure what you do.")
            } header: {
                Text("In short")
            }
            Section("What Displini stores") {
                Text("Your tasks, reminders, calendars, schedules and settings, and the photos and places you add to tasks and journal entries. We take out of a photo where it was taken.")
                Text("If you connect an email account: its address, and from each email with an event the sender, the subject and the event. The password is in the keychain of your device.")
                Text("Only if you use those features: habits, medication, cycle, food, water, steps, sleep, journal and mood, and your sex, date of birth, height and weight for the goal calculator, the calories you burn, suggestions and a wish on your birthday. Some of this is about your health. We don't receive it, and nobody uses it for ads.")
                #if os(iOS)
                Text("If you turn on Apple Health: your steps, and the food that other apps put there. Workouts and calories burned are only shown, not stored. Turning it off removes that food. Your periods are only read when you tap the button for it on the cycle page, and then belong to your own entries.")
                #endif
                Text("If you make backups of your device, for example with iCloud, your Displini data is part of them.")
            }
            Section("What leaves your device") {
                Text("Only what is listed here, and only when you use it. Whoever receives it can also see your IP address.")
                Text("When you look up a barcode, its number goes to Open Food Facts, a French non-profit.")
                Link("Privacy at Open Food Facts", destination: URL(string: "https://world.openfoodfacts.org/privacy")!)
                Text("When you search for a place, the words you type go to Apple Maps, and so does the place when its map is shown.")
                Text("If you turn on the weather, your device asks the US National Weather Service, a government service in the United States, for the airports in an area of about 200 km around you. The middle of that area is rounded to about 10 km. Displini doesn't keep where you are, and uses it for nothing else.")
                Link("Privacy at the National Weather Service", destination: URL(string: "https://www.weather.gov/privacy")!)
                Text("When you connect an email account, your device signs in at your own email provider and reads new mail there. It never sends, changes or deletes an email, and nothing from your email goes to us.")
                #if os(iOS)
                Text("If you install Displini on your Apple Watch, your plan for seven days goes from your iPhone to your watch, with the names of medication but without your cycle.")
                #endif
                Text("If you share app analytics with developers in your device's settings, Apple sends us crash reports and usage numbers that don't say who you are.")
                Text("The cycle page can make a PDF for your doctor. It goes only to the person or app you share it with.")
                Text("If you email us, we use your address and message only to help you.")
            }
            Section("The AI assistant") {
                Text("You talk to a computer, not to a person, and it can be wrong. It runs on your device with Apple Intelligence. It uses your question and what is planned on your days, but never your medication or cycle. It doesn't change your plan until you tap Add.")
                Text("It also reads the emails of an account you connect, to find events. You decide which ones to add.")
            }
            Section("The food scanner") {
                Text("Apple Intelligence looks at your photo on your device and guesses what is on it. The photo isn't kept and isn't sent anywhere. The guesses can be wrong, and nothing is logged until you tick it and tap Add.")
            }
            Section("Siri and the Share button") {
                Text("When you ask Siri to add a task or to tell what is planned, Apple handles what you say, as with everything you ask Siri. Displini answers on your device. It leaves out your medication and cycle, and only tells your plans when your device is unlocked.")
                Link("Privacy at Siri", destination: URL(string: "https://www.apple.com/legal/privacy/data/en/ask-siri-dictation/")!)
                #if os(iOS)
                Text("What you save with the Share button waits in the keychain of your device until you open Displini. It isn't sent anywhere.")
                #endif
            }
            Section("What Displini asks for") {
                Text("Each of these is your choice, and the rest of the app works without it. You can change it in your device's settings.")
                permission("Notifications", "To remind you.")
                permission("Calendar", "To show your events, and to add or change one when you do. An event you put in a calendar of iCloud, Google or another account also goes to that account.")
                permission("Reminders", "To show them, and to tick them off when you do.")
                permission("Microphone and Speech Recognition", "To write down what you say in your journal. That happens on your device, and the sound isn't kept.")
                permission("Location", "To show the weather, if you turn that on. Your approximate location is enough.")
                #if os(iOS)
                permission("Apple Health", "To show your steps, workouts, calories burned and the food you log in other apps, and to fill in your periods if you ask for that. Displini only reads them, and they don't leave your device.")
                permission("Motion & Fitness", "To count your steps.")
                permission("Camera", "To scan a barcode or a plate of food, which saves no picture, and to take a photo for a task or journal entry.")
                #endif
            }
            #if os(iOS)
            Section("Widgets") {
                Text("Anyone who sees your screen can read a widget. The Today widget only counts your medication and leaves out your cycle. Both have a widget of their own, which shows more.")
            }
            #endif
            Section("Your choices and rights") {
                Text("See and correct everything in the app. Take a copy with Export My Data in Settings. Delete it with Delete All Data. You can undo deleting one thing for a few seconds, except after Delete All Data. We keep nothing, so after that it is gone, except from your own backups and exported files.")
                Text("Deleting the app also deletes its data on that device.")
                Text("If you think we handle your data wrongly, you can complain to the data protection authority of your country. In the Netherlands that is the Autoriteit Persoonsgegevens.")
                Link("Data protection authorities", destination: URL(string: "https://www.edpb.europa.eu/contact/file-a-complaint_en")!)
            }
            Section {
                Text("Displini, Eindhoven, the Netherlands")
                Link("support@displini.com", destination: URL(string: "mailto:support@displini.com")!)
            } header: {
                Text("Who is responsible")
            } footer: {
                Text("Last changed on 2 January 2027.")
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Privacy")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func permission(_ name: LocalizedStringKey, _ reason: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name)
            Text(reason).font(.subheadline).foregroundStyle(Color.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// How the health numbers are worked out, with their sources. App Review asks for this (guideline 1.4.1).
struct SourcesView: View {
    var body: some View {
        CardForm {
            Section {
                Text("Displini gives estimates to help you plan. It is not a medical device and gives no medical advice. Ask a doctor before you decide something about your health.")
            }
            Section("Calories and nutrients") {
                Text("The energy your body uses at rest comes from the Mifflin-St Jeor equation, multiplied by 1.2 to 1.9 for how active you are.")
                source("Mifflin and others, 1990", "https://pubmed.ncbi.nlm.nih.gov/2305711/")
                Text("To lose weight, the goal is at most 500 kcal a day lower, and it doesn't go under 1,200 to 1,500 kcal for that. The British health service calls about 600 kcal less a day safe. To gain weight, it is 300 kcal higher.")
                source("NHS: calorie counting", "https://www.nhs.uk/better-health/lose-weight/calorie-counting/")
                Text("Protein is 1.2 g for each kilo you weigh, or 1.6 g if you want to lose or gain weight. Research on people who exercise advises 1.4 to 2 g. Fat is 30% of the calories, and carbs are the rest.")
                source("Sports nutrition society, 2017", "https://pubmed.ncbi.nlm.nih.gov/28642676/")
            }
            Section("Calories burned") {
                Text("If you use Apple Health, this is the active energy it has for the day, unless the estimate from your steps is higher. Without Apple Health it is always that estimate.")
                Text("The estimate is what your steps use on top of what your body uses at rest. It comes from the walking equation of the American College of Sports Medicine, which is about half a calorie for each kilo and each kilometer on flat ground. A step is counted as 41% of your height, a rule of thumb. Your own number can be a good deal higher or lower.")
                source("The walking equation, in a 2020 study", "https://pmc.ncbi.nlm.nih.gov/articles/PMC7356312/")
            }
            Section("Foods") {
                Text("The foods in the list come from the nutrient database of the US Department of Agriculture. The portions are our own round numbers.")
                source("USDA FoodData Central", "https://fdc.nal.usda.gov/")
                Text("Products with a barcode come from Open Food Facts, where anyone can fill them in, under the Open Database License. They can be wrong, so check the package.")
                source("Open Food Facts", "https://world.openfoodfacts.org/")
            }
            Section("Cycle") {
                Text("The next period is expected after the average length of your last cycles, at most six. The days around it come from your shortest and longest one, with at least 2 days on each side, or 4 after a single cycle. Without a cycle of your own yet, it is 21 to 35 days, which the British health service calls typical.")
                source("NHS: period problems", "https://www.nhs.uk/conditions/periods/period-problems/")
                Text("How much cycles differ comes from a study of more than 600,000 cycles. It was paid for by Natural Cycles, which makes an app for this.")
                source("Bull and others, 2019", "https://pmc.ncbi.nlm.nih.gov/articles/PMC6710244")
                Text("Ovulation is usually 10 to 16 days before the next period. Displini shows 14, which is a rough guess. In reality it differs from person to person and from month to month, so don't use this to prevent or plan a pregnancy.")
                source("NHS: fertility in the menstrual cycle", "https://www.nhs.uk/conditions/periods/fertility-in-the-menstrual-cycle/")
            }
            Section("Water and steps") {
                Text("Displini starts with 2 liters a day. The European Food Safety Authority finds 2 liters enough for women and 2.5 for men, and that includes the water in food.")
                source("EFSA, 2010", "https://www.efsa.europa.eu/en/press/news/nda100326")
                Text("The goal of 10,000 steps is a round number, not medical advice. You can change both goals.")
            }
            Section("Weather") {
                Text("The weather is what the nearest airport last reported, so it can differ from what you see outside. The reports come from the US National Weather Service, which doesn't endorse Displini.")
                source("Aviation Weather Center", "https://aviationweather.gov/")
            }
            Section("Moving color") {
                Text("The moving color behind your current task is based on Paper Shaders, under the Apache License 2.0.")
                source("Powered by Paper Shaders", "https://shaders.paper.design")
                source("Apache License 2.0", "https://www.apache.org/licenses/LICENSE-2.0")
            }
        }
        .formStyle(.grouped)
        .pageLook()
        .navigationTitle("Sources")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func source(_ name: LocalizedStringKey, _ address: String) -> some View {
        Link(name, destination: URL(string: address)!)
    }
}

/// The file that Export My Data makes.
struct ExportedData: FileDocument {
    static let readableContentTypes = [UTType.json]
    let json: Data

    init(json: Data) { self.json = json }

    init(configuration: ReadConfiguration) throws {
        json = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: json)
    }
}
