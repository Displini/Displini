# Displini for Apple devices

A native SwiftUI day planner. One app target runs on iPhone, iPad and Mac.

## Run it

Open `apple/Displini.xcodeproj` in Xcode 26 or later, pick a simulator or "My Mac", and press Run.
To run it on your own iPhone, first choose your team under **Displini target > Signing & Capabilities**.

## Layout

- `DispliniKit/`: the task model and planner logic, shared by every device. Test it with `swift test`.
- `Displini/`: the app's screens.
- `DispliniUITests/`: adds and completes tasks in a simulator.

## Rules worth knowing

- A task belongs to a calendar day and a wall-clock time, never to an instant (`DayKey`). This keeps tasks in place across time zones.
- Every `PlannerTask` property needs a default value and none may be unique, because iCloud sync requires it.
- Alerts: iOS holds 64 waiting alerts for each app, so `Notifications.reschedule` replaces them all with the soonest 60 after every change and when the app opens.
- `-resetData` is a launch argument that deletes all tasks. It exists only in debug builds, for the UI tests.

## Plan

1. **To Do**: day timeline, add, edit, complete, repeat, checklists, alerts. Built.
2. **Reminders**: things without a day, and unfinished tasks from earlier days. Built.
3. **Calendar**: a month with tasks and Apple Calendar events. Built.
4. **Onboarding, settings and widgets.**
5. **Sync**: the same tasks on every device through iCloud. Needs a paid Apple Developer account.
6. **Apple Watch**: today's tasks and marking them done. Comes after sync, because without it the Watch has nothing to show.
7. **TestFlight and the App Store.** Needs the same paid account.
8. **Web**, then health tracking and AI, one at a time.

## What carries over from the web app

The screens are in the `frontend-todo` branch.

| Web app | Here |
| --- | --- |
| Timeline, free time, overlap handling, progress through the day | Rebuilt in `Timeline.swift` and `DayView.swift` |
| Task fields: emoji, color, notes, start, length, alert | Rebuilt in `PlannerTask.swift` |
| Brand colors and logo | Reused |
| Repeating tasks, checklists, importance, reminders inbox, month calendar | Rebuilt |
| Photos, locations, quick add, Google and Microsoft import | Later |
| Sleep, water, medication, cycle, journal, work and school trackers | Later, one at a time |
| Demo login, canned AI replies, seeded test tasks | Dropped |
