# Displini for Apple devices

A native SwiftUI day planner. One app target runs on iPhone, iPad and Mac.

## Run it

Open `apple/Displini.xcodeproj` in Xcode 26 or later, pick a simulator or "My Mac", and press Run.
To run it on your own iPhone, first choose your team under **Displini target > Signing & Capabilities**.

## Layout

- `DispliniKit/`: the stored models and planner logic, shared by every device. Test it with `swift test`.
- `Displini/`: the app's screens.
- `DispliniUITests/`: adds and completes tasks in a simulator.

## Rules worth knowing

- A task belongs to a calendar day and a wall-clock time, never to an instant (`DayKey`). This keeps tasks in place across time zones.
- Every stored property needs a default value and none may be unique, because iCloud sync requires it.
- Alerts: iOS holds 64 waiting alerts for each app, so `Notifications.reschedule` replaces them all after every change and when the app opens. 40 places are for tasks, medication and other appointments, and 20 for frequent ones such as water.
- A tracker puts things on a day through `TrackerItem`. The timeline, calendar, day progress and assistant all read those, so a new tracker only has to add its items in `TrackerData.items(on:)`.
- The assistant never sees medication or cycle entries.
- On iPhone and iPad the four tabs are pages, so all of them stay alive next to each other. Anything that must happen on one tab only can't rely on `onAppear`. They sit in a horizontal `ScrollView`, because a paged `TabView` crashed when an iPad rotated.
- `Color("AccentText")` is the brand blue for text. The accent color itself is too light to read on a light page.
- Give feedback through `Haptics.play`, which follows the setting.
- Add `-showsWelcome` to `-resetData` to start with the welcome screens.
- The welcome screens (`WelcomeView`) ask about each feature and store the answers only at the end (`WelcomeAnswers`). Settings opens them again, so they never overwrite what someone has. A new feature needs a question in `FeatureQuestion`, and a change to a tab may need one in `TabTour`.
- Connected calendars come from EventKit, which has every account in the device's settings (iCloud, Google, Outlook), so Displini needs no sign-in of its own. Turning one off hides its events everywhere. A `TaskCalendar` is made in Displini and groups tasks; turning it off hides them on the Calendar tab only.
- Everything from a connected calendar is on To Do until the person turns off a calendar or a single event there (`ToDoEventsView`). `CalendarStore.entries(on:)` still returns it, so the Calendar tab and the assistant see it.
- `ReminderStore` reads Apple's Reminders app and only ever changes whether a reminder is done. Giving one a day makes a `PlannerTask` that stands in for it. The `ReminderLink` between the two stays in this device's settings, because the identifier means nothing on another one, and it decides which of the two follows the other.
- A meal's calories follow from its amount: `Meal.setGrams` works them out from what is in 100 grams. A meal with only typed calories has `portionGrams` 0. The foods in `FoodLibrary` come from the public USDA database (SR28), with Dutch names to search by.
- A barcode is looked up in Open Food Facts, which gets only the number. Its license (ODbL) asks to name the source, so keep that text in `BarcodeView`. They ask for a User-Agent that names the app, and allow 15 lookups a minute, and never search while typing.
- A meal time on To Do is done when something is logged for it, so it can't be ticked off by itself. What someone fills in for the goal calculator is in `Setting` and stays on the device.
- `PrivacyView` is the app's privacy policy. When a feature sends something, stores it elsewhere or asks for another permission, change that text and its date in the same pull request.
- Health advice and numbers need a source in `SourcesView`, because App Review asks for it (guideline 1.4.1).
- Every stored model is `Exportable` (`DataExport.swift`), for Export My Data. A test fails when a model or property is missing.
- `-resetData` is a launch argument that deletes all data and settings. It exists only in debug builds, for the UI tests.

## Plan

1. **To Do**: day timeline, add, edit, complete, repeat, checklists, alerts. Built.
2. **Reminders**: things without a day, and unfinished tasks from earlier days. Built.
3. **Calendar**: a month with tasks and Apple Calendar events. Built.
4. **AI**: plans reminders into free time on every device, and chats through Apple's on-device model where Apple Intelligence is available. Built.
5. **Trackers**: work, school, cycle, medication, water, food, sport, sleep and journal, with statistics and settings. Built.
6. **Widgets**.
7. **Sync**: the same tasks on every device through iCloud. Needs a paid Apple Developer account.
8. **Apple Watch**: today's tasks and marking them done. Comes after sync, because without it the Watch has nothing to show.
9. **TestFlight and the App Store.** Needs the same paid account.
10. **Web**.

## What carries over from the web app

The screens are in the `frontend-todo` branch.

| Web app | Here |
| --- | --- |
| Timeline, free time, overlap handling, progress through the day | Rebuilt in `Timeline.swift` and `DayView.swift` |
| Task fields: emoji, color, notes, start, length, alert | Rebuilt in `PlannerTask.swift`. Missing: more than one alert, and the warning about overlap before saving (the timeline marks overlap afterwards) |
| Brand colors and logo | Reused |
| Repeating tasks, checklists, importance, reminders inbox, month calendar | Rebuilt, with a flag and a filter for what is important |
| Quick add | Rebuilt as "Saved tasks" in New Task |
| Google and Microsoft import | Through the accounts on the device, under Calendars |
| Photos, locations | Later |
| Sleep, water, medication, cycle, food, sport, journal, work and school trackers | Rebuilt, on the timeline, calendar and alerts. Missing: separate classes with a time and room |
| Statistics, features menu, dark mode, week start, confetti | Rebuilt |
| Quote and affirmation of the day | Rebuilt and on by default, only on today. Quotes without a sure source are left out |
| Start up and wind down | Rebuilt, with activities that have their own length, color and note, and a note in the wind down that goes to the journal |
| Steps | New. Reads the iPhone's own count (Motion & Fitness, which needs no paid account), and steps can be added by hand. The Health app would add steps from an Apple Watch |
| Accent colors, app icons, defaults for new tasks | New, in Settings. Use `Color.brand`, not `accentColor`. An icon needs an `AppIcon-…` and an `Icon-…` in the asset catalog, a case in `AppIcon`, and its name in the build setting for alternate icons |
| Calendar week and list views, welcome screens | Rebuilt. The day view is the To Do tab. The welcome screens don't ask for gender, birth date, height or weight, because nothing uses them |
| Profile, language, time zone, metric or imperial settings | The device decides these, or they need an account |
| Look: bottom bar with +, bar with times and stripes for missed tasks, day progress, sleep markers | Rebuilt |
| Demo login, canned AI replies, seeded test tasks | Dropped |
| AI story, alarm button, temperature unit, task source tags | Not carried over. They had no effect in the web app, or no server behind them |
