# Displini for Apple devices

A native SwiftUI day planner. One app target runs on iPhone, iPad and Mac.

## Run it

Open `apple/Displini.xcodeproj` in Xcode 26 or later, pick a simulator or "My Mac", and press Run.
To run it on your own iPhone, first choose your team under **Displini target > Signing & Capabilities**.

## Layout

- `DispliniKit/`: the stored models and planner logic, shared by every device. Test it with `swift test`.
- `Displini/`: the app's screens.
- `DispliniWidgets/`: the widgets for the home and lock screen of iPhone and iPad.
- `AssistantCheck/`: tries the assistant's language model on a Mac, without the app.
- `DispliniUITests/`: adds and completes tasks in a simulator.

## Rules worth knowing

- A task belongs to a calendar day and a wall-clock time, never to an instant (`DayKey`). This keeps tasks in place across time zones.
- Every stored property needs a default value and none may be unique, because iCloud sync requires it.
- Alerts: iOS holds 64 waiting alerts for each app, so `Notifications.reschedule` replaces them all after every change and when the app opens. 40 places are for tasks, medication and other appointments, and 20 for frequent ones such as water.
- A tracker puts things on a day through `TrackerItem`. The timeline, calendar, day progress and assistant all read those, so a new tracker only has to add its items in `TrackerData.items(on:)`.
- The assistant never sees medication, cycle entries or journal texts. `AssistantSnapshot` decides what it reads.
- The assistant only proposes. `ProposalMaker` checks what the language model asked for against the planner: it corrects days and times the person typed, keeps invented times out of busy hours, and finds the task that is meant. Put such rules there and not in the prompt, because a small model follows them only sometimes.
- `swift run` in `AssistantCheck/` asks the real model a list of questions, on a Mac with Apple Intelligence. Run it after a change to the prompt.
- `-noLanguageModel` is a launch argument that acts like a device without Apple Intelligence, for the UI tests.
- On iPhone and iPad the four tabs are pages, so all of them stay alive next to each other. Anything that must happen on one tab only can't rely on `onAppear`. They sit in a horizontal `ScrollView`, because a paged `TabView` crashed when an iPad rotated.
- `Color("AccentText")` is the brand blue for text. The accent color itself is too light to read on a light page.
- Widgets never open the task database. `WidgetUpdates.write` makes a small summary in an app group after each save, and what someone ticks off waits there until the app opens. An alert for that task can therefore still go off.
- Anyone can see a home screen, so the Today widget only counts medication and leaves out the cycle. Both have a widget of their own, which someone adds on purpose. `WidgetUpdates` decides this.
- Because the app has an app group, SwiftData would by itself open a new and empty database there. `makeContainer` therefore names the place of the database.
- Give feedback through `Haptics.play`, which follows the setting.
- Email is read over IMAP, straight from the device to the mail server, with an app password from the keychain. The inbox is opened read-only. Nothing from an email reaches a day until the person taps Add, and a date found by the language model counts only if the email itself contains it (`DateMentions`). Without the model, `AppointmentFinder` finds appointments by rules.
- `-sampleMail` is a launch argument that replaces every mail server with a sample one. Sign in as `sample@example.com` with the password `sample`. It exists only in debug builds.
- Add `-showsWelcome` to `-resetData` to start with the welcome screens.
- Connected calendars come from EventKit, which has every account in the device's settings (iCloud, Google, Outlook), so Displini needs no sign-in of its own. Turning one off hides its events everywhere. A `TaskCalendar` is made in Displini and groups tasks; turning it off hides them on the Calendar tab only.
- Everything from a connected calendar is on To Do until the person turns off a calendar or a single event there (`ToDoEventsView`). `CalendarStore.entries(on:)` still returns it, so the Calendar tab and the assistant see it.
- `ReminderStore` reads Apple's Reminders app and only ever changes whether a reminder is done. Giving one a day makes a `PlannerTask` with its `reminderID`, which then stands in for it. `ReminderLink` decides which of the two follows the other.
- `-resetData` is a launch argument that deletes all data and settings. It exists only in debug builds, for the UI tests.

## Plan

1. **To Do**: day timeline, add, edit, complete, repeat, checklists, alerts. Built.
2. **Reminders**: things without a day, and unfinished tasks from earlier days. Built.
3. **Calendar**: a month with tasks and Apple Calendar events. Built.
4. **AI**: on every device it tells what is left and when there is time, plans reminders and missed tasks, and reads a typed line such as "Dentist tomorrow 14:00". Where Apple Intelligence is available it also answers free questions, and proposes to add, move, finish or delete. Built.
5. **Trackers**: work, school, cycle, medication, water, food, sport, sleep and journal, with statistics and settings. Built.
6. **Events from email**: suggests appointments, reservations, tickets and online meetings (Teams, Zoom, Google Meet, Webex) from iCloud, Gmail and other IMAP inboxes. Built. Outlook needs an app registration at Microsoft first.
7. **Widgets**: Today, Reminders, Calendar and AI for the tabs, and Water, Food, Medication, Cycle and Journal for the trackers. Steps has none, because the app only reads them while it is open. Built.
8. **Sync**: the same tasks on every device through iCloud. Needs a paid Apple Developer account.
9. **Apple Watch**: today's tasks and marking them done. Comes after sync, because without it the Watch has nothing to show.
10. **TestFlight and the App Store.** Needs the same paid account.
11. **Web**.

## What carries over from the web app

The screens are in the `frontend-todo` branch.

| Web app | Here |
| --- | --- |
| Timeline, free time, overlap handling, progress through the day | Rebuilt in `Timeline.swift` and `DayView.swift` |
| Task fields: emoji, color, notes, start, length, alert | Rebuilt in `PlannerTask.swift` |
| Brand colors and logo | Reused |
| Repeating tasks, checklists, importance, reminders inbox, month calendar | Rebuilt |
| Google and Microsoft import | Through the accounts on the device, under Calendars |
| Photos, locations | Later |
| Sleep, water, medication, cycle, food, sport, journal, work and school trackers | Rebuilt, on the timeline, calendar and alerts |
| Statistics, features menu, dark mode, week start, confetti, quote, affirmations | Rebuilt |
| Steps | New. Reads the iPhone's own count (Motion & Fitness, which needs no paid account), and steps can be added by hand. The Health app would add steps from an Apple Watch |
| Accent colors, app icons, defaults for new tasks | New, in Settings. Use `Color.brand`, not `accentColor`. An icon needs an `AppIcon-…` and an `Icon-…` in the asset catalog, a case in `AppIcon`, and its name in the build setting for alternate icons |
| Calendar week and list views, welcome screens | Rebuilt. The day view is the To Do tab. The welcome screens don't ask for gender, birth date, height or weight, because nothing uses them |
| Profile, language, time zone, metric or imperial settings | The device decides these, or they need an account |
| Look: bottom bar with +, bar with times and stripes for missed tasks, day progress, sleep markers | Rebuilt |
| Demo login, canned AI replies, seeded test tasks | Dropped |
