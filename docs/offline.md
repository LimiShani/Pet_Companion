# Without a connection

What the app does when the phone is offline or the server does not answer.
In short: it opens and shows the last things the server sent; nothing can be
changed until the server answers.

## What opens

| Kept on the phone | Where it is read |
|---|---|
| The account's permissions | `lib/access/access_repository.dart` |
| The pets | `lib/services/pets/data/supabase_pets_repository.dart` |
| Care settings, the day's plan and its answers | `lib/services/care/`, `lib/services/pet_records/` |
| Records, medicines, weights and journal, followed problems, vets, the emergency card | `lib/services/pet_records/data/supabase_health_repository.dart` |

Community, Outside, Store, Budget and photos not seen before need a
connection. Find a vet has its own saved copy of the directory.

A line above every page says so: "No connection. Showing what was saved at
14:20. Tap to try again." (`lib/platform/offline_banner.dart`).

## The rules (`OfflineStore`, `lib/platform/offline_store.dart`)

- **The server's answer always wins.** The kept copy is used only when there
  is no answer: no connection, a deadline, a gateway error
  (`isConnectionFailure`). A refusal by the database or by Auth is an answer
  and is never covered by the copy.
- **Nothing is changed offline.** A write goes to the server only and fails
  with its usual message. A write the server confirmed also corrects the kept
  copy, so a dose already given never looks open again. The one exception is
  a press outside the app: **Done** on a reminder and **Fed** on the Today
  widget wait in a queue on the phone for up to 48 hours ([today.md](today.md)).
- **Short waits.** With a copy to show, the app waits six seconds for the
  server, and two once the connection is known to be gone.
- **Thirty days.** An older copy is not shown.
- **One account.** The copy goes at sign-out, when another account signs in,
  and when a permission is taken away; a deleted pet's lists go with the pet.
- **No backups.** The app's data stays out of Android's cloud backup and
  phone-to-phone transfer (`allowBackup=false`, `dataExtractionRules`).

To keep a new list: read it through `OfflineStore.read`, and call `put` /
`remove` after each confirmed write.

## Lost answers (`CreateOnce`, `lib/platform/create_once.dart`)

A request can fail after the server stored the row. The id of a new row is
therefore chosen on the phone, and after a failure without an answer the app
looks for that id before it says "not sent". Saving the same thing again
within ten minutes uses the same id, which the database accepts once. Posts,
comments, chat messages, health records, documents, expenses and basket items
are created this way, so a bad connection no longer makes a second post or a
record without its file.

Every request has a deadline: 20 seconds, 120 for a file
(`lib/platform/timeout_client.dart`).

## Long lists (`allRows`, `lib/platform/all_rows.dart`)

The server cuts an answer at 1,000 rows without saying so. Lists that can
grow past that (health records, weights and journal, expenses) are read page by
page; their order must end with the id, so no row falls between two pages.
