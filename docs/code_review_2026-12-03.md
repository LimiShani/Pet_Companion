# WeGotPets code review and clean-up — 3 December 2026

Reviewed: `main` at `d795de7` (Flutter 3.50.1), in the worktree
`pet_companion_worktrees/cleanup-review`, branch `chore/cleanup-review`.
Method: an import-graph reachability scan from `lib/main.dart`, an asset and
dependency usage scan, `tool/find_unused_strings.py`, pattern scans (undisposed
controllers, swallowed errors, `ref.read` in `build`, awaits in loops,
full-size image decodes, unbounded queries), reading of the flagged code, and
the live project's Supabase security and performance advisors (read-only).

Baseline before the changes: `flutter analyze` clean, 2,052 tests passing.

## Status on 28 December 2026

| Finding | State |
|---|---|
| P1 heavy drawings | Smaller: 2.4 MB became 1.0 MB. Not precompiled yet |
| P2 health lists without a limit | Read page by page, so nothing is cut at 1,000 rows, and kept on the phone. Still the whole list, not a window |
| P5 chat reactions | Newest first |
| P6 foreign keys without an index | Added in 0044 |
| D4 a stored document losing its file | Fixed: the file is removed only when the server says no row uses it |
| P3, P4, D1, D2, D3, D5 | Open |

## Done in this branch

| Change | Why | Size |
|---|---|---|
| Deleted 101 one-line "compatibility export" files under `lib/features/**` and pointed their 78 importers (almost all tests) at the canonical files in `lib/services/` and `lib/presentation/` | Left from the 5 October move; every feature branch that relied on them is merged. 45 were imported by nothing at all | −101 files |
| Deleted `lib/widgets/placeholder_screen.dart` and its string `placeholderComingSoon` | No tab uses the placeholder any more | −58 lines |
| Deleted `tool/service_extraction.json` | One-off map of the October move; nothing reads it | −74 entries |
| Removed the `google_fonts` dependency and its setup from 122 test files | The app bundles Nunito and Fredoka (`lib/theme/app_fonts.dart`) and never imports `google_fonts`; the tests switched off a fetch that never happens | −1 package, −~600 lines |
| Removed the unused string `heroWith` (household) | The badge on Home became avatars; only `heroWithLabel` is read | |
| Decoded in-memory photos at the size they are shown (`cacheWidth: decodeWidth(...)`): health attachment tiles, health-issue photo tiles, the chat composer preview, `PetAvatar` | Health photos are kept up to 2000 px: each 52 px tile held ~16 MB of pixels, now ~0.2 MB. The network branches already used `memCacheWidth` | 4 files |
| `android/.gitignore`: `/build/` | A Gradle build left an untracked `android/build/` | |
| `AGENTS.md`: replaced the shim and `google_fonts` rules; added the `Image.memory` rule | Keep the contract true | |

Verified after the changes: `flutter analyze` clean,
`tool/check_feature_boundaries.py` passes, all 2,052 tests pass.

Total: 273 files changed, 248 insertions, 1,107 deletions; `lib/` goes from
649 to 547 Dart files, and every remaining one is reachable from `main.dart`
(4 feature barrels are reached only from tests, see D3).

## Findings to act on (not changed here)

Ranked by value. None is a crash or a data-loss bug: the core flows
(ordered pet writes with rollback, session tickets, access polling with a
revision check, bounded chat and feed queries) are carefully built.

### Performance and size

- **P1. Heavy SVGs parsed at runtime.** The sign-in banner stacks 7 layers
  totalling ~1.85 MB of SVG (`foliage_right` 492 KB, `dog` 472 KB, `cat`
  443 KB, `foliage_left` 231 KB, `bird` 168 KB); Home's card icons
  `icon_activity` / `icon_health` / `icon_feeding` are ~200 KB each for a
  small icon. `flutter_svg` parses the XML on first show. Precompile them with
  `vector_graphics_compiler` (`SvgPicture(AssetBytesLoader('….svg.vec'))`) and
  reduce coordinate precision (e.g. svgo `floatPrecision: 2`); expect 50–70 %
  smaller assets and no parse jank on the first sign-in frame. Keeps the
  vector-only rule.
- **P2. Unbounded health lists.** `SupabaseHealthRepository._list` loads every
  row of a pet's records, medications, plan items, observations and issues
  with no limit. Observations (weights, symptoms, quick logs) grow every day;
  after a year or two the Health tab downloads thousands of rows on open.
  Load a window (e.g. the last 12 months, or `.range()` pages) for
  observations and records, and fetch older on scroll or in the history view.
- **P3. Storage clean-up is chatty.** `StorageCleanup.drain` runs on every
  resume and does up to 50 jobs × 3 sequential round trips (orphan check,
  remove, delete job). Batch it: one RPC that returns the orphan paths of the
  due jobs, one `storage.remove(paths)`, one `.delete().inFilter('id', ids)`.
- **P4. Release bundle extras.** `assets/images/kelly.png` (232 KB PNG of a
  photo) and `kelly_post.jpg` ship in every release though only the demo
  backend shows them; a JPEG/WebP of `kelly` is ~30 KB. The five Nunito TTFs
  are ~125 KB each; subsetting them to Latin (`pyftsubset`) saves ~60 %.
- **P5. Chat reactions stream.** `chat_message_reactions` is streamed with
  `.limit(2000)` and no order, so in a busy room the newest reactions can be
  the ones cut off. Order by newest, or scope to the loaded messages.
- **P6. Database (advisor).** Foreign keys without a covering index:
  `health_documents_observation_fk`, `health_observations_issue_fk`,
  `chat_reads_channel_id_fkey` and 17 more, mostly admin tables; add indexes
  for the health and chat ones before data grows (cascading deletes scan).
  The 71 "unused index" notices are expected before launch: revisit after
  real traffic, do not drop now.

### Design

- **D1. Very large files.** `fake_chat_repository.dart` (1,442 lines),
  `health_providers.dart` (1,292), `chat_screen.dart` (1,183),
  `fake_health_repository.dart` (1,107), `share_deal_screen.dart` (1,060),
  `find_vet_screen.dart`, `records_section.dart` (>1,000). Split by concern
  (e.g. chat: header, message list, composer; health providers: per section).
- **D2. Derived state mutated in two places.** `PetsNotifier.add/update` set
  their own `state` and then call `PetsStore.putAndSave`, whose change
  rebuilds `PetsNotifier` again: two notifications per edit, and if
  `putAndSave` returns early (`!add && before == null`) the list shows a pet
  the store does not have until the next store change. Let `PetsNotifier`
  only delegate to the store.
- **D3. Barrels used only by tests.** `features/ai_access/ai_access.dart`,
  `budget/budget.dart`, `household/household.dart`, `meetups/meetups.dart`
  are documented as "one import for the rest of the app", but the app
  imports the files behind them directly. Either import through the barrels
  or fold their docs into the module files and delete them.
- **D4. Edge case in document upload.** In `addDocument` /
  observation photos, the outer `catch` removes the uploaded file and
  rethrows for any error after the insert, including a parse error in
  `documentFromRow` after the row was committed: the row would then point at
  a deleted file. Move `documentFromRow(row)` out of that `try`.
- **D5. Formatting drift.** `dart format` would change 409 of 840 files; the
  CI checks analyze and tests but not formatting. Run it once on a quiet day
  (one commit, no logic) and add `dart format --set-exit-if-changed` to
  `quality.yml`.

### Backend security (advisor, live project)

- Leaked-password protection is off (Auth → Passwords); turn it on if the
  plan offers it.
- `get_my_access_revision()` is executable by `anon`; harmless (a global
  counter) but revoke it from `anon` for tidiness.
- 43 `SECURITY DEFINER` RPCs are callable by signed-in users, by design;
  spot-checked `crash_reports_prune` (admin-only guard) and
  `get_my_access_revision`. 12 private tables have RLS on and no policies,
  which is the intended "server-only" pattern.

## Local disk (not in git; needs the owner's go-ahead)

- `pet_companion_worktrees/`: 15 worktrees, all clean and all on branches
  already merged into `main` (~5.4 GB). `.claude/worktrees/nostalgic-booth-26ff59`
  (125 MB) is detached and its branch `claude/nostalgic-booth-26ff59` is
  **not** merged: look before removing.
- `build/` in the main checkout: 3.9 GB (`flutter clean` regenerates it).
- About 48 local branches are merged into `main` and can be deleted.
- `Design Assets/` (81 MB, untracked) sits inside the repo: move it out or
  add it to `.gitignore`.
- Already done: 33 `validation-*.log` files from 5 October and the empty
  `Research/` folder were sent to the Recycle Bin.
