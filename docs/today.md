# Today: the list, the widget and the joined reminders

Home's first card is the day of every pet. This page covers how it stays
short, the widget that shows it on the phone's home screen, and the reminders
that ring once for several pets. The design rules behind it are in
[design_rules.md](design_rules.md), "Lists that grow".

## The list

Code: `lib/services/today/today_logic.dart`, `lib/features/today/today_card.dart`.

- **Four rows still to do** (`todayOpenRows`). The rest fold into one line per
  group: "3 more from earlier", "4 more later today", "2 for when you have
  time", "5 done". A single row is never folded.
- **A dose is never hidden while it waits**: one that is due, or due within
  the hour (`todayDoseAhead`), shows on top of the four.
- **Several pets, one row.** The same meal, walk or routine (same kind and
  name, up to an hour apart, `todayMergeWindow`) is one row with one tick for
  all; tapping the row shows each pet. Medicines never share a row.
- **Undo** within an hour; a shared row takes back all of its answers or none.
- **One pet's plan does not load:** the others' rows stay, and a line says
  "Could not load Soya. Tap to try again."

## The Android widget

Resizable, 4x2 to start with. It shows today's meals, walks, routines and
doses, how many are done, and a **Fed** button for the next meal that is late
or due within the hour. There is no iPhone widget yet.

```
Today list ─> TodayWidgetSnapshot (JSON, already worded in the app's language)
           ─> home_widget preferences ─> TodayWidgetProvider.kt draws it
Fed ─> the same queue as a reminder's Done ─> recorded at once while the app
       runs, else on its next start (within 48 hours)
```

- The widget draws only what it is given. It decides two things itself,
  because they change with the clock: which rows are late, and which meal
  Fed is for.
- It redraws without the app when a row becomes late, when a meal comes
  within the hour and at midnight, when yesterday's list is no longer shown.
- It follows the app's reading direction, not the phone's.
- Signed out, it says "Sign in to WeGotPets to see your pets' day".

Code: `lib/platform/home_widget/`,
`android/app/src/main/kotlin/com/limi/pet_companion/TodayWidgetProvider.kt`.

## Joined reminders

Code: `lib/notifications/joined_reminders.dart`.

- The same meal or walk of several pets, up to 30 minutes apart
  (`joinWindow`), rings once, at the first one's time: "Dinner for Soya and
  Kelly". A pet whose own time is later is named with it: "Kelly's is at
  19:30".
- **All done** answers for every pet in it. Feeding only one of them keeps
  the reminder for the pets still waiting.
- A medicine never joins: each dose rings alone, at its own time.
- Every pet still has its own plan underneath; the joining happens in the
  last step before the phone.

## Tests

`test/today/` (logic, merged rows, a plan that does not load, the widget, the
fit at 320 px) and `test/notifications/joined_reminders_test.dart`.
