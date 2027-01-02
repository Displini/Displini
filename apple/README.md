# Displini for Apple devices

A native SwiftUI day planner. One app target runs on iPhone, iPad and Mac, and a second one on Apple Watch.

## Run it

Open `apple/Displini.xcodeproj` in Xcode 26 or later, pick a simulator or "My Mac", and press Run.
To run it on your own iPhone, first choose your team under **Displini target > Signing & Capabilities**.

## Layout

- `DispliniKit/`: the stored models and planner logic, shared by every device. Test it with `swift test`.
- `Displini/`: the app's screens.
- `DispliniWatch/`: the Apple Watch app, which is installed along with the iPhone app. `DispliniWatchUITests/` tests it with a sample day.
- `DispliniWidgets/`: the widgets for the home and lock screen of iPhone and iPad.
- `DispliniShare/`: the Share button in other apps, on iPhone and iPad.
- `AssistantCheck/`: tries the assistant's language model on a Mac, without the app.
- `DispliniUITests/`: adds and completes tasks in a simulator.

## Rules worth knowing

- A task belongs to a calendar day and a wall-clock time, never to an instant (`DayKey`). This keeps tasks in place across time zones.
- Every stored property needs a default value and none may be unique, because iCloud sync requires it.
- Alerts: iOS holds 64 waiting alerts for each app, so `Notifications.reschedule` replaces them all after every change and when the app opens. 40 places are for tasks, medication and other appointments, and 20 for frequent ones such as water.
- Done and Snooze on an alert are carried out by `NotificationDelegate`, also when they start the app in the background. A snooze is a `Snooze` in the settings of this device, and `Reminder.nextAlerts` puts it back in the plan for as long as its task is there and not done. All-day tasks share one alert a day, at the wake-up time of that day.
- A tracker puts things on a day through `TrackerItem`. The timeline, calendar, day progress and assistant all read those, so a new tracker only has to add its items in `TrackerData.items(on:)`.
- The assistant never sees medication, cycle entries or journal texts. `AssistantSnapshot` decides what it reads.
- The assistant only proposes. `ProposalMaker` checks what the language model asked for against the planner: it corrects days and times the person typed, keeps invented times out of busy hours, and finds the task that is meant. Put such rules there and not in the prompt, because a small model follows them only sometimes.
- `TypedDetails` reads a day, time, length and repeat in the title of a new task, in New Task and in the quick field on Reminders, in English and everyday Dutch and by rules, at each letter. It leaves a title alone when in doubt, unlike `SpokenTime`, which reads whole requests for the assistant. `TypedMarks` draws the marks behind the field with the same font, so change both together. A moment after typing stops, or when the keyboard closes, the found words move out of the title into the buttons below it (`takeOut`), and the × puts them back.
- `swift run` in `AssistantCheck/` asks the real model a list of questions, on a Mac with Apple Intelligence. Run it after a change to the prompt.
- `-noLanguageModel` is a launch argument that acts like a device without Apple Intelligence, for the UI tests.
- On iPhone and iPad the four tabs are pages, so all of them stay alive next to each other. Anything that must happen on one tab only can't rely on `onAppear`. They sit in a horizontal `ScrollView`, because a paged `TabView` crashed when an iPad rotated.
- `Color("AccentText")` is the brand blue for text. The accent color itself is too light to read on a light page.
- Photos are `TaskPhoto`s that name their task by id. Delete a task with `ModelContext.remove`, and insert a detached copy with `insert(_:withPhotosOf:)`. `PhotoFile.shrunk` makes them smaller and takes out where they were taken.
- Delete anything a person made with `ModelContext.remove` or `deleteWithUndo`, which take its photos along and offer Undo. The copy for that is made with `copyForMove()`, and `Deletions` keeps it in memory for 8 seconds (30 with VoiceOver or Switch Control), never in the database. A sheet in which something can be deleted needs `.offersUndo()`. `-undoSeconds 600` is a launch argument for the UI tests.
- Searching a place sends the typed text to Apple Maps. Nothing asks where the person is.
- `AppSearch` searches everything that someone wrote down. A new model with text needs a part there. Results hold copies and an id, because what they are about can be deleted while they are on screen. Cycle entries are left out on purpose.
- Widgets never open the task database. `WidgetUpdates.write` makes a small summary in an app group after each save, and what someone ticks off waits there until the app opens. An alert for that task can therefore still go off.
- Siri, Shortcuts and Spotlight use the intents in `Siri.swift`, which run in the app without a screen. They need no paid account. A sentence can't hold free words, so Siri asks what to add, and `SpokenTask` reads the answer. Siri can't ask back after that, so what isn't clear stays in the title. Every sentence has to name the app. The reminders schema of iOS 27 would allow free sentences, but Siri AI isn't on iPhone in the EU yet.
- The Share button can't open the task database either. It leaves a `SharedItem` in a shared part of the keychain (`SharedInbox`), and `SharedItems.add` makes it a task when the app opens. An app group would need registering, and a build without the widgets has none. Keep the app's own keychain group first in both entitlements files: new mail passwords go to the first one.
- The cycle page only estimates and never diagnoses. It shows no fertile days and gives no help with getting or avoiding a pregnancy, because that can make the app a medical device in the EU. `CycleForecast`, `CyclePattern` and `CycleSummary` are in `Cycle.swift`. What someone logged and the general advice in `CycleInfoView` stay apart on purpose. Everything on this page is part of the free version.
- Anyone can see a home screen, so the Today widget only counts medication and leaves out the cycle. Both have a widget of their own, which someone adds on purpose. `WidgetUpdates` decides this.
- Because the app has an app group, SwiftData would by itself open a new and empty database there. `PlannerStore` therefore names the place of the database.
- Give feedback through `Haptics.play`, which follows the setting.
- A `Habit` is not a `TrackerItem`: it has no time and doesn't count for the day's ring. `HabitLog` works out its days and streak from the entries (`day@count/goal`), so a streak is never stored. A change of plan or goal counts from that day on, and earlier days keep the plan and goal they had. Streaks are kind on purpose: rest days, breaks and today never end one, and there are no points and nothing to lose besides the number itself.
- Email is read over IMAP, straight from the device to the mail server, with an app password from the keychain. The inbox is opened read-only. Nothing from an email reaches a day until the person taps Add, and a date found by the language model counts only if the email itself contains it (`DateMentions`). Without the model, `AppointmentFinder` finds appointments by rules.
- `-sampleMail` is a launch argument that replaces every mail server with a sample one. Sign in as `sample@example.com` with the password `sample`. It exists only in debug builds.
- `-sampleHealth` does the same for Apple Health, and skips Apple's question. A build for a real iPhone without the widgets has to be signed with `DispliniWithoutWidgets.entitlements`: with no entitlements at all, Apple Health can't be turned on.
- Add `-showsWelcome` to `-resetData` to start with the welcome screens.
- `TryOut` holds what is only for versions to try out: the look-only sign-in step, and opening the welcome screens once more after an update (raise `TryOut.welcomeRound`). It is on in debug builds and in a release build made with `SWIFT_ACTIVE_COMPILATION_CONDITIONS=TRYOUT`. Build for the App Store without that flag.
- The welcome screens (`WelcomeView`) ask one thing at a time, and only about what someone picks. They store the answers only at the end (`WelcomeAnswers`). Settings opens them again, so they never overwrite what someone has. In a version to try out they act as for a new person then, and store only what someone doesn't have yet. `WelcomePlan` shows what the answers add up to, with the week worked out by `WeekPlan` in DispliniKit. A new feature needs a place in `WelcomeAnswers.choices` and a question in `FeatureQuestion`, and a change to a tab may need one in `TabTour`.
- Connected calendars come from EventKit, which has every account in the device's settings (iCloud, Google, Outlook), so Displini needs no sign-in of its own. Turning one off hides its events everywhere. A `TaskCalendar` is made in Displini and groups tasks; turning it off hides them on the Calendar tab only.
- Everything from a connected calendar is on To Do until the person turns off a calendar or a single event there (`ToDoEventsView`). `CalendarStore.entries(on:)` still returns it, so the Calendar tab and the assistant see it.
- `ReminderStore` reads Apple's Reminders app and only ever changes whether a reminder is done. Giving one a day makes a `PlannerTask` that stands in for it. The `ReminderLink` between the two stays in this device's settings, because the identifier means nothing on another one, and it decides which of the two follows the other.
- A meal's calories follow from its amount: `Meal.setGrams` works them out from what is in 100 grams. A meal with only typed calories has `portionGrams` 0. The foods in `FoodLibrary` come from the public USDA database (SR28), with Dutch names to search by.
- A meal time within 45 minutes of a break at work or school is shown in that break (`MealBreak`, `TrackerItem.with(meal:)`), as one thing with a Log button. Logging finishes the break.
- A `SavedMeal` holds copies of what was eaten together, so changing or deleting a meal or an own food doesn't change it. The food page offers the two newest for a meal that is still empty.
- Drinks are meals with `isDrink`, counted in milliliters and shown in a section of their own. Entries from before that are recognized by their name.
- Calories burned come from Apple Health or are an estimate from the steps of the day (`WalkingEnergy`), whichever is higher. They are never added up, and never change the goal: the goal calculator already counts how active someone is.
- A barcode is looked up in Open Food Facts, which gets only the number. Its license (ODbL) asks to name the source, so keep that text in `BarcodeView`. They ask for a User-Agent that names the app, and allow 15 lookups a minute, and never search while typing.
- The food scanner (`FoodScanView`) uses Apple's model on the device, and needs iOS 27 and Apple Intelligence. Only Xcode 27 compiles that part. Measured with `FoodCheck` on 25 photos: 34 of 55 foods right, 12 close, 11 invented, and useless weights. So nothing is ticked at the start, the portions are our own, and `FoodGuess` turns a name into a food from the list. `-sampleFoodScan` replaces the photo and the model in debug builds.
- A meal time on To Do is done when something is logged for it, so it can't be ticked off by itself. What someone fills in for the goal calculator is in `Setting` and stays on the device.
- `PrivacyView` is the app's privacy policy. When a feature sends something, stores it elsewhere or asks for another permission, change that text and its date in the same pull request.
- `TermsView` holds the terms of use, which are also the license agreement for the App Store. Apple's minimum terms have to stay in it, and App Store Connect needs the same text.
- Health advice and numbers need a source in `SourcesView`, because App Review asks for it (guideline 1.4.1).
- Every stored model is `Exportable` (`DataExport.swift`), for Export My Data. A test fails when a model or property is missing.
- The Apple Watch has no store of its own. The iPhone sends it a `WatchPlan` with the coming week, and the watch sends back `WatchTick`s, which `WatchLink` applies like a tap in the app. A tick waits on the watch until a plan comes back that has it, so it also works while the iPhone is away. This needs no paid account, and iCloud sync must leave the watch out.
- The Watch simulator doesn't support `transferUserInfo`, the queue for when the iPhone is out of reach. Test that on a real watch.
- With Xcode 27.3 a watch simulator may never reach its iPhone, because the simulators don't start Apple's `appconduitd`. Restarting them doesn't help; turning that service on by hand in both does.
- `-resetData` is a launch argument that deletes all data and settings. It exists only in debug builds, for the UI tests.

## Plan

1. **To Do**: day timeline, add, edit, complete, repeat, checklists, alerts. Built.
2. **Reminders**: things without a day, and unfinished tasks from earlier days. Built.
3. **Calendar**: a month with tasks and Apple Calendar events. Built.
4. **AI**: on every device it tells what is left and when there is time, plans reminders and missed tasks, and reads a typed line such as "Dentist tomorrow 14:00". Where Apple Intelligence is available it also answers free questions, and proposes to add, move, finish or delete. Built.
5. **Trackers**: work, school, cycle, medication, water, food, sport, sleep and journal, with statistics and settings. Built.
6. **Events from email**: suggests appointments, reservations, tickets and online meetings (Teams, Zoom, Google Meet, Webex) from Gmail, iCloud, Yahoo, Ziggo, KPN and other IMAP inboxes. Built. Outlook signs in on Microsoft's own page and is read with Microsoft Graph (`Mail.Read` only). Its button shows once the app's registration number is in `MicrosoftAccount.clientID`.
7. **Widgets**: Today, Reminders, Calendar and AI for the tabs, and Water, Food, Medication, Cycle and Journal for the trackers. Steps has none, because the app only reads them while it is open. Built.
8. **Siri and the Share button**: adds tasks and tells what is planned, and saves links and text from other apps. Built.
9. **Sync**: the same tasks on every device through iCloud. Written and off, because it needs a paid Apple Developer account. See below.
10. **Apple Watch**: tasks of today and tomorrow, and ticking them off. It gets them from the iPhone, without iCloud. Built, not tried on a real watch yet.
11. **TestFlight and the App Store.** Needs the same paid account.
12. **Web**.

## Sync

`DispliniSchema` says what syncs and what never leaves the device. Health information never does: Apple's App Review Guidelines (5.1.3) don't allow it in iCloud. The mail password stays in the device's keychain, and settings stay with the device.

Without sync, everything is in `default.store`. Sync needs two files, so on the first launch with sync on `PlannerStore` copies everything to `Synced.store` and `Local.store`, and leaves `default.store` as it was. A new model goes in `DispliniSchema.synced` or `.local`, and a new property in its `copyForMove()`. The tests fail when one is forgotten. `-splitStore` is a launch argument for debug builds that uses the two files without iCloud, apart from the usual data.

Turning it on, with a paid Apple Developer account:

1. In Xcode, under **Displini target > Signing & Capabilities**, choose the paid team. Add **iCloud** with **CloudKit** and the container `iCloud.com.displini.app`, and **Background Modes** with **Remote notifications**. Xcode adds Push Notifications along with CloudKit.
2. Set `CloudSync.container` to `"iCloud.com.displini.app"`. Never do this without step 1, because the app would crash.
3. Run the app on two devices with the same iCloud account. Check adding, changing, finishing and deleting a task, both online and after being offline. Also check signing out of iCloud and back in, and that alerts follow a change from the other device.
4. In the [CloudKit Console](https://icloud.developer.apple.com), check that no health or mail records are there, then deploy the schema to production. TestFlight and the App Store use production. After that, record types and fields can only be added, never renamed or removed.
5. Update the privacy text on the App Store page and the website.

The link between a task and a reminder in Apple's Reminders app stays on the device (`Setting.reminderLinks`), so another device shows that reminder next to its task. Decide in step 3 what to do about it.

If two devices change the same task while offline, the last change to reach iCloud can win. That includes ticking off two different days of one repeating task.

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
| Photos, locations | Rebuilt. Places are searched in Apple Maps or typed, and open in Apple Maps. Photos open full screen |
| Sleep, water, medication, cycle, food, sport, journal, work and school trackers | Rebuilt, on the timeline, calendar and alerts. Missing: separate classes with a time and room |
| Statistics, features menu, dark mode, week start, confetti | Rebuilt |
| Quote and affirmation of the day | Rebuilt and on by default, only on today. Quotes without a sure source are left out |
| Start up and wind down | Rebuilt, with activities that have their own length, color and note, and a note in the wind down that goes to the journal |
| Weather | New. An emoji at the top of today, off until turned on in Settings. Reads the report of the nearest airport from aviationweather.gov (public domain, no key). WeatherKit would be better, but needs the paid account |
| Steps | New. Reads the iPhone's own count (Motion & Fitness, which needs no paid account), and steps can be added by hand. With Apple Health on (`HealthStore`, which only reads and works on a free account), steps from an Apple Watch and workouts come along |
| Accent colors, app icons, defaults for new tasks | New, in Settings. Use `Color.brand`, not `accentColor`. An icon needs an `AppIcon-…` and an `Icon-…` in the asset catalog, a case in `AppIcon`, and its name in the build setting for alternate icons |
| Calendar week and list views, welcome screens | Rebuilt. The day view is the To Do tab. The welcome screens ask for sex and date of birth, which can be skipped, and not for height or weight |
| Profile, language, time zone, metric or imperial settings | The device decides these, or they need an account |
| Look: bottom bar with +, bar with times and stripes for missed tasks, day progress, sleep markers | Rebuilt |
| Demo login, canned AI replies, seeded test tasks | Dropped |
| AI story, alarm button, temperature unit, task source tags | Not carried over. They had no effect in the web app, or no server behind them |
