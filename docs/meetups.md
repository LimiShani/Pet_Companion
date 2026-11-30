# Walk and play partners (Community > Outside > Partners)

A small board of ads: "looking for a morning walk partner in Ra'anana",
"a puppy playdate on Saturday at the City Garden dog park". Members answer
an ad in a private chat with its author; an ad can be at one of the dog
parks. The approved proposal is section 3 of
`tools/agent_board/state/proposals/community/proposal.md` in the main
checkout (with the parks integration of section 2).

This file is the design record and the contract between the app
(`lib/features/meetups/`, `lib/services/meetups/`), the database
(`supabase/migrations/0028_meetups.sql`) and the push function
(`supabase/functions/community-push`).

## Owner steps (server)

Nothing here costs money.

1. **Database.** Take a backup, then run
   `supabase/migrations/0028_meetups.sql` in the SQL editor (after 0026
   and 0027; it refuses to run before them). It is additive and safe to
   run twice. It creates the tables, the view, the functions, the push
   kinds and the two capabilities, and gives `community.meetups.view` and
   `community.meetups.post` to the Standard owners group, so every account
   has partners at once. To switch them off for one account: Feature
   access → Users → the person → *Walk and play partners · View* (or
   *· Post*) → Deny.
2. **Push function.** Deploy it again (it words the two new kinds):
   ```bash
   npx supabase@2.121.0 functions deploy community-push --project-ref rogmiiusncgmxjqpwgsn --use-api
   ```
   Nothing to change in its secrets or schedule. The clean-up and the
   renewal reminder run inside `push_claim()`, i.e. on every run of the
   existing five-minute schedule (`supabase/scheduling/community_push.sql`):
   no new schedule.

3. **Going out now** (later, October 2026): back up, run
   `supabase/migrations/0035_neighbourhood.sql` (after 0030; it also
   creates hazard reports, see [hazards.md](hazards.md)) and deploy
   `community-push` again as in step 2. It replaces `meetup_save` and
   patches one line of `push_claim`: if 0028 is ever run again, run 0035
   again after it.

Before 0028 is run the app still works: the server does not grant
`community.meetups.view`, so Outside opens on Parks and Partners shows the
"coming soon" card, as before.

## The app

- **Where:** Community > Outside, the **Partners | Parks** switch; Partners
  now shows first (it falls back to Parks when the account may not see
  partners, and an account with partners but no parks sees the board
  alone).
- **The area** is ONE for the whole Outside tab (Partners and Parks),
  `outsideAreaProvider` in `lib/services/outdoors/state/parks_providers.dart`;
  `meetupsAreaProvider` is a view of it (`MeetupsArea.of`). It shows as a
  chip in the Outside header (pin + city + ▾, `OutsideAreaChip`), which
  opens the area picker in a sheet. By default the city of the member's
  community profile (`MeetupsAreaSeed`, not stored; the free-text city is
  matched to the bundled localities: "Tel Aviv" is Tel Aviv-Yafo). Without
  one the board asks once: **Near me** (one fix on the tap, after saying
  why; never stored, and choosing it clears a remembered city) or a city
  from the list. A chosen city and its radius are kept on the phone
  (`outdoors.area.<user id>`; an old `meetups.area.<user id>` is moved there
  once). The server is sent only the locality codes in range
  (`MeetupsArea.codes`).
- **The board:** one control row: **Filters** ("סינון"; "Filters · 2"
  when two differ from where the board starts), the distance chip ("Up to
  10 km ▾": City only / Up to 10 km / Up to 25 km) and **My ads (n)** at
  the end; **New ad** is the floating button of the Outside tab while
  Partners shows (slot `outside-new-ad`, filled by meetups). The safety
  sentence is in the New ad form's footer, not on the board. Then the open
  ads, the soonest first, then the nearest. The first ads show on an ordinary phone without
  scrolling. The button opens a bottom sheet with the groups below as
  chips under headings, **Clear all** and **Show N ads** (**Done** while
  loading). A choice applies at once, so the ads behind the sheet follow
  it and the button only closes the sheet. "Where the board starts":
  all kinds, the selected pet's animal, any time, not only my parks;
  **Clear all** goes back there (the distance is not a filter of the sheet
  and is not counted). The groups:
  - kind: All / Walk / Play;
  - animal: Dogs / Cats / Everything, the board's own choice
    (`meetupAnimalProvider`, starting on the selected pet's kind; it no
    longer moves the Community's filter, nor the other way round); an ad
    without a pet shows under every chip, as posts do;
  - when: Today / This week (the next seven days) / Regular;
  - **At my parks** (one of the saved parks).
  - Empty: "No ads around here yet", or "No ads match these filters" with
    **Clear filters** (which also widens the animal to Everything, so the
    button then counts one), and **Look up to 25 km**. Demo data says
    "Sample ads".
- **The card:** the pet (avatar from its icon, or the real photo on one's
  own ad; name; "Dog · Mixed · about 3 years · medium-sized"), Walk/Play,
  the place (a park with its city and its tags; a tap opens the park page,
  `openFeature(context, 'park', '', {'parkId': id})`), when ("Today
  18:00–19:00", "Sun–Thu · Morning"), about how far (between the city
  centre and the park or the ad's city centre), the sizes it suits, the
  note, the author, how long ago and how many answered. The menu reports
  the ad or blocks its author. One's own ad says "Your ad" and offers
  **Manage**.
- **I want to join:** "Message to <author>" with **who is coming** (one of
  my pets, the selected one first when it is the ad's kind of animal, or
  **Just me**) and an editable first message ("Hi Noa, I saw your walk ad
  (Yarkon Park, by the Seven Mills). I'd love to join with Kelly."), then
  `openDirectChat(context, ref, userId: author, draft: ...)`: the chat of
  two opens with the message in its field. Once the chat is open the
  answer is recorded (`meetup_answer`): the count, and the author's group.
  The card then says "You answered" and **Open the chat**. The author is
  told by the private-chat message push when the message is sent; nothing
  else is sent for an answer.
- **New ad / edit / post again** (`MeetupFormScreen`, full screen): a pet or
  **No pet**; Walk / Play; **A park** (`openFeature<PickedPark>(context,
  'pick-park', '')`: My parks first, then nearest) or **Other place** (the
  board's city by default, a city search, and "Where exactly?", a public
  place of up to 80 characters, "No home addresses"); **Once** (date, from,
  to; up to 12 hours, up to 60 days ahead) or **Every week** (the days in
  the order of the member's week setting, and Morning / Noon / Evening);
  **Suits…** (any size, or small / medium / large); a note of up to 200
  characters. Opened from a park page the park is chosen. The community
  rules are shown first if the member has not agreed yet. The server's
  refusals are said in words (three a day, five open, the park or the time
  no longer fits).
- **My ads:** Open (edit, "Found someone, close it", renew when fewer than
  seven days are left), Ended (a regular ad: **Renew for 30 days**; a
  one-off: **Post again**, the form filled in), Closed (a regular ad can be
  renewed). **Group for everyone who answered (n)** (from two answers):
  `openGroupChat` with the responders still reachable, named "Walk ·
  <place>". "Up to 3 new ads a day and 5 open at once."
- **An ad's own page** (`MeetupScreen`): from a push (`meetup:<id>`, the
  `meetup` action), a park page or a member page; its author gets the
  tools of My ads there.
- **Park page** (outdoors slots): **Post a meetup here** beside Navigate,
  and **Meetups at this park** (the open ads; a row opens the ad). For a
  saved park, the switch **Tell me about new meetups here**
  (`dog_park_favorites.notify_meetups`, off by default); for an unsaved
  one, a line saying to save it first.
- **Park cards** (parks list and picker): "Meetup today" or "N meetups this
  week".
- **Member page:** "Walk and play ads": the member's open ads.
- **Strings:** `lib/l10n/features/meetups/` (`MeetupsL10n`,
  `context.meetupsL10n`), 152 strings, Hebrew gender-neutral per
  `lib/l10n/GLOSSARY.md` (rows use "שותפים", the kinds "טיול" and "משחק";
  messages in the first person: "אשמח להצטרף"). The generic words of the
  area picker (Near me, Change, the radii, the location problems) come
  from the outdoors strings. The moderation tag "Partner ad" is in the
  community strings (`kindMeetup`).

### Code map

| Path | What |
|---|---|
| `lib/services/meetups/data/meetup_models.dart` | `Meetup`, `MeetupPet` (with sizes from the weight), `MeetupTime` (`OneOffTime`, `RecurringTime`), `MeetupDraft`, `draftProblems`, `MeetupLimits`, `MeetupException` |
| `lib/services/meetups/data/meetups_repository.dart` | the interface; `fake_meetups_repository.dart` (the server's rules; sample ads by the fake chat's people around Ra'anana, Kfar Saba and Tel Aviv-Yafo, two of the demo's own), `supabase_meetups_repository.dart` |
| `lib/services/meetups/state/meetups_providers.dart` | repository, clock, `MeetupsArea` and `MeetupsAreaController`, filters (`passesFilters`), the lists (area, mine, a park, parks, a member, one ad, responders), the notify switches, `MeetupsController` (each change bumps `meetupsRevisionProvider`, so every list reloads) |
| `lib/features/meetups/module.dart` | slots `outside-partners`, `park-meetups`, `park-meetup-post`, `park-card-meetups`, `member-meetups`; actions `meetup` (an ad's page, a push's target) and `new-meetup` |
| `lib/features/meetups/meetups.dart` | the public import |
| `lib/features/meetups/meetups_state.dart` | the board's listing (`buildMeetupListing`: blocks, filters, chips, order), the filters count and Clear (`partnersFilterCountProvider`, `clearPartnersFilters`), the park cards' summaries, `MeetupsKeeper` |
| `lib/features/meetups/meetups_words.dart` | `MeetupsWords`, `MeetupText` (pet line, place, when, days, distance, the first message, the group's name) |
| `lib/features/meetups/meetup_actions.dart` | open the form, an ad, My ads; join (`JoinMeetupSheet`), group, close, renew, report, block |
| `lib/features/meetups/board/` | `PartnersView`, `PartnersFiltersSheet` (`openPartnersFilters`), `MeetupCard`, `MeetupsAreaPicker` |
| `lib/features/meetups/form/meetup_form_screen.dart` | the form |
| `lib/features/meetups/mine/` | `MyMeetupsScreen`, `MeetupScreen` |
| `lib/features/meetups/slots/meetup_slots.dart` | `PostMeetupHereButton`, `ParkMeetupsSection`, `MeetupRow`, `ParkCardMeetups`, `MemberMeetupsSection` |

The module needs the `community` and `outdoors` modules in the build
(`python tool/configure_features.py --modules ...,community,outdoors,meetups`):
it lives in their slots and opens their chats and park pages.

`MeetupsKeeper` keeps the board's providers (or, with `board: false`, a
slot's own) listened to while a form, an ad's page or a chat covers them,
for the reason given on `CommunityKeeper` in [community.md](community.md).
The park cards' summaries are worked out from the parks controller's own
state, never from the derived listing (which is computed while the list
builds; depending on it would refresh a provider in the middle of a
build).

## Database (`0028_meetups.sql`)

| Object | What |
|---|---|
| `community_meetups` | `author_id`; `kind` (`walk`, `play`); the pet as saved: `pet_id` (only its author reads it back), `pet_name`, `pet_species`, `pet_breed`, `pet_born_on`, `pet_born_approx`, `pet_size` (dogs: under 10 kg small, under 25 kg medium, else large), `pet_icon`; `audience` (`all`, `dog`, `cat`, `other`); `park_id` or a `place_text` (80); `locality_code`; one-off `starts_at`/`ends_at` or recurring `weekdays` (ISO, 1 = Monday) + `day_part` (`morning`, `noon`, `evening`); `suits` (sizes, empty = all); `note` (200); `status` (`open`, `closed`); `answer_count`; `expires_at`; `renew_notified_at`; `hidden_at`/`moderated_at`; timestamps |
| `community_meetup_answers` | who answered which ad (once each) |
| `community_meetup_reports` | reports (spam, abusive, inappropriate, other), one per member and ad |
| `community_meetup_board` (view, the reader's rights) | an ad with its author's name, its park's names, place and tags (when the reader may see the park) and whether the reader answered |

Rules (row level security with the `(select auth.uid())` /
`(select public.can_use(...))` once-per-statement form, and
security-definer functions with `search_path = ''`):

- **Reading.** Members with `community.meetups.view` read open ads that
  have not ended and are not hidden; authors read all their own ads;
  moderators read hidden ones. Never an ad of someone the reader blocked,
  nor one they reported. Members cannot read pets rows: the public facts
  are copied by the server from the author's own pet when the ad is saved.
- **Writing.** Clients never write the ads or answers tables. Every change
  goes through a function:
  - `meetup_save(id, p)` (`community.meetups.post`): a new ad (`id` null)
    or the new text of the author's open ad. Checks the kind, the pet (the
    author's own, not archived), the place (an active park, whose city it
    takes, or a city code and a place), the time (one-off: ends after it
    starts, within 12 hours, not over, up to 60 days ahead; recurring: 1–7
    weekdays and a part of the day), the sizes and the note. A one-off ad
    ends with its time; a recurring ad is up for 30 days (an edit keeps
    them). **3 new ads a day** (`rate_limited`), **5 open at once**
    (`too_many_open`); editing a closed or ended ad is `not_open`.
  - `meetup_close(id)`, `meetup_renew(id)` (recurring ads only, another 30
    days from now, counted against the five open), `meetup_answer(id)`
    (an open ad of someone else, no block either way: `blocked`; answers
    the count), `meetup_responders(id)` (the author's, without anyone
    blocked either way).
  - Reports are inserted by the reporter (`community_meetup_reports`);
    three since the last moderator decision set `hidden_at`.
- **Moderation.** The queue (`community_moderation_queue`, 0021) also lists
  reported ads (`kind` `meetup`, the note as the text, the city code as the
  context); `community_moderate('meetup', id, 'keep' | 'remove')`.
- **Push** (`push_outbox`, kinds `meetup` and `meetup_renew`):
  - a new ad at a park reaches everyone who saved the park and switched on
    "Tell me about new meetups here" (not the author, nobody across a
    block either way, members with `community.meetups.view` and a phone),
    three a day at most per member; the private-chat message push covers
    the answers;
  - `push_claim()` first runs `community_private.meetups_housekeeping()`
    (failures never stop the claim): an author with a phone hears once
    that their recurring ad has ended (within the week after); ads that
    ended, or were closed, more than **90 days** ago are deleted. The
    housekeeping also runs on every new ad.
  - The claim carries `meetup_kind`, the park's names and street and the
    place for the words: "A new walk at <park>" / "טיול חדש ב־<park>",
    then "<name>: <note>"; "Your partner ad has ended" / "מודעת השותפים שלך
    הסתיימה". A tap opens the ad (`meetup:<id>`).
- **Capabilities:** `community.meetups.view` and `community.meetups.post`
  ("Walk and play partners · View / Post"), both for the Standard owners
  group. Disabling the `community` feature disables partners too. The
  Outside section shows for `community.parks.view|community.meetups.view`.
- **Accounts.** Deleting an account deletes its ads, answers and reports
  (cascades).

## Going out now (0035)

"I'm leaving for the park in 25 minutes": a partner ad that lives for an
hour and a half.

- **Where:** the white card at the top of Partners, "Going out soon? Tell
  people who saved your parks. Lasts 90 min." with an outlined **Going
  now** (`GoingOutCard`, for `community.meetups.post`; under the text on a
  phone narrower than about 330 px), and the Outside "+" row **Going out
  now** (`going-now`). Under the card, the hazard line
  ([hazards.md](hazards.md)), then the board.
- **The sheet** (`GoingNowSheet`, `openGoingNowSheet`): "With Kelly" (the
  selected pet), **Where to** (up to four saved parks, the first chosen,
  and **Another park**, the park picker), **Leaving in** 15 · 30 · 45 · 60
  min, Walk · Play, one optional line (100 characters), **Tell them**.
  Then "Posted for the next 90 minutes"; the fourth of a day: "That's
  three for today. You can post again tomorrow."
- **On the board:** a live going-now ad leads the list (the soonest to
  leave first), with a yellow "in 25 min" tag (then "Out now"), "Leaving
  17:30" as its time and the usual **I want to join**. Its author can
  close it; it is never edited, renewed or posted again (a new one is a
  new ad).
- **Model:** `NowTime` (a `OneOffTime`: leaving at `start`, shown until
  `end`; `NowTime.leavingIn(minutes, now)` ends 90 minutes after posting,
  at least a quarter of an hour after leaving), `Meetup.isGoingNow`,
  `MeetupLimits.now*`. The Supabase repository sends `"now": true` and
  reads the kinds `walk_now` / `play_now`. The demo app shows one sample
  (Noa leaving for the Ra'anana park); tests opt in with
  `FakeMeetupsRepository(goingNowSample: true)`.
- **Database:** the kinds `walk_now` and `play_now` of
  `community_meetups` (always one-off). `meetup_save(null, p)` with
  `"now": true`: leaving from 5 minutes ago to 90 minutes ahead, ending
  after leaving and at most 90 minutes after it; **three a day** of their
  own (`rate_limited`), apart from the planned ads' three a day and five
  open; a new one closes the author's earlier open one; an edit is
  `invalid_meetup`. The board view is unchanged (the kind tells).
- **Push:** the existing new-ad-at-a-saved-park push (members who saved
  the park and switched on "Tell me about new meetups here", three a day,
  owner decision October 2026). The claim also carries `leaves_at`, and
  the function says "Dana is going to Yarkon park in 25 min" (rounded to
  5 minutes; "now" once left) / "Dana: יציאה ל־פארק הירקון בעוד 25
  דקות", with the note, else "Open WeGotPets to join".

## A WhatsApp group for an ad (0042)

People plan walks in WhatsApp, so the author can paste the invite link of a
group they made there: **Add a WhatsApp group** in the ad's own tools (My ads,
or the ad's page) opens `GroupLinkSheet` (`lib/widgets/group_link_sheet.dart`).
It explains where WhatsApp keeps the link, takes the whole sentence WhatsApp
copies and keeps only the link (`groupInviteLink`,
`lib/platform/group_links.dart`), and refuses anything that is not
`https://chat.whatsapp.com/<code>` or a Telegram `t.me/+<code>` invite.

Whoever answered then sees **Open the WhatsApp group** under "Open chat"; it
opens the group in WhatsApp (`ShareLauncher.openLink`). Nobody else sees the
link: it lives in `community_meetup_group_links`, readable by the author and
those who answered. The app asks for it only for ads the reader wrote or
answered, in one small query after the list (the board view stays as 0028
defines it, so 0028 can be run again). The author changes or removes it
with `meetup_set_group_link(p_id, p_url)`; the database checks the same rule
(`community_private.valid_group_link`). Until 0042 is applied there is no
such table, the app shows no group button, and saving says it failed.

## Tests

- `test/meetups/meetups_logic_test.dart`: sizes, times, the form's checks,
  areas and their codes, the profile city, filters, the fake's rules
  (limits, parks, editing, closing, renewing, answers, blocks, reports),
  the Supabase rows and refusals, the moderation word.
- `test/meetups/partners_board_test.dart`: Partners first, the profile
  city, the order, the card, radii, filters and chips (through the sheet),
  the Filters count, Clear and Clear all, the first ad above the fold,
  empty areas, asking
  once and remembering, Near me (only the city is kept), refused location,
  joining (the sheet, the chat of two with the draft, the answer), report
  and block, member pages, the push action, the capabilities switched off.
- `test/meetups/meetup_ads_test.dart`: a new ad at a park and at another
  place, the daily limit, My ads (renew, close, group, edit, post again),
  park cards, the park page's meetups, posting there and the switch,
  Hebrew at 320 px (board, card, join sheet, form, My ads, the filters
  button and sheet, park page).
- `supabase/tests/meetups_test.sql` (`tool/test_database.ps1`): grants and
  refusals, the pet snapshot, places and times, the limits, reading rules,
  answers and responders, blocks, editing, closing, renewing, reports and
  moderation, the pushes, the housekeeping, account deletion.
- `supabase/functions/_tests/push.test.ts`: the words of `meetup` and
  `meetup_renew` and the tap target, and of a going-now ad.
- `test/meetups/going_now_test.dart`: the rules (times, three a day, one at
  a time, no edits), the server's words, the board's order, the card and
  the sheet, the "+" row, the tag, no card without posting, Hebrew;
  `test/meetups/neighbourhood_fit_test.dart`: the card, the tag and the
  sheet with real fonts at 320 px.
- `supabase/tests/neighbourhood_test.sql`: the going-now rules, the push
  and the claim's leaving time.

## Limits and open questions

- Other members see the pet's icon, not its photo: pet photos are private
  to their owner's storage folder. Showing photos would mean copying one
  into a shared folder at posting (a later decision).
- The renewal reminder needs the community-push schedule; without it the
  in-app **Renew** in My ads still works and nothing is deleted until the
  next run.
- Distances are between city centres (or the park), so "about 5 km" is a
  rough guide by design; the phone's position is never used for it.
- The profile city is free text; a city the bundled list does not know is
  asked for once on the board.
