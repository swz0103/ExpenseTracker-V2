# Performance thresholds (rule C4)

`thresholds.json` holds the upper limit of each emulator-bench figure.
`tool/check_bench.dart` compares them with `build/integration_response_data.json`
(written by `integration_test/bench_test.dart`) and fails the emulator
workflow when one is exceeded or missing. Keys are the bench's report keys:
`10k_` / `100k_` prefix the 10,000 and 100,000 entry runs, none means 3,600.
A dotted key reads a field of a nested frame-timing report (`save` holds
each `watchPerformance` field's median over seven saves, one timeline
each; see "The save frame (CI-3)" below).

## Source of the numbers

Measured on an Android 14 emulator (API 34, x86_64), profile mode, commit
91c76bd. Each limit is about 2x the measured value, rounded, so noise on a
shared CI runner does not fail the build but a real regression does.

| key | unit | measured 3.6k / 10k / 100k | limit 3.6k / 10k / 100k |
|---|---|---|---|
| `load_ms` | ms | 15–151 / 72–76 / 838–1,007 | 400 / 150 / 1,700 |
| `save_shown_us` (save until the screen shows it) | microseconds | 117 / 118 / 133 ms | 250 / 250 / 270 ms |
| `month_ms` (one month switch, from the finger's letting go) | ms | 115 / 116 / 116 | 240 / 240 / 240 |
| `reports_open_ms` | ms | 232 / 233 / 249 | 470 / 470 / 500 |
| `save.average_frame_build_time_millis` (frame build after a save) | ms | 1.8 / 2.1 / 6.5 | 4 / 5 / 13 |
| `memory_mb` (RSS with the book loaded) | MiB | 232 / 286 / 475 | 470 / 580 / 950 |

### The first screen (PRF-10)

`bench_test.dart` opens the book once more as the app does, last, after
every other figure (review 142 LOW-6: the opening no longer comes before
the backup and the memory read after it): `first_screen_ms` is from the
opening until the shell's first frame. While the app kept a journal of
postings, it also timed the journal's work after the opening
(`open_settled_ms`) and a second opening (`reopen_settled_ms`,
`reopen_compares`: whole comparisons run, limit 0, R138-1); those figures
and their limits went with the journal (ADR-0014).

| key | unit | limit 3.6k / 10k / 100k |
|---|---|---|
| `first_screen_ms` | ms | 300 / 500 / 2,200 (WP9-C: calibrated on 40 CI emulator runs, below) |

WP9-C (2026-12-16): the limits were provisional (870 / 870 / 2,200, set
before any emulator run from 3.6k's `load_ms` plus `reports_open_ms`).
The `emulator-benchmark` artifacts of the 40 successful runs of the
emulator workflow from 2026-12-15 07:30 to 2026-12-16 14:01 UTC (commits
3fe04d3 to c3eabcb, run 49488511275 to 49814258616) give:

| book | `first_screen_ms` min / median / max | limit before | limit now |
|---|---|---|---|
| 3.6k | 24 / 39.5 / 149 | 870 | 300 (about twice the slowest) |
| 10k | 50 / 97 / 244 | 870 | 500 (about twice the slowest) |
| 100k | 516 / 890 / 1,904 | 2,200 | 2,200 (kept: twice the median, 1,780, would have failed 2 of the 40) |

The slowest runs are the first two of the series (3fe04d3, e6b3748:
149 / 160 / 1,844 and 105 / 143 / 1,904), on runners slow throughout
(`100k_keep_one_p95_us` 2,716 and 2,399 µs there, against a median of
1,125). A larger book still never has the tighter limit
(`check_bench_test`). Lowering the 100k limit waits for its spread to
narrow; raising any of them needs a reason, as above.

On the host, while the journal was kept (`open_gate_test`, 100k, load
about 11 on 4 cores, every opening contended, 2026-12): until the
journal settled 1,844 ms with the whole comparison, 1,269 ms opened as it
was (575 ms less); the comparison alone 239–342 ms before, none on the
second opening after.

Before the first frame (R148-4, WP6-D): `main()`'s steps after the app's
folder (the fingerprint check, the screen privacy, the settings) are
asked together, and the settings' six parts are read together, so their
file reads and the Dart side's waits on the platform channel overlap.
The Keystore's own work does not: on Android `KeystoreHandler` runs each
`quickWrap`/`quickUnwrap` on `OffMain.serial`, one thread, one after
another, on purpose (AND-07: two first uses must not make the key twice),
so two openings asked together still wait in line there, and only their
round trips over the channel overlap. Counted, not timed, on the host
(the host is loaded, and a Keystore there is a fake): the settings with
both sealed parts (`backup`, `reminders`) open with 2 Keystore openings
asked at once on the Dart side, where there was 1 (`saved_choices_test`,
a held Keystore); the steps after the folder are 3
under way at once, where there was 1 (`first_screen_test`). The waits one
after another before the app is put together go from 4 to 2 in
`firstScreen` (the folder, then the three together) and from 9 to 4 in
`SavedChoices.open` (the move of the old file, the six parts together,
the jobs' file's leftovers, whether it is there). Review 148's estimate,
30–80 ms less at a cold start, counted the Keystore's openings as
overlapping; without them (review 150 R150-2) expect less, about 10–40 ms,
to be confirmed on the emulator with
`first_screen_ms`; as `bench_test` measures it now, from the book's
opening, it starts after these steps, so that run times the start from
`main()` too (or reads Android's `Displayed` time) before and after.

### The start from `main()` (WP9-C, PRF-10)

`bench_test.dart`'s first test starts the app from its own `main()`
(`startFromMain`), on a book of 3,600 entries with a password made in
the app's own folder first, as an earlier start would leave it, with the production key derivation (`KeyringCodec()`):

| key | what | measured | limit |
|---|---|---|---|
| `startup_lock_ms` | from calling `main()` until the first frame with the lock screen (the folder, the log, the fingerprint check, the screen privacy and the settings, then the vault's state read and the opening animation's first frame) | 15–80 ms, median 27 (48 CI runs) | 160 ms |
| `startup_overview_ms` | from the password's submission until the first frame with the shell (總覽): the key derived from the password, the book opened and its first screen built | 562–1,304 ms, median 893 (48 CI runs) | 2,600 ms |

Frames are drawn as the bench pumps, so each figure is to within a frame
(about 16 ms). It is not the process's own start: the engine and the
Dart VM are up, and the test binding in place, before any test runs;
Android's `Displayed` time would add those, and cannot be read from
inside the test. Run first, before the 3,600-entry book, so its folder
reads and the Keystore are as cold as the bench can have them. The
bench app is the sideload flavor: on a phone that already holds a book
it measures nothing (`startup_skipped`), and a step that fails is
reported as `startup_error`, with the words then on the screen
(`startup_screen`: which screen it stopped on; never the book's words or
the password), while the rest of the bench goes on. The password is put
in the field and sent as its enter key would, not through the test's
text input: in the profile build that never reaches the field (the
first CI run stopped there, WP9-C). Not
measured on the host: a `flutter test` run has no engine drawing frames
and no Keystore, so a figure there would not be this one. The limits are
about twice the slowest, as `first_screen_ms` above; use
`startup_lock_ms` before and after a change to the steps before the first
frame (review 148's 10–40 ms).

### The first-open journal rebuild (work package 2.0, D51; removed)

Removed with the journal (ADR-0014): `bench_test.dart` no longer posts
the book, and `100k_journal_rebuild_ms` (limit 7,500 ms; 3,709 ms on the
CI emulator, 2026-11-24) and `100k_journal_rebuild_held_ms` (limit
60 ms; 28 ms then) left `thresholds.json`. What follows is the record of
what they measured.

The two limits were first twice an estimate from the host bench below,
then, since the first CI emulator run (2026-11-24, c172444), about twice
its figures (see "The journal of postings"). Over the 40 CI runs of
WP9-C's calibration (2026-12-15/16, above) the rebuild took 1,401 / 2,172
/ 3,984 ms (min / median / max) and held the screen 9 / 17 / 41 ms: both
limits stay, lowering is welcome, raising needs a reason as above. The
3.6k and 10k runs report the same figures, ungated.

PERF-3 (2026-11-25), after run 159 (389b6fe) failed with a hold of
61 ms: `100k_journal_rebuild_held_ms` is one sample per CI run, the
widest gap of a 1 ms timer, and it had already ranged 13–51 ms over runs
125–158 (24 completed runs: median 28; 42, 46, 49 and 51 ms among them,
no change of the posting path between). No change between run 158 (21
ms) and 159 is on that path, and the host bench gave the same figures
at both (14–31 ms, seven runs each). What the gaps are: the worker's
collections of young objects stop the whole isolate group, the screen's
isolate with it, and before PERF-3 the posting worker read every row,
then decoded every entry's JSON, before reading any entry, so nearly all
it made survived each collection (some 20 gaps of 8–25 ms a rebuild, the
widest the sample). Now the entries are read a page at a time
(`ApartStore.kept`) and each decoded as it comes (`decodeBook`'s
`entryRows`), its body and JSON let go: 1–4 such gaps a rebuild on the
host, the widest 14–23 ms in 15 of 18 runs (median 19, before 26), the
other three 48–89 ms with the host busy. The limit stays 60.

Which `save` field the "frame build after save" figure came from was not
recorded with the measurements; the average frame build time is assumed (the
worst frame would be a flakier gate). Check against a real run.

### The save frame (CI-3)

A save draws one frame, so until CI-3 `save.average_frame_build_time_millis`
was one sample (「掉格 0/1」 in the job's table). Run 46788812933 (6b5c3e7)
failed with 5.48 ms > 4 (`save`) and 5.30 ms > 5 (`10k_save`); the same code
gave 2.1 and 2.0 ms at f728b17, and 1.6 and 1.7 ms at 34469f1. One frame on
a shared runner's emulator is noise, not a regression.

Now `saveFrames` (integration_test/bench_test.dart) saves seven times per
book (`saveRuns`), each in its own `watchPerformance` timeline, and reads
the host in the two quiet windows around each, as `timeHeld` does (PSI and
steal from `/proc` where the app can read them, else the timed loop; not
`timeHeld` itself, whose 1 ms timer would run on the isolate whose frame is
measured). The runs go through `mediansOf`, as `returns_gate` does: each
field of `save` is its median over the saves the witness did not mark
contended; with fewer than three clean, up to eleven saves are taken, and
if still fewer than three are clean the median is over all of them
(`judged_on: all`). A busy emulator therefore still gives a figure that
`check_bench.dart` gates against the same limit, never a skip. The counts
(`frame_count`, missed frames, collections) are summed, the frame lists
joined, and `run_build_ms` / `run_contended` keep each save's build time
and verdict in order (the job's table prints them). `save_shown_us` and
`save_kept_us` stay the first save's, as before.

The limits stay 4 / 5 / 13 ms. The single samples of good runs (1.6–2.1 ms
at 3.6k and 10k) are what the median of seven estimates, and the limits are
about twice them, as everywhere above. A change that makes every save's
frame slower moves the median as it moved the one sample, so what the gate
caught it still catches; what it no longer fails on is one slow frame among
seven. Lower the limits once a few runs give the medians.

Run 48399466045 (761696c, after WP4-D) failed with a median of 4.244 ms
> 4, against 2.218 ms at 626c24b. It was a slow runner, not slower code:
every figure of that run rose, frames WP4-D does not touch among them
(`reports` scroll 0.32 → 1.07 ms, `overview_scroll` 0.32 → 0.86 ms,
`save` raster 6.3 → 9.5 ms), as in the earlier slow runs without WP4-D
(5deac56, eb7bd9d, 17fa2ae: `save` 2.9–3.6 ms with `reports` 0.8–1.0 ms),
and the witness, which compares the host with itself, cannot see an
emulator that is slow throughout. The host count of the same save frame
(3,600 bench entries, 紀錄 reached as the bench reaches it) was the same
before and after: 775 widgets built, no words measured again, one render
object more laid out (A11Y-02's block around the balance card). That
count is now gated on every change (`save_frame_gate_test.dart`), so a
change that makes the save frame do more fails on the host, whatever the
emulator gives. The gate counts the same frame on the demo book
(`demoLedger()`, not the bench's 3,600 entries), whose 紀錄 shows other
rows: 783 widgets built there, against the 775 here. Two books, not a
drift. It gates the render objects painted (91) and the frame's timeline
blocks (115, the paints with the frame's phases) apart, and reports
every count that moved at once (review 132). Since 紀錄 folds the weeks
before this one (2026-12-21) the demo's frame builds 687, paints 89 and
has 113 blocks: fewer rows on screen; 688, 90 and 114 since the month
has a row of its own under the title. 690, 95 and 120 since the lower
rows and buttons of 2026-12-22: one more folded week is on screen, and
the filter button draws its face apart from what is pressed.

Real-phone reference (Galaxy A56, not gated, for context only): load
37 / 125 / 1,144 ms; tab switch p99 33.9 / 36.6 / 85.6 ms; memory
278 / 348 / 525 MiB.

Raising a limit needs a reason in the commit message; lowering one after an
optimisation is welcome.

## Why the smallest ledger has the loosest load limit

The 3,600-entry load is the first thing the bench measures after the app
starts, so it carries one-time start-up cost: two runs of the same code gave
15 ms (run 44913445914) and 151 ms (run 45014933750), while the 10k load in
the same runs was 72 and 76 ms. Its limit is therefore an absolute ceiling
(400 ms), not twice a measurement; the 10k and 100k limits are the ones that
catch a regression in loading itself.

## The same code on 48 runs (2026-12-21 to 12-26)

`100k_load_ms` gave 1,596 and 1,622 ms on two runs of 24 and 26 December,
near its limit of 1,700. Every run the emulator had finished since 21
December was read, 48 of them: 728 to 1,628 ms, median 1,207, with no
trend. The slowest was among the first, the merge of 26 December gave
1,486 on one runner and the next one 1,015, and `10k_load_ms`,
`startup_overview_ms` and `100k_first_screen_ms` rose and fell with it:
the runners differ by about two to one, not the app.

So the limit stays, and the figure is taken better: the least of three
openings in a run, not the first one alone. A runner's speed is still in
it; a moment of its being busy no longer is.

| Figure, 48 runs | Least | Median | Most | Limit |
|---|---|---|---|---|
| `100k_load_ms` | 728 | 1,207 | 1,628 | 1,700 |
| `10k_load_ms` | 47 | 72 | 136 | 150 |
| `startup_lock_ms` | 15 | 27 | 80 | 160 |
| `startup_overview_ms` | 562 | 893 | 1,304 | 2,600 |
| `100k_keep_beside_backup_p95_us` | 3,078 | 3,989 | 8,314 | 16,700 |

## Opening a large book (`open_gate_test.dart`, after CORR-2 and FIX-R13)

`100k_load_ms` went from 1,000–1,600 ms (16ffb7a and before) to 1,887–2,174
ms on the CI emulator (c172444 … e05adbf), over its 1,700 ms limit. The
emulator has about two cores and the opening runs on a worker isolate
(`openingWork`, `EncryptedDatabase.workApart`), so the host was pinned to
two cores (`taskset -c 0,1`) for these figures. The development VM was
shared with other runs at the time (load 3–12 on four cores), so each
figure is the least of four loads, two runs each; flutter test, JIT.

Where an opening of the bench's 100,000 entries went (65f9d4b, two cores,
least / median of nine loads): reading the rows 436 / 565 ms (SQLCipher;
reading by cursor and column index was no faster); decoding the JSON
480–690; bringing records up (`upgradeRecord`) 100–200, of it the D80
kept-category check about 40; making the entries 430–500 (`entryFromJson`
305, the shape rules 61, the names 28, finding each row's record in a map
by row 37); the holdings 14–60; a map of each entry's place by id 28–275,
built on every opening, handed to the screen's isolate and kept there, but
read only by a posting the app never does there; handing the book back
(`Isolate.exit`) 71 / 155; the ledger made of it 4 / 6. At c172444 the
screen's isolate also built a map of 100,000 places by id
(`EntryRepository`, 84–250 ms, the longest hold 74–156 ms against 31–54
at 16ffb7a); PERF (8838491) put the places beside the entries instead.
FIX-R13 added nothing that grows with the book to `load()` (a loop check of
the categories, three more maps of the market row). Nothing of CORR-2's
recurring rules runs in `load()`: `bookDue` runs after it, at
`LedgerSession.start`, and reads every entry once (cached), not once per
item. The emulator's 10k and small-book save figures rose in the same run
as its 100k one (124 → 166 ms, 4 → 4.9 ms a frame) with no change on
those paths: that run was slower throughout.

What was changed: the map of places by id is gone (the journal posts each
entry at the place beside it); what entries repeat (accounts, categories
kept by name, merchants, stocks, tags, days) is one copy for the book
(`SameValues`, about 300,000 objects fewer to hand back and to collect);
no list or map is made per entry for nothing (tags and parts with none,
the marks' names); the records are kept by shelf beside their rows, not in
a map by row; and from 20,000 entries (`splitOpeningFrom`) half of the
entries' JSON is decoded on a second worker at once when there is a core
for it.

| commit | 100k load, two cores (least, two runs) | CPU used (median) |
|---|---|---|
| 16ffb7a | 1,651 / 1,741 ms | 2,700 / 2,840 ms |
| c172444 | 1,895 / 1,809 ms | 2,870 / 2,900 ms |
| 65f9d4b | 1,575 / 1,915 ms | 2,410 / 3,260 ms |
| e05adbf | 1,596 / 1,741 ms | 2,490 / 3,040 ms |
| this change | 1,281 / 1,532 ms | 2,240 / 2,360 ms |

At 10,000 entries (no second worker): e05adbf 108–178 ms, CPU 340–380;
this change 100–147 ms, CPU 230–260. The second worker alone: 55–100 ms
less at 100k, about 100–200 ms more CPU.

The gate runs in the ordinary `flutter test`: a book of 100,000 entries
(the bench's mix) opened through `SqlLedgerDataSource.load`, which times
itself and the worker's part (`lastOpening`): five times, up to nine when
half were contended (`mediansOf`, since review 28). It gates two shares,
each the median of the clean openings, so it holds on any machine and
core count. The figures below were measured when the gate took the least
of three openings (before review 28):

| share | measured (2 cores; 4 cores) | limit |
|---|---|---|
| the longest hold of the screen's isolate, of the opening | 0.013–0.018; 0.013; 0.041 in a full run on a machine at load 12 | 0.08 (about twice the full run's) |
| the opening spent outside the worker's own work (starting it, the hand-back, the ledger made here) | 0.042–0.046; 0.042; 0.031 in the full run | 0.06 |

A map of 100,000 places built here again measured 0.064; the hand-back of
65f9d4b's book (its map by id included) about 0.05–0.09.

### What the gate checks besides its shares (review 24)

Review 24 found that the two shares did not catch the regressions they
were there for: with the second worker lost (`helpers: 0`) the gate
passed, and with `SameValues` lost the outside share rose only to 0.049,
under its 0.06. The gate now also:

- checks that, with a core beside the worker's, the last half of the
  entries was decoded on a second worker (`lastOpening.split`, reported
  by `openingWork`);
- checks that what entries repeat is one object for each value (accounts,
  notes, merchants, tags, days: as many identities as distinct values);
- limits the worker's own time (`workerUs`, the median of the clean
  openings since review 28; least of three before it) to 2,600 ms,
  about twice the least measured here (1,299 ms);
- (while the app kept a journal) opened the book once more with it
  kept, and checked the mark and that every entry was posted.

Measured 2026-11-24 (FIX-R24) on the development VM at load 5–9 on four
cores (other agents' runs; a quiet host was not to be had), flutter
test JIT, not pinned; each figure the least of three openings (as the
gate took them before review 28; it now takes the median of the clean
openings):

| | worker's own time | outside share | gate |
|---|---|---|---|
| as it is (split, `SameValues`) | 1,269–1,933 ms (8 runs) | 0.027–0.037 | passes |
| second worker lost (`split: false` in `openBookApart`) | 1,394 / 1,664 ms | 0.035 / 0.037 | fails: "half the entries on a second worker" |
| `SameValues` lost (`entryFromJson(j, refs)` in `decodeBook`) | 1,541 / 1,706 ms | 0.048 / 0.051 | fails: "accounts shared" (100,000 for 2) |

After review 23's merge, with the host at load 0.6 for a moment (one-
minute 3.3–6 while the gate ran): worker least 1,290 / 1,758 / 1,563 ms,
outside share 0.026–0.029. The opening's own threads (its worker, the
second one, the collector) make the host's PSI 17–37% of the opening
even at load 0.6, so a witness reading PSI across the opening marked
every one contended. Since review 28 the witness reads PSI in two quiet
windows of 150 ms beside each sample instead (held.dart, `timeHeld`), so
the work's own threads are not counted and another program's load
still is; the PSI across the sample is printed as `psi during`. The
gate's three figures (held share, outside share, the worker's time) are
then each the median of the clean openings (`mediansOf`, five, up to
nine when half were contended), INCONCLUSIVE when fewer than three are
clean, like the share gates. The limits are unchanged.

At this load the worker's time with and without the second worker
overlaps (as review 24 found), so the split is gated by what it leaves,
not by its time; the time limit catches a gross slowing only.

Each half building its entries on its own worker as well (review 24,
item 3: `entryFromJson`, the shape rules and the names there, each half
with its own `SameValues`, the second half's values made one with the
first's after) was tried and not kept: alternated with the change above
on the gate's book, four runs each at load 7–9, the worker's least time
was 1,269–1,933 ms (median about 1,490) without it and 1,498–1,763 ms
(median about 1,610) with it. The experiment is on the local branch
`r24-entry-halves-experiment`, to be measured again on a quiet host or a
phone.

## The journal of postings (host bench, work package 2.0; removed)

Since D174 (2026-12-17, ADR-0014 option B) the app keeps no journal,
and its code has since been removed with the switch that kept it
(`KEEP_JOURNAL`): journal_bench_test.dart, `journal_thresholds.json`
and the gates named below (journal_rebuild_gate_test,
save_parity_gate_test, save_scale_gate_test, parity_hold_gate_test,
journal_writes_gate_test) are gone. A journal an earlier version kept
is let go as the book opens (ADR-0014). What follows is the record of
what was measured while they ran.

`journal_thresholds.json` holds the limits of journal_bench_test.dart
(`BENCH=1 flutter test test/perf/journal_bench_test.dart`): a book of
100,000 entries (70% spending, 2% of it in 3 instalments, 10% income, 15%
transfers, 5% buys of three stocks; 100,017 intents, 212,340 postings) in
the encrypted file, as the app keeps it. Measured on the development VM
(Xeon, shared with other runs at the time, Flutter test JIT), three runs;
each limit about twice the slowest quiet run, rounded, and never above
the limit before it (a figure whose doubled run would be, `save_posting_us`
and `month_report_us`, keeps its earlier limit). Not measured on a phone:
expect about two times these there (the emulator section above).

| key | what | measured, load 1.6–2.6 (2026-11-24, round 2, before D87) | measured, load 15–17 (after D87 and the holdings read on the worker) | limit |
|---|---|---|---|---|
| `open_100k_ms` | the first opening after this version until the book is on the screen: every row read, decoded and brought up once on a worker (`book_opening.dart`, `EncryptedDatabase.workApart`), the holdings replayed there too | 1,131–1,258 ms | 1,706–2,367 ms | 2,700 ms |
| `open_held_ms` | the longest the screen's isolate was held meanwhile: only adopting what the worker made (target < 100 ms) | 90–159 ms (the `Ledger` replayed the holdings here then) | 66 ms | 100 ms |
| `rebuild_100k_ms` | from the start of that opening until every posting is written: the same worker posts the decoded entries (`postBook`, `journalApartChunk` at a time) into one transaction, indexes after, the mark last | 2,839–3,307 ms | 4,710–5,378 ms | 6,000 ms |
| `rebuild_held_ms` | the longest the screen's isolate was held while the journal was posted (the book sent to it as a copy, then collected) | 90–113 ms | 266–315 ms (over its limit at this load) | 250 ms |
| `repost_100k_ms` | posting the whole book afresh later, from the records alone (`postApart`: the posting rules changed, a change the keeper could not follow) | 2,662–2,794 ms | 3,429–6,197 ms | 6,000 ms |
| `parity_held_share` | parity_hold_gate_test.dart: the journal's check of a 100,000-entry book in memory, on the screen's isolate in slices of `workSlice`: the longest the isolate is held, as a share of the whole check run at once (r13 F8). Since WP4-F (PRF-02) the first balance of an account worked out cold is built in slices too (`BalanceService.prepareRunning`), the journal's day sums are read three months a slice and the book's months found in a sliced pass; what is left in one piece is the app's own first month report and card statement (the indexes the screens build too) | — | 0.428 (84 of 197 ms, load ~15, 2026-11-24); after PRF-02, every pair contended (load 8–9, PSI 25–80%, 2026-12-09, not a basis): ratios 0.091–0.399, apart held 73–222 ms, at once 484–884 ms | 0.6 |
| `parity_held_ms` | the same gate's longest hold itself, in ms (review 18): the share stays the same as the book grows, the hold does not, so both are gated. Twice the slowest quiet run, 110 ms, as the rule above. Since review 23 (review 25 finding 8) both are judged on the clean pairs only: the median share and the median sliced hold of the pairs the host did not stall, so an absolute ms figure is no longer read on a busy host | — | 84 ms (2026-11-24, r13); 110 ms (review 18); 95–186 ms (three runs, load 7–10, 2026-11-24, not a basis) | 220 ms |
| `save_check_share` | save_parity_gate_test.dart (WP4-F, PRF-01): a save of last week and the journal's check after it, settled, on a 100,000-entry book in the encrypted store, as a share of the whole check of the same book at once (what every save cost before: the check compared every day of every account). The save gate leaves the check out (`compares: false`). Not a ratio of two books' sizes: the whole check grows with the days the book spans (five years in both), not with its entries, so 3,600 against 100,000 entries was 2.2–6.2 before and 1.1–4.0 after, too close to tell. Judged as `mediansOf` (the median of the runs the host did not stall) | before: 0.95–1.86 (a save and its check 271–434 ms, the whole check 242–363 ms; load 4.4, every run contended, 2026-12-09) | after: 0.013–0.029 (a save and its check 5–13 ms, the whole check 307–640 ms; load 5, one run of nine clean, 2026-12-09) | 0.1 (about 3.5× the worst after, a tenth of the least before) |
| `save_posting_us` | one entry's posting and the journal's mark, one transaction, `synchronous=FULL` | 777–804 µs | 1,055–2,852 µs | 3,000 µs |
| `every_balance_us` | every account's balance today, from the months' sums and this month's postings | 557–908 µs | 582–1,144 µs | 2,000 µs |
| `month_report_us` | a month's income and spending by category | 38–55 µs | 44–63 µs | 130 µs |

When the journal is behind its records at an opening (the app stopped
between a save and its posting), only what each change noted in
`journal_owed` is posted (WP4-F, PRF-08), not the whole book
(`rebuild_100k_ms`). The whole book is still posted afresh, as is safe,
when: a change noted nothing (one written apart, `_writeApart`, as a large
import is; a book migration, `book_migrations`, which forgets the mark);
a change of the accounts or categories; more than `catchUpMost` records
owed; a mark ahead of the records' revision (review 126 LOW-3); and once
when catching up itself fails (review 126 LOW-2). An entry expiring from
the trash as the book opens notes that it keeps nothing the journal reads,
so it no longer forces this (review 126 LOW-4).

Before D51 the rebuild took 11,788–12,698 ms in the screen's isolate
(limit then 26,000 ms). Where the time went at 100k before round 2
(round 1's single worker, load 1.2): reading the rows 258–308 ms, decoding
158–207, making entries 128–173, mapping 54–62, posting 248–308; in SQL the
inserts 785–930, the indexes made after 330, the commit 235–269. Round 2:
the book is decoded once, for the screens and the journal (the read,
decode and entries leave the rebuild); intents and accounts are named by
integer keys in the journal tables (a 100k posting write on 22-character
ids 834–1,013 → 471–506 ms, 30 → 13 MB); every journal query reads through
one of the five indexes (EXPLAIN QUERY PLAN), so none is dropped. The
figures under load 15–17 (four cores) are about twice the quiet ones and
are not a basis for a limit; the emulator bench decides what is next.
Isolates of one group share their collections of garbage: what the
opening's worker leaves is collected while every isolate waits, which is
why the book comes back whole (handed over, not copied) when nothing is
to be posted.

The two journal limits were provisional until the first CI emulator run
(2026-11-24, commit c172444): 3,709 ms to post 100,000 entries afresh,
the screen held at most 28 ms. They are now about twice those figures.

The save gate (save_scale_gate_test.dart) counts the journal's update in
the save it times (still, since D174: it gates the path with the switch
on; the app's save is lighter), so a journal update that grows with the book fails it in
CI on any machine. Posting the whole book afresh happens once (the first
opening after this version, after a restore, after an older version wrote
records, or when the posting rules change). journal_rebuild_gate_test.dart
(`journal_rebuild_block`) gates the longest hold of the screen's isolate
while a 50,000-entry book is posted afresh, as a share of posting it at
once there, judged as every share gate is (below, "How a timing gate is
judged").

| measured | limit |
|---|---|
| 20,000 entries, before review 23 (least of three, full runs): 0.042 pass, 0.056 fail; no quiet figure was ever taken, the limit was copied from the batch writes | 0.045 |
| 50,000 entries, one quiet run: the CI runner (ubuntu-26.04, PSI ≤ 1.0%, steal 0, load per core 0.4, 2026-11-24), five clean pairs: ratios 0.010–0.011, median 0.011; at once held 1,163–1,276 ms, apart 11–14 ms | 0.045 |
| 50,000 entries, not quiet: the host stayed at load 5.7–12 on four cores, every sample's PSI 4.6–76% (2026-11-24, six runs of nine pairs, every pair contended, not a basis). Ratios 0.007–0.096; the median of each run's nine 0.014, 0.017, 0.018, 0.019, 0.019, 0.022; at once held 1,519–2,425 ms, apart 17–150 ms | 0.045 |

The book went from 20,000 to 50,000 entries (review 23): posting at once
grows with the book, the hold apart (one slice of the work, a hand-over)
does not, so the same limit has room instead of sitting next to one 8 ms
slice. The limit was not raised.

## How a timing gate is judged (review 23)

The gates below, the opening's, the save's, the index's,
the page's and the scale scenario are tagged `timing` (dart_test.yaml).
CI and `tooling/run-host-checks.ps1` run the rest of the app's suite at
the default concurrency with coverage, then
`flutter test --tags timing --concurrency=1` without coverage (coverage
slows the code measured and distorts the ratios). A plain `flutter test`
still runs them all. A gate over its limit is measured once more
(`timingGate`, test/support/timing_gate.dart: the measurement is taken
again, never the whole test, so a check that the work is right fails
at once, R136-3) and fails only when over it twice in a row
(audit TST-01): a shared runner's one slow moment no longer fails a pull
request, the limits stay as they are, and a gate passed on its second
run says `OVER ITS LIMIT ONCE` in its output. The host checks write what the gates printed to
`build/timing.txt`, which CI keeps as the `timing` artifact, passed or
not. So that the coverage CI reads (by declaration and
the app's line floor) misses nothing, what only these files reached has
a test of its own in the ordinary suite (review 27): a large book opened
on two workers (`opening_apart_test`), a long CSV read on a worker and
the import's apart/at-once agreement (`import_file_test`), and the
records page's search (`entries_page_test`).

A share gate (`batch_write_block`, `import_block`, `backup_read_block`;
`journal_rebuild_block` and `parity_held` until the journal was removed)
is judged in
`test/support/held.dart`:

- **One timer**: `timeHeld`, a 1 ms timer whose widest gap is the hold,
  in µs, settled 20 ms before and after.
- **A witness of the host around each sample.** On Linux the PSI `some`
  total of `/proc/pressure/cpu` (time some runnable task waited for a
  core), read in two quiet windows of 150 ms just before and just after
  the sample with this isolate idle (the work's own workers and
  collector make tasks wait even on an idle host, review 28), and the
  steal ticks of `/proc/stat` across the whole span; elsewhere a fixed
  loop of about 3 ms timed in the same windows, against the fastest
  seen. A sample is contended past 5% PSI of a window, 1% steal, or a
  loop 1.5 times its fastest. The PSI across the sample (`psi during`)
  and the one-minute load per core are printed, not judged.
- **Interleaved pairs**: apart, then at once, five times; each ratio from
  two runs a moment apart, so a slow drift of the host's load falls on
  both. A pair either of whose samples is contended is dropped.
- **The verdict**: the median ratio of at least three clean pairs against
  the limit (and for `parity_held`, while it ran, also the median hold of
  the clean sliced runs against `parity_held_ms`). When the verdict is not a pass
  and at least half the pairs were contended, pairs are taken on to nine
  and all clean ones judged together; a failure on clean pairs gets no
  second chance. Fewer than three clean pairs is `INCONCLUSIVE: host
  contended (n of m samples clean)`, with every figure: a failure under
  `CI`, a loud skip elsewhere, never a pass. The contention filter only
  drops samples: a hold the code makes appears in every sample, the
  clean ones included.
- Every pair's figures, the witness's with them, are printed with every
  result, pass or fail.

Figures taken on a host at load 7 and more (on four cores) are not a
basis for a limit; the quiet figures below were taken with PSI under
5% throughout.

Five quiet runs of the journal gate were to set its limit at about twice
the worst (never above 0.045). One exists, on the CI runner (above:
worst 0.011, twice 0.022); none could be taken on the development host on
2026-11-24 (load 3–14 on four cores, PSI 1–90% per sample; it was quiet
for a few minutes only, while another run shared it). The limit stays
0.045 until five quiet runs exist.

The CI runner's first run of these gates (quiet: every sample's PSI
0.0–1.0%, steal 0.0%), five clean pairs each:

| gate | ratios | apart held | at once held |
|---|---|---|---|
| `journal_rebuild_block` | 0.010–0.011 | 11–14 ms | 1,163–1,276 ms |
| `batch_write_block` | 0.016–0.036 | 10–23 ms | 646–683 ms |
| `backup_read_block` | 0.023–0.046 | 6–12 ms | 257–278 ms |
| `parity_held` | 0.450–0.568 (limit 0.6) | 68–113 ms (limit 220) | 146–200 ms |
| `import_block` | 0.010–0.112, failed at a median of 0.058 | 17, 53, 94, 166, 184 ms | 1,478–1,741 ms |

The import's apart hold grew pair by pair because `shareOf` kept what
each run made: an import's 100,000 entries per sample piled up on the
screen's isolate (on this host RSS 261 → 1,220 MB over nine pairs), and
each later sample paid for collecting a larger heap. Only the figures are
kept now (RSS 255 → 281 MB over nine pairs), and each sample prints the
process's RSS, so a growth is seen. The first sliced parity run (113 ms)
was charged for compiling; the gate warms up both sides now, as the
others do. `parity_held` has the least room of the share gates on a
quiet runner (median 0.466 against 0.6).

On the development host the same day, under load (every pair contended,
not a basis):

| gate | ratios of nine pairs | apart held |
|---|---|---|
| `batch_write_block` | 0.014–0.171 | 20–226 ms |
| `import_block` | 0.007–0.301 | 25–696 ms |
| `backup_read_block` | 0.040–0.304 | 18–176 ms |
| `parity_held` | 0.214–0.436 | 98–161 ms (limit 220) |

## Loose ceilings beside the shares

A gate judged as a share of the old way (`integrity`, `market_read`,
`trade_run`, `holds_with`, `whole_book_reads`, `tag_reads`, `returns`)
cannot see a slowdown of the code both ways share: both slow down
together and the share stays. Each of these gates also holds the new way's own time to a
ceiling, about ten times the largest measured, loose enough that a busy
runner does not reach it (the gate is measured again once, as any) and
tight enough that a shared slowdown of ten times or more fails. Measured
2026-12-18 on the Linux host (4 cores, load 1.5), two runs, the least of
three tries each:

| gate | figure | measured | ceiling |
|---|---|---|---|
| `integrity` | the check | 4.2–4.4 ms | 45 ms |
| `market_read` | the read | 9.2–9.4 ms | 100 ms |
| `trade_run` | checking 200 trades | 151–164 ms | 1,500 ms |
| `holds_with` | asking 40 saves | 71–79 ms | 750 ms |
| `holds_with prepared` | the first sale saved once prepared | 0.56 ms | 6 ms |
| `whole_book_reads` | 記一筆's reads after a save | 1.95–2.06 ms | 25 ms |
| `whole_book_reads` | the eight reads after a save | 2.53 ms | 30 ms |
| `tag_reads` | the tag reads after a save | 0.65–0.70 ms | 7 ms |

`returns`, judged on medians of pairs (`mediansOf`), holds the median of
its reads after a save under 1,500 µs (measured the same day: 101–137
µs, the least of three tries in each of five pairs).

## Batch writes on the computer (`batch_write_block`, DAT-03)

Not an emulator figure: `test/perf/batch_write_gate_test.dart` runs in the
ordinary `flutter test`. It renames the merchant of 20,000 entries of a real
encrypted book twice: once written at once, and once as the app writes a
change of 500 records or more (`writeApartFrom`: the rows made 8 ms at a
time with the screen drawn between, then kept on a worker isolate through
the same connection, `EncryptedDatabase.writeApart`). It gates the longest
time the main isolate was held, as a share of the rename written at once,
so the gate holds on any machine; judged as above ("How a timing gate is
judged"), with the shared timer in µs (the gate's own ms timer is gone).

| measured (5 runs, Linux host, 2026-11-23) | limit |
|---|---|
| at once: held 772–945 ms; apart: held 14–19 ms, 1,023–1,238 ms in all; share 0.016–0.021 | 0.045 (about 2× the worst share) |

On CI (quiet runners, five clean pairs each): 0.016–0.036, median 0.020
(at once 646–683 ms, apart 10–23 ms); at 2dbf821 0.032–0.043, median 0.040
(at once 419–439 ms, apart 14–18 ms). The pairs are flat (no growth
from pair to pair, unlike the import's before review 28): what moved is
the denominator, the write at once being quicker on that runner, while
the apart hold, most of it the in-memory rename below, stays about 15 ms.
Not a measurement artifact; the room under 0.045 is thin on a fast
runner (an open decision, see the report of FIX-R23).

What is left held includes the rename of the screens' own copy of the book
in memory, which is not the store's. Written apart, the rename takes about
a quarter longer in all; the screen keeps drawing meanwhile. Not yet in the
emulator bench: a phone figure needs a run there.

## A CSV import on the computer (`import_block`, review 12)

Not an emulator figure: `test/perf/import_gate_test.dart` runs in the
ordinary `flutter test`. It imports a CSV of 100,000 lines into the demo
book (since review 86 R86-2, a tenth of them refunds with no 退款對象 and a
fiftieth transfers into the loan with interest, each of which was a pass
over the book and the lines read so far) twice: once at once (`importCsv`), and once as the import page does
(`importCsvApart`: a long file read as CSV on a worker isolate, its lines
and what is found 8 ms at a time with the screen drawn between). It gates
the longest time the main isolate was held, as a share of the import at
once, with the batch writes' limit (judged as above, "How a timing gate is
judged"; the figures below are of the former least of three).

| measured (4 runs, Linux host, 2026-11-24) | limit |
|---|---|
| at once: held 2,101–2,768 ms; apart: held 17–26 ms; share 0.008–0.011 | 0.045 (the batch writes') |
| with refunds and loan interest (9 pairs, host under other agents' load, 2026-12-02): at once held 3,156–3,739 ms; apart held 25–178 ms; share 0.007–0.048, median 0.013 | 0.045 |

What is left held is the garbage collection of the 100,000 entries made.

## A CSV export on the computer (`export_block`, review 86 R86-1)

Not an emulator figure: `test/perf/export_gate_test.dart` runs in the
ordinary `flutter test`. It exports 全部 of the demo book with 100,000
entries more (a transfer every tenth, a split every seventh) twice: once
at once, as the sheet did before (`toCsv` on the main isolate), and once as
the sheet does now (`exportOf` takes the entries and the accounts they
name; `writeApart` sends them to a worker isolate 1,000 entries at a time,
the screen drawn whenever 8 ms are spent, and the worker writes the file
and hands it back whole). It gates the longest time the main isolate was
held, as a share of the export at once, with the batch writes' limit
(judged as above, "How a timing gate is judged").

| measured (9 pairs, Linux host under other agents' load, 2026-12-02) | limit |
|---|---|
| at once: held 1,198–1,491 ms; apart: held 19–82 ms; share 0.015–0.065, median 0.027 | 0.045 (the batch writes') |

Sent to the worker in one message, the 100,000 entries held the main isolate
about 220–400 ms while they were copied; hence the chunks. What is left held
is taking the accounts (one pass over the entries) and the collections the
worker's writing causes in the heap the isolates share.

## A backup's read on the computer (`backup_read_block`, D41)

Not an emulator figure: `test/perf/backup_read_gate_test.dart` runs in the
ordinary `flutter test`. It backs up a real encrypted book of 100,000
records as the app does (`LedgerBackup.write`: the records read
in one read transaction on a worker isolate through the same connection,
`EncryptedDatabase.readApart`, then compressed and sealed on that worker),
and gates the longest time the main isolate was held as a share of the
same records read on the main isolate at once, as the backup read them
before: since review 23 in interleaved pairs, a read at once beside each
backup (no longer one read for five backups, which a lucky-short read
could fail), judged as above. Read there, the share would be 1 or more.
The figures below are of the former middle of five.

| measured (5 runs, Linux host, 2026-11-23) | limit |
|---|---|
| read at once: held 431–641 ms; backup apart: middle of five 16–31 ms (single runs 14–318 ms); share 0.037–0.065 | 0.2 (about 3× the worst share) |

What is left held is the garbage collection of the isolate group: the
worker's allocations (the rows read, the JSON and the sealed chunks) now
and then stop every isolate of the group for a scavenge, which is why one
run in five can be held far longer than the others. It was so before as
well, when only the sealing ran on the worker. Not yet in the emulator
bench: a phone figure needs a run there.

## A restore on the computer (`restore_gate_test.dart`, R155-1, DAT-03)

Not a timing gate: `test/perf/restore_gate_test.dart` runs in the
ordinary `flutter test`. It restores a backup of 100,000 entries (and a
market row, a receipt, a dropped record and a later version's shelf)
into an empty store as the app does (`LedgerBackup.restore`, `accept:
SqlLedgerDataSource.check`), and counts on the screen's isolate the
records checked and the bodies the check decoded (`CheckDecodes`, while
asserts run), the same on every machine. Each chunk's whole pipeline,
the AES-GCM open, gunzip, the chunk's JSON, the check of each record and
its write, now runs on a worker through the staging store's connection
(`EncryptedDatabase.writingApart`, one per chunk, as the write alone was
before); the screen's isolate reads the frame from the file and gets
back only the chunk's count, a file's piece or the totals, so one chunk
is alive at a time, as before. The check decodes a body once (`decodeChecked`),
the version weighed and the record checked from the same JSON; a market
row is read from it too (`checkMarketRow`).

| (100,000 records, 100 chunks) | before (579abb4) | after (WP8-A) | limit |
|---|---|---|---|
| records checked on the screen's isolate | 100,004 | 0 | 0 |
| `jsonDecode` on the screen's isolate | 200,100 (review 155's probe: 2 a record, 1 a chunk) | 0 | 0 (the check's decodes counted) |
| the check's decodes a record (wherever it runs) | 2 (3 for a market row) | 1 | 1 |
| longest hold of the screen's isolate (information, `timeHeld`) | 65 ms a chunk (review 155, load 2.2–2.8); 112–141 ms here (load/core 1.8–2.2) | 14–43 ms (load/core 2.0–2.4: the isolate group's collections) | — |
| the whole restore (information) | 14.5–18.4 s | 14.8–18.6 s | — |

The time spent in all is the same: the same work, on the worker. What is
left held is the collections the worker's allocations set off, which
stop every isolate of the group, as for a backup's read above.

## Pages and services that grow with the book (work package PERF)

Not emulator figures: both run in the ordinary `flutter test`.

`index_follow_gate_test.dart` deletes an entry, puts it back where it was
(as undo does) and moves one to another day on a book of 100,000 entries,
each with what a screen reads right after (the month, an entry by id, an
untouched account's entries), and gates each as a share of working the
entries' indexes out afresh (the least of three runs) after a warm-up,
each change the least of forty tries (tens of µs each, so a try a busy
host preempts is likely, all forty are not; with the fifteen of review 23
one CI run in seventeen measured 43–52 µs for a delete that takes 11–27).
Before, each of these threw every index away (120–150 ms at 100k).

| measured (3 runs, Linux host, load 3–4.5, 2026-11-24) | limit |
|---|---|
| afresh 165–245 ms; entries written lately: delete 30–48 µs, undo 13–23 µs, move 20–34 µs; worst share 0.00023 | 0.0005 (about 2× the worst share) |

An entry written long ago also moves every later one along the list, a
copy that grows with the book: 1.5–2.7 ms at 100k on the host (`BENCH=1`
prints it), not gated.

Since review 148 (WP6-A) the month index is no longer sorted: each entry
goes into a bucket by its day as written, and a month is read out from
its last day to its first, each day backwards, the same order as the sort
gave (`month_buckets_test` holds it to the old sort on random books). Its
date is read once, not about twenty times. Afresh is 151–189 ms against
259–287 ms before, the same host in the same run (load 5–7, 2026-12-15);
the reads are gated by count in `entry_reads_gate_test.dart` (below).

`records_page_gate_test.dart` opens 紀錄 at 360 dp on the demo book and on
it with 100,000 entries more over three years (about 2,800 a month, as
the page bench of review 10), and compares the widgets built again on
隱藏金額 and on a save (counted, the same on every machine), and the
first letter searched for after a save (the least of three, as a ratio).

| measured (Linux host, 2026-11-24) | limit |
|---|---|
| 隱藏金額 686 → 723 widgets (×1.05); a save 692 → 723 (×1.04); first letter after a save 88 → 82 ms (×0.93). Before: 577 → 3,572 and 610 → 3,605 widgets | ×1.5 widgets, ×2.5 time (×2 set by the work package; raised 2026-12-17: CI's runners gave ×1.5–1.7, and ×2.15–2.28 in one run with no change to the code) |

The first letter searched for on a book just opened (`cold`) is timed
after the search text was keyed ahead, as the shell does after the first
frame (`EntryQueryService.prepareSearch`, a `workSlice` at a time between
frames; WP4-F, PRF-03), and the longest slice of that keying
(`prepared`) is gated too. Before, the first letter keyed 100,000
entries' words at once (the limit was 1.2 s).

| measured (Linux host, load 11–14, 2026-12-09) | limit |
|---|---|
| first letter, keyed at the letter (before): 543 ms (the WP4-F probe, load 9) and 873 ms (this gate, load 13) at 100,000 entries more (644 ms with the gate's keying told to stop at once: fails). Keyed ahead (after): 203–305 ms, the demo book alone 141–251 ms (what is left is the page showing what was found); the longest slice of keying 28–49 ms at 100,000 (slices of 8 ms; the rest is collection and the busy host), at most 2.3 ms on the demo book | first letter 450 ms (`_coldUs`); longest slice 120 ms (`_preparedUs`, a quarter of the work at once) |

`sale_cost_gate_test.dart` (review 19, 4.1): on a book of 100,000 entries,
3,000 of them trades of twenty stocks, the sale form's 已實現損益 cost after
a change of the shares (worked out again from the sold stock's own trades,
kept by the entries in book order) and read again with nothing changed
(kept), each as a share of the old way, every entry before the sale
replayed whole; the least of three tries within a run, each share the
median of the runs the contention witness marked clean (FIX-R43: once
0.31 on a busy host when one run decided it). Before, that whole replay ran on
every rebuild of the form, the fold closed or not. That the stock's own
trades give the same cost as all of them is proved in
`test/features/entries/model/compose_form_trade_test.dart`.

| measured (7 runs, Linux host, 2026-11-24) | limit |
|---|---|
| whole 16.7–37.6 ms; a change of the shares 0.68–2.6 ms (worst share 0.086); kept 1–3 µs (worst share 0.00008) | changed 0.2 (about 2× the worst); kept 0.0005 (about 2× the worst, and no less than 1 µs over a 2 ms replay) |

`rebuild_gate_test.dart`: 總覽 builds 79 widgets after a budget changes
(was 153), its title row following the entries rather than the whole
ledger; 111 since 首頁's three cards (2026-12-21), the row of 還能花 also
holding 投資今日 and choosing its layout by all three (an entry and the
amounts shown 33 more too: 900 and 876); an entry and the amounts 596
since 今天 lists the day's records as rows rather than cards. 114 and 599
since the three cards stand in one row at every usual text size
(2026-12-22): a name and its day are a line each.

## Review 32: whole-book work after a save (work package PERF-2)

Host gates in the timing suite, each a share of the old working (kept in
`test/support/whole_book_returns.dart`, `whole_book_reads.dart`, or the
gate itself), the least of three runs. Measured five times each on the
Linux host, 2026-11-25, load 2.1–3.2 on four cores, PSI `some` avg10
0.2–6.1%; each limit is about twice the worst share.

| gate | old working (100k entries) | now | worst share | limit |
|---|---|---|---|---|
| `returns_gate_test.dart`, the 投資 pages' reads after a save (rate, guesses, a holding's rate, next dividend and months) | 40.5–46.6 ms | 2.7–4.4 ms | 0.101 | 0.2 |
| the same after 隱藏金額 (kept) | | 7–13 µs | 0.0003 | 0.0006 |
| a holding's next dividend alone after a save | 19.2–21.6 ms | 18–32 µs | 0.0016 | 0.003 |
| `whole_book_reads_gate_test.dart`, 記一筆's five reads after a save | 19.3–33.1 ms | 2.5–2.9 ms | 0.139 | 0.28 |
| all eight whole-book reads after a save | 36.9–62.2 ms | 3.3–5.8 ms | 0.142 | 0.27 |
| `tag_reads_gate_test.dart`, 標籤與商家's three tag reads after a save (review 86, R86-3; 3 runs, 2026-12-02) | 12.8–35.1 ms | 0.88–1.49 ms | 0.117 | 0.25 |
| the same, a build with nothing changed (kept) | | 5 µs | 0.0004 | 0.001 |

The two whole-book rows were measured again after the month counts
were kept in small mutable records rather than nested Dart records (a
merge of 37 months of 300 merchants went from about 9 ms to 0.8 ms),
five runs at load 2.8–3.2, PSI 3.8–13%; the first five (composer worst
0.227, all eight 0.136) set 0.45 and 0.27; the composer's limit is now
twice the new worst, the eight's is kept (never loosened).
| `integrity_gate_test.dart`, the check at open (warm) | 17.6–20.5 ms | 3.7–6.1 ms | 0.295 | 0.6 |
| `market_read_gate_test.dart`, a five-year market read, day rows read once and old months folded (review 39) | 122–198 ms | 12.9–21.7 ms | 0.11 | 0.22 |
| `trade_run_gate_test.dart`, 200 trades of an import checked | 2,572–2,816 ms | 148–165 ms | 0.063 | 0.13 |
| `holds_with_gate_test.dart`, 40 sales saved one after another, each asked first (FIX-R34) | 630–747 ms | 72–85 ms | 0.122 | 0.25 |
| `holds_with_gate_test.dart`, the first sale save after opening, prepared (`EntryValidator.prepare`, PERF-3) against not | 12.8–16.9 ms | 0.51–0.63 ms | 0.046 | 0.1 |
| the same, the longest step of preparing against that first save | 12.8–16.9 ms | 1.9–2.2 ms | 0.171 | 0.35 |

The `holds_with` row was measured five times on the Linux host,
2026-11-25, load 2.7–3.1 on four cores, PSI `some` avg10 10.6–13.9%.
Its old working is the whole book replayed with each sale (about 16 ms
a sale there, with the list of 100,000 built); now a sale's own stock
is replayed (about 0.6 ms for its 150 trades) and every other stock's
answer kept until a trade of it changes. About 50 ms of the 72–85 is
the first save of each run: the index of the entries by stock (about
30 ms at 100k, made once a book, and read by the 投資 pages too) and
the twenty stocks answered once, about as long as one whole replay;
each save after it takes about 0.6 ms. `trade_run_gate`'s old
working is now `wholeBookHolds` (test/support/trade_book.dart), the
same whole replay, since `holdsWith` no longer is one.

Since PERF-3 the app does that first-save work once the book has opened
(`EntryValidator.prepare`, from shell.dart after its first frame):
the index of the entries by stock, then one stock at a time, each step
between frames (`BetweenFrames`). The prepared rows were measured
three runs, 2026-11-25, Linux host, the order of the entries already
worked out as the month first shown has it (the index alone is then
2–5 ms, the twenty stocks about 1 ms each): the first save fell from
12.8–16.9 ms to 0.51–0.63 ms, the longest step 1.9–2.2 ms. With the
order not yet worked out the first step also works it out (17–30 ms at
100k), unless a page listing a month or an account has worked it out.

What remains after a save: the yearly return of everything still reads
every entry once (about 2 ms at 100k), so the order of its flows, and so
its last digits, stay those of the whole book; 記一筆's reads add up the
months' counts (about 40 months of 300 merchants) and read the last 90
days.

## PERF-4: the market's fold kept after the opening (`market_open_gate_test.dart`)

CI's emulator gave `100k_load_ms` 2,982 ms on 33db6e5 (1,282 on 45a07c9;
the FIX-R41 merge 85bf63b's emulator run was cancelled, so it has no
figure). The bench's book keeps no market rows, and TIDY-1A changed
nothing `load()` reaches; on the host (two cores, a copy of the bench's
setup) the 100k load was 1,229 / 1,754 ms at 45a07c9, 1,397 / 1,569 at
01118ca and 1,186–1,405 at 33db6e5: the emulator figure was not
reproduced. What FIX-R41 did put on the opening's way, for a book with
market history over 400 days old, is the fold's write, awaited while
the journal's posting of the whole book afresh held the store on the
worker: 100,000 entries and five years of day rows opened in 2.9 s
against 1.5 s with nothing to fold (3.6 s against 1.3 s in a second
run). The fold is now worked out on the book's worker, only for the
months not yet one row (none once folded), and kept after the opening,
checked against the rows kept then (`foldStillApplies`).

| Gate | Before (33db6e5) | After | Limit |
|---|---|---|---|
| `market_open_gate_test.dart`, opening with a fold / with none, least of 3 | 1.90 | 1.03–1.08 | 1.4 |

## Review 93: the reads after a save, and a trade's save (WP-e)

`after_save_gate_test.dart` (R93-5), on `tradeBook` (every entry on one
account, 3,000 of them trades of twenty stocks): the first `balance`
and `netWorth(today)` read after an ordinary save, and `usual()` after
a save, each at 100,000 entries against 3,600; a sale saved, edited and
deleted at 100,000, against one whole replay of the holdings
(`readHoldings`), since a trade's cost is its stocks' trades, the same
3,000 in both books. The least of seven tries within a run; each figure
the median of the runs the witness marked clean, INCONCLUSIVE (a
failure under `CI`) with fewer than three.

Measured 2026-12-02 on the Linux host at load 10–17 on four cores,
every run marked contended (PSI 36–100%), so the figures are the
ranges of all runs:

| figure | before (R93-1, R93-2 open) | after | limit |
|---|---|---|---|
| `balance` after a save, 100k / 3.6k | ×50–85 (25–28 ms at 100k) | ×0.98–1.49 (53–72 µs) | 3 |
| `netWorth` after a save, 100k / 3.6k | ×55–81 (26–28 ms) | ×0.98–2.47 (126–301 µs) | 5 |
| a sale saved, edited and deleted, share of one whole replay | 4.6–7.3 (109–206 ms) | 0.20–0.30 (4.6–6.3 ms) | 0.6 |
| `usual()` after a save, 100k / 3.6k (R93-12, not changed) | ×11–17 (2.9–5.8 ms) | ×14–22 (2.1–3.5 ms) | 45 |
| `rate()` of everything after a save, 100k / 3.6k, on books of 60 trades (`tradeBook(lots: 2)`; review 101, R101-6, FIX-R67) | ×7.2 (3.0 ms; 0.41 ms at 3.6k: every entry read for the trades) | ×0.82–1.41 (80–182 µs) | 3 |
| 報表 › 比較 after a save at 100k (this year to today and the same days last year), share of summing both spans from their entries (WP-f, R93-3) | 1.9–2.1 (24–40 ms; 0.41–0.62 ms at 3.6k) | 0.017–0.024 (316–351 µs; 120–219 µs at 3.6k) | 0.05 |

比較 measured 2026-12-08 on the same host, PSI 6–64%, every run
marked contended: before, the gate run on the code before WP-f;
after, nine runs. Making the kept tallies read-only (R107-1, views made
once per tally, nothing copied) cost nothing measurable: 比較 at 100k
301–389 µs with the tallies' maps handed out as they were against
316–351 µs with views, and the year report (`year_report_gate_test`)
2,232–3,716 µs against 2,295–3,482 µs over five alternating runs each. The year report's gate is ×5 of a month report (×4 until 2026-12-17: CI's runners give ×3.4–3.5 and gave ×4.1 twice in one run with no change to the code; the year tallied again from its entries is about ×10).

`usual()` reads the last 90 days, about 9,000 entries at 100k on this
book, and is kept per revision and day; it is gated so it does not grow
further, not made to follow each save (its latest entry and first place
by key would have to be found again when one is taken away).

### Review 111: the recurring items after a save, and the day's turn (WP-m)

Two rows of the same gate. `recurring`: `due` and `upcoming` (總覽's
即將扣款, 定期交易) after an ordinary save, at 100,000 entries against
3,600, the books of `tradeBook(recurring: 8)` (eight monthly items, each
booked every month of three years). Each save grouped every item's
bookings from the whole book again (R111-1); now they are read from
`EntryReader.ofRecurring`, which the entries keep up to date as
`ofHolding` and `refundsOf` are, and a booking put back looks among its
item's bookings alone. `dayTurn`: the ledger's day turned (`checkDay`)
and the first trade saved on the new day, on `tradeBook(lots: 2, ahead:
200)` (60 trades, and a buy an old book dated on each of the next 200
days), as a share of one whole replay of the holdings. The turn replayed
every holding from every entry and left them unfollowed, so the trade's
save replayed them all again (R111-2); now the turn replays the stocks
with trades dated between the two days (and those of the short trades
kept) and the save follows its stock alone.

Measured 2026-12-08 on the Linux host at load/core 2.9–3.6, every run
marked contended (PSI 53–100%), so the figures are the ranges of all
runs, two gate runs each:

| figure | before | after | limit |
|---|---|---|---|
| `recurring`: `due`+`upcoming` after a save, 100k / 3.6k | ×9.6–26.9 (8.3–23.9 ms at 100k; 0.57–1.0 ms at 3.6k) | ×0.87–2.16 (0.51–1.07 ms; 0.42–0.86 ms) | 5 |
| `dayTurn`: a day's turn and the first trade saved on it, share of one whole replay | 1.70–3.06 (16–26 ms; the turn alone 0.88–1.05, 7.2–13.2 ms) | 0.035–0.054 (0.37–0.57 ms) | 0.1 |

What is left of `recurring` at either size is each item's own work (its
months of days due, its bookings), the same in both books.

### Review 113: what falls due, once per change (WP-u)

`plan`, a row of the same gate: what the notifications and the calendar
work out after an ordinary save, on any tab, as they follow the book
(`Notifier.sync`: the budgets past their mark, then `planFor`;
`CalendarSync.sync`: `dueReminders()`), every reminder asked for, at
100,000 entries against 3,600, the books of `recurring` with five
budgets (two categories', all spending's, a carried one, a tag's). Before,
each change worked out `dueReminders()` three times and
`budgetCrossings` twice, on two books (R113-4); now one book per ledger
(`reminderBookOf`) keeps both per ledger revision and day
(`ReminderBook.keptPerChange`), and each asks it for the one answer.
`shared_plan_property_test.dart` holds the plan, the tags wanted, the
budget notices and the calendar's events to what a book made afresh for
each call gives, over random saves and day turns past month ends.

Measured 2026-12-08 on the Linux host: before (WP-m merged) one gate
run at load/core 0.6, four of five runs clean, and three more taking
turns with the code after at load/core 1.9 (contended); after, five gate
runs at load/core 0.6–2.1, nearly all contended (PSI 30–76%). The
ranges of every run, each the least of seven tries:

| figure | before | after | limit |
|---|---|---|---|
| `plan` after a save, 100k / 3.6k | ×1.8–2.1 clean (2.6–3.9 ms at 100k; 1.3–1.9 ms at 3.6k; 2.6–6.0 ms contended) | ×1.4–3.1 (2.2–3.9 ms at 100k, 5.0 once contended; 1.1–2.4 ms) | 6 |

The same three reads, the least of 30 after a save each, outside the
gate: 2.0–2.1 ms at 100k before, 1.6–1.9 ms after (2.4 once
contended) (0.96–1.13 and
0.85–0.88 ms at 3.6k); asked again within the same change (as the
second and third callers did), 0.83–0.98 ms before, 0.43–0.57 ms after,
which is `planFor`'s own alerts, the same at either size. R113-4's
6.5–11.2 ms at 100k was before WP-m, whose `ofRecurring` took the
whole-book walk out of the first `dueReminders()`. What still grows
with the book is the budgets' month (`allowance` of a carried budget
and `spentAgainst`: 0.7 ms at 100k against 0.05 ms), each worked out
once per change now.

### Review 112: 更多's count of 待檢查紀錄 after a save (WP-r)

A row of the same gate. `review`: `ReviewList.of(ledger).count`, what
更多 shows in red, after an ordinary save, at 100,000 entries against
3,600, the books of `tradeBook`. Every change mapped every entry through
`BookMapping` again and walked the book once more for 找不到的帳戶
(R112-4); now the ledger keeps the records in an old shape, and those on
找不到的帳戶, change by change (`ReviewIndex`, which the entries tell of
each entry added or taken away): a save maps its own entries, and every
entry is mapped again only when the accounts or the categories changed,
or the changes were not followed one by one (the book read again, many
entries added at once). A property test (`review_index_test.dart`) holds
the list and the count to a whole-book rebuild after each of many random
changes.

Measured 2026-12-08 on the Linux host, nine runs each (the ratios of every
run, as most were marked contended):

| figure | before | after | limit |
|---|---|---|---|
| `review`: 更多's count after a save, 100k / 3.6k | ×30.5–60.8 (73–88 ms at 100k; 1.4–2.6 ms at 3.6k) | ×0.88–1.27 (73–94 µs; 70–84 µs) | 5 |

What is left at either size is the records listed (the book's few in an
old shape), put in the order written, the same in both books.

### Review 116: the same count with 10,000 records listed (WP-ae)

`flagged`, a row of the same gate: `ReviewList.of(ledger).count` after an
ordinary save on a book of 100,000 entries with 10,000 listed
(`tradeBook(foreign: 10000)`: US\$ spending with no worth at home, as an
old foreign book keeps thousands), against `review` at 3,600. Every ask
built and sorted the whole list of records listed again, and 待檢查紀錄
made an item of each (R116-1). Now `ReviewIndex` gives the same lists
until an entry flagged, or one the holdings leave out, comes or goes, or
the holdings leave out others; `ReviewList` keeps its items and count
for each answer, and stops at the first fix older than 30 days (R116-6).
The property test (`review_index_test.dart`) holds the lists to a
whole-book rebuild, and the very lists kept after a save of another.

Measured 2026-12-09 on the Linux host, nine runs each, every run marked
contended (other work on the host), so the ratios of every run:

| figure | before | after | limit |
|---|---|---|---|
| `flagged`: 更多's count after a save, 10k listed at 100k / `review` at 3.6k | ×98–182 (5.7–9.3 ms) | ×0.060–0.082 (3–5 µs) | 5 |

A save of a record listed (put right, or moved) still builds the lists
again: 5 ms or so with 10,000.

## Review 106: a card's balance read cold, heavy in instalments (`instalment_balance_gate_test.dart`)

FIX-R72 billed each instalment on the statements as they come, walking
every statement of a plan with a full `cycleFor` (seven months of closes
each), and `billedPeriods` did it again on every balance read. On a book
of 100,000 entries from 2021, half on a card closing on the 31st and
20,000 of those in 24 or 36 instalments, `balance('card')` on a ledger
just made (its accounts and entries new, so nothing kept from a run
before) took, on this container:

| | with instalments | without | share |
| --- | --- | --- | --- |
| before FIX-R72 (`7dbb674`) | 1,006 ms | 58–61 ms | 17 |
| FIX-R72 (`1628e4c`) | 6,700–7,200 ms | 50–85 ms | about 110 |
| now | 680–930 ms | 56–74 ms | 12–14 |

Now the walk is one pass over the scheduled closes (`statementCloses`),
each month's closes worked out once per schedule, and `billedPeriods`
counts the steps kept with the entry. The gate is the share of the same
book with every purchase paid at once, the least of three runs each: at
most 30, about twice the share before FIX-R72, which the regression
(about 110) is far over.

## Review 117: 看過了 on 20,000 fixes (`seen_fixes_gate_test.dart`, R117-1)

看過了 on the auto-fixed heading of 待檢查紀錄 marks every fix of the last
30 days not seen yet: just after the upgrade, every fix book step 9 made.
Each fix was matched against every fix marked, in the ledger's copy
(`BookSettingsRepository.markSeen`) and again in the row as it is written
(`autoFixesSeenBody`). Now each is found by its key (`AutoFix.key`, what
`sameFix` compares) in a set. Measured by the gate on this container,
2026-12-09, the least of three runs each (before: the code of `5deac56`;
now: three runs of the gate):

| 20,000 fixes | before | now | limit |
| --- | --- | --- | --- |
| `markSeen` | 2,625 ms | 5–7 ms | 500 ms |
| `autoFixesSeenBody` (the row read and written whole) | 1,430 ms | 110–117 ms | 500 ms |

## Review 144: transactions per action (journal_writes_gate_test.dart, R144-4, R144-5; removed)

Removed with the journal (ADR-0014); kept as the record of what it
counted.

A count, not a time: every transaction is synced to the disk
(`synchronous=FULL`) on the screen's isolate, 2–30 ms each on a phone and
next to nothing on a desktop, so no timing on the host would show it. The
gate keeps a real encrypted book with its journal (200 entries, 102
accounts) and reads the write-ahead log's own frame headers (the store's
connection is exclusive): a frame that sets the database size ends a
transaction. Counted the same on any machine.

| action | before (e6b3748) | after | limit |
|---|---|---|---|
| one record kept | 2 transactions, 23 pages | 2, 15 pages | 2 transactions, 15 pages |
| one record taken away | 4 | 3 | 3 |
| 20 picked and taken away | 23 | 3 | 3 |
| first record after the book opens (review 145 R145-4) | 2, 23 pages | 2, 15 pages | 15 pages |
| a buy of 2019 and one of weeks ago, two stocks, taken away together (R145-2) | 88 pages (1,011 intents posted) | 35 pages (21) | 40 pages |

The two left for a record are the records' own and the journal's
(ADR-0014: the journal follows the records and is posted afresh from them
should it be behind). The third when taking away is the trash's clock
(R140-8). The pages are the record and its index, the journal's intent,
postings, sums and mark; the journal's account table is written only when
the tree changed (`AccountTree.changes`).

Review 145: the book's opening took the account table as unknown, so the
first record kept after it wrote the whole table again; it is now known
as kept when the tree the journal opens with is the table's own. Taken
away together, records of two streams were each posted again from the
earliest of them: the second stock's 1,000 buys from a buy of 2019. Each
stream now starts at its own change (a stream reached through another
intent, at that intent).

## What an open book keeps (`heap_gate_test.dart`, WP4-M1, PRF-04)

The heap a book of 100,000 entries adds once open as the app opens it
(the search's words worked out; until the journal was removed, with the
journal kept and posted, which the limit was set with), read
through the VM service after a full collection: the same book gives the
same figure to within a few hundred KB on every run, whatever the host's
load. It runs only when asked (`MEMORY_GATE=1 flutter test
--enable-vmservice test/perf/heap_gate_test.dart`), as
`tooling/run-host-checks.ps1` does for the app, naming the file: `--tags
memory` alone loads every test file to find it, about 19 minutes (review
147 MED-3). CI keeps its output as the `memory` artifact;
`MEMORY_GATE_COUNT=300000` measures another size, printed, not gated.
The book is written on an isolate of its own first, so what the writing
made is not counted, and added as an import adds it, the write rules
checked: the book holds every entry written (its instalment purchases
on a credit card; review 147 LOW-2: on cash and bank they were refused
by `InstallmentsOffCard`, and every run logged `figures differ`).

RSS is printed beside it, as information only: the same 300,000-entry
book opened twice read 587 and 924 MB after opening (PRF-04 probe,
2026-12-15), as much as a collection has or has not run, and the
opening's garbage (decoded on workers of the same isolate group) is most
of it; after a collection the same books read 567 and 715 MB.

| | before (3ed0f03) | after (WP4-M1) | limit |
|---|---|---|---|
| book at 100k, KB per 1,000 entries | 516 (50 MB; twice the same) | 377 (36 MB) | 400 |
| book at 300k, KB per 1,000 entries | 506 (148 MB) | 367 (107 MB) | — |
| one `Entry` itself (`entryShallow`; every entry's the same, `_More` apart) | 240 B | 96 B | 96 B |
| RSS after opening 100k / 300k (information) | 434–503 / 1,158 MB | 460 / 1,073 MB | — |

Measured on the development host (x64 JIT, no compressed pointers;
arm64 release builds hold references in 4 bytes, so a phone's figures
are smaller, in the same proportion). What the book keeps after the
change, by class: `Entry` and its `_More` 98 B on average, the
search's words per entry (`EntryQueryService._words`, kept per PRF-03),
the indexes' lists and the entries' ids. The limit is the figure after
the change with about 6% to spare: an entry back to every field its own
(516) fails it, and so does `Entry` growing by one field (104 B). That a
plain entry makes no `_More` (about 160 KB per 1,000 more if it did) is
held by the book's limit and by the count of `_More`, no more than the
entries with a rarely set field (the book's instalment purchases, about
1%). Both classes are matched by name and by `package:ledger_entries`.
With the book made valid (review 147) it reads 380 KB per 1,000 entries
(2026-12-15).

## What opening and a backup take at their peak (`memory_peak_gate_test.dart`, WP4-L10, PRF-04, PRF-05)

`heap_gate_test` measures what an open book keeps. This gate measures
the most memory two whole-book reads take while they run: a backup
(`LedgerBackup.write`) and the opening (`load`, then the journal
settled). Each figure is the highest heap of the isolate group (VM
service `getIsolateGroupMemoryUsage`) and the highest process RSS,
sampled every 5 ms on an isolate of their own, less the figure before
(after a full collection) (`test/support/memory_peak.dart`). The book is
`many_entries_book.dart`, the same book `heap_gate_test` opens, written
on an isolate of its own first. The backup runs first, because the
opening's garbage would lift the RSS the backup starts from and hide
its peak. The gate runs only when asked and by its file alone, like
`heap_gate_test`: `MEMORY_GATE=1 flutter test --enable-vmservice
test/perf/memory_peak_gate_test.dart`. `tooling/run-host-checks.ps1`
asks for it for the app, and so CI's `flutter-host` job runs it (review
149 R149-3): right after the heap gate, in a `flutter test` run of its
own, so neither gate's book or garbage is in the other's figures. Its
PEAK line goes to `build/memory.txt` with the heap gate's HEAP line,
kept as the `memory` artifact whether it passed or not. It takes about
70–90 s on the development host (the 300,000-entry book written, then
measured), the heap gate about 25 s: about two minutes more of the
job's 40, whose app suite takes 8.5–12. `MEMORY_GATE_COUNT=100000`
measures another size, printed, not gated.

Before the change, both read the store whole on a worker: every row
(and, for the opening, every decoded map) was alive at once. After it,
the backup reads the store a page of rows at a time (`pagedReadPage`:
1,000 then, 250 since WP12-B; `EncryptedDatabase.readPaged`), sealed as it is read: the gzipped
chunk for each target, then the plain rows are dropped. The store is
never held meanwhile (review 149 R149-1): a record changed or dropped
while the backup reads is kept aside, as it was, in a table of the
connection's own in memory, and read so; at most 2,000 of them
(`pagedReadAside`) before the attempt is made again, except on the
last attempt. What a backup takes therefore grows with what is written
while it runs, never with the book; the gate writes nothing meanwhile. With this (2026-12-15, two runs) the 300,000-entry
backup read +17 and +48 MB heap, +8 and +32 MB RSS, and the opening
+372 and +457 MB heap, +455 and +481 MB RSS: all under their limits. The opening reads the small
shelves whole and the entries a page at a time (`ApartStore.pagedOn`).
The helper's tail of a split opening is read by the helper itself
through the same connection (`ApartStore.beside`), so its rows are not
copied between isolates.

Measured with the book made valid (review 147) and the baseline read
once the group's heap has stopped shrinking (2026-12-15):

| (MB above the start, development host, x64 JIT) | before (9f4e6c0) | after (WP4-L10) | limit |
|---|---|---|---|
| opening 300k, heap | 600–643 (3 runs) | 412–454 (5 runs) | 520 |
| opening 300k, RSS | 612–663 | 468–492 | 560 |
| backup 300k, heap | 226–279 | 22–156 | 180 |
| backup 300k, RSS | 231–248 | 18–112 | 170 |
| opening 100k, heap / RSS (information) | 188–191 / 202–218 | 147–150 / 169–174 | — |
| backup 100k, heap / RSS (information) | 69–72 / 64–68 | 0–26 / 0–19 | — |

The gate is at 300,000 entries. A heap read while work runs counts its
garbage until a collection comes, and when one comes moves the figures
by tens of MB: the same backup of 300,000 entries read 22 and 156 MB.
At 100,000 entries a whole-book read is not far enough above that
noise (a paged backup read 0–77 MB over the runs, the whole read about
70). At 300,000 entries every figure read before the change is above
its limit and every one after is below it, and the gate takes about a
minute.

The backup's peak no longer grows with the book: what it holds is one
page and one chunk being sealed for each target. The opening's peak
still grows. A book large enough to split its opening (`splitOpeningAt`)
decodes both halves into maps (`DecodedRecords`) before any record is
built, and those maps are most of what is left. With the split turned
off for a probe (the book before review 147), the 300,000-entry
opening peaked at +153 MB heap and +252 MB RSS, but took longer. Building the records on the workers
instead of the maps is the next step, not taken here. Each limit sits
between the highest figure after and the lowest before. Going back to
reading the store whole fails all four.

## Review 148: entry reads per action (`entry_reads_gate_test.dart`)

Not a timing gate: each read of an entry's date or amount is counted
(`EntryReads`, only while asserts run), the same on every machine. The
book is the demo book with 100,000 entries more over three years (100,448
in all), as review 148's probe had it.

| action | before | after | limit |
|---|---|---|---|
| the first 總覽 of a book just put together (WP6-A: the month index by day, the first day read from it) | 2,116,562 (21.07 an entry) | 104,981 (1.05 an entry) | 1.2 an entry |
| 總覽 › 上個月 (WP6-C: a month's income, spending and dividends kept with the month's list, `MonthTallies.sumsOf`, the one source `ReportService` reads) | 25,192 (2,750 entries in the month, about nine passes) | 5,953 (the month's sums once, 2,744; the rest is 每日's day by day spending) | 2.5 an entry of the month |
| 預算管理 › 選月份 (WP6-C: the whole budget and each month's budget read the same kept spending) | 101,724 | 25,077 (nine months summed once each) | 30,000 |
| 更多 opened, the book shown first (WP6-B: `ReviewIndex` maps the book between frames after the first screen, 2,000 entries a step, `Ledger.prepareReview`) | 254,730 (200,896 of them mapping every entry) | 53,834 (its tags and balances; the 200,781 reads of mapping the book are paid between frames after 總覽) | 60,000 |
| 更多 opened again after a category added and an account renamed (WP6-B: only an account's kind or currency, or a category name moving side, maps again, and only the entries naming it) | 200,899 | 3 | 100 |

## Review 152: reads after a save (`entry_reads_gate_test.dart`)

The same book and counter as review 148's table above; one spending entry
saved today, the app shown again, then the place reached. The demo book's
day is 4 October, so this month holds 382–384 entries, 54 of them tagged.

| action | before | after | limit |
|---|---|---|---|
| 記一筆 after a save (WP7-C: what is usual grouped a month at a time in `MonthTallies`' kept counts, `alikeSince`; the month the 90 days start in kept from that day on; `categoriesByUse` from each month's kept counts; a month's newest day read once with its counts) | 35,966 (90 days walked again, each date read three or four times) | 507 (this month's grouping, 385; the rest the form and this month's other counts) | 3 an entry of this month (2 before 記一筆's account row, 2026-12-21, read when each account was last used) |
| 記一筆 › 收入 after a save | 56,760 (spending's and income's usual each walking 90 days) | 518 | 3 an entry of this month (2 before 記一筆's account row, 2026-12-21, read when each account was last used) |
| 記一筆 › 轉帳 after a save | 53,648 (spending's usual and the transfers' each walking 90 days) | 528 | 3 an entry of this month (2 before 記一筆's account row, 2026-12-21, read when each account was last used) |
| 標籤與商家 after a save (WP7-D: the latest tag's card summed a month at a time, `TagSums`, merged newest month first; `latestTagged` reads a date once) | 58,350 (14,300 entries of 家用 summed again, four reads each) | 698 (the tag's card for this month, about 216; the merchant card's spending of this month, 371; the rest this month's tag counts) | 4 a tagged entry of this month, 1 an entry of this month, and 500 |

The 標籤與商家 limit (1,098 on this book: 54 tagged of 382 entries this
month) counts the month's entries as well: the page also sums this
month's spending for its merchant card, one read a spending entry, which
is not the tag's card's. Late in a month that share grows with the
month, so the limit grows with it rather than with the tagged entries
alone.

## Review 152: what an opening reads before it decodes (`opening_reads_test.dart`, R152-1)

Not a timing gate: `infrastructure/storage/test/opening_reads_test.dart`
counts the rows of the records table each statement reaches (a view of
the table that counts as it is read, on the store's own file and
schema), the same on every machine. Its book: 100,000 entries and 200
records of the shelves of few records, before, among and after them.
Before the entries are decoded, the opening's worker read the few
records with `shelf <> ?` (every row tested) and found where the last
half of the entries starts by walking back half of them
(`placeFromEnd`), before either worker started. It now reads the few
records through the two ranges of the shelf index on either side of
`entry` (`rowsButQuery`, `ORDER BY +seq`), and splits at the middle of
the places kept (`splitPlace` of `ApartStore.ends`: `min(seq)` and
`max(seq)`, one row each). Where the split falls only shares the work;
each entry is still read once, in order (`opening_apart_test`).
`encrypted_database_plans_test` keeps every plan of the store's
statements (`SCAN rows` only for the whole snapshot and the count).

| (100,000 entries) | before | after | limit |
|---|---|---|---|
| rows tested, the few records (`rowsBut`) | 100,200 | 200 | 1,000 |
| rows tested, where to split (`placeFromEnd` / `ends`) | 50,075 | 2 | 1,000 |
| pages read from the file, cold, the few records | 7,178 | 23 | — |
| pages read, where to split | 3,584 | 6 | — |
| pages read, the whole opening (with `countOn` 567 and the entries 7,178) | about 18,500 | about 7,770 | — |
| time on SQLCipher, the few records / where to split (median of 5, information) | 90 / 44 ms | 1.7 / 0.1 ms | — |

The pages are SQLite's cache misses (`Database.status`, each a page
decrypted) on a connection of its own, the book of review 152's probe
(the file 7,761 pages). `open_100k_ms` (`BENCH=1 flutter test
test/perf/open_gate_test.dart`, two runs each, alternated, load 4.5–5.5
on four cores, 2026-12-15): median of the clean openings 1,399 / 1,207
ms before, 1,500 / 1,208 ms after; the least 1,107 ms both. The 130 ms
saved is under what a busy host moves the opening by, so it is not seen
there; it is in the counts above, and on a phone, whose decryption is
two to four times slower, it is about 250–500 ms. The memory gates are
unchanged by it (2026-12-15, after): `heap_gate_test` 380 KB per 1,000
entries (limit 400); `memory_peak_gate_test` opening 300k +427 MB heap,
+487 MB RSS (limits 520 / 560, 412–454 / 468–492 before), backup +2 /
+2 MB.

## Review 155: work per touch and per frame on the charts (counts)

Not timing gates: each figure is counted in a widget test on the host, the
same on every machine. A chart's text layouts are those `layoutText`
records while `debugLaidOutText` is set (`packages/design/lib/paint.dart`);
a rebuild is an element built again (`debugOnRebuildDirtyWidget`).

| action | before | after | limit (test) |
|---|---|---|---|
| 個股走勢圖: a drag of 30 moves over ten years of closes (2,610) with a buy each month (120): buys read (WP8-B: the first buy's day read once per list of buys, not by `_from` in each `_dotOf`) | 392,760 (13,092 a move) | 0 | 0 (`holding_price_chart_touch_test`) |
| the same, 1年 picked after it: buys read | 14,640 | 120 | 2 a buy |
| the same drag: elements built again (WP8-B: what the finger reads is a `ValueNotifier` heard by the reading and the line alone) | 1,167 (`Segments` 27, `LegendKey` 27: the whole card each move) | 141 (the reading and the line) | `Segments`, `LegendKey` 0 |
| the same drag: price labels laid out / left undisposed | 108 / 108 | 108 / 0 | 5 a paint / 0 |
| 財務報表 › 收支 bars growing in (8 frames on the host; 36–72 on a phone): labels laid out, 12 bars (WP8-C: each label laid out once in `PeriodBars`' state, let go of when the stretches' words change, the theme turns or the fonts change) | 96 (12 a frame) | 12 (the first frame) | the bars, once (`period_charts_test`) |
| the same, 60 / 120 bars (自訂 5 / 10 years; labels `1月`–`12月`, kept by their words) | 480 / 960 | 12 / 12 | — |
| a drag of 40 moves across 12 / 60 / 120 bars: labels laid out | 144 / 2,400 / 4,800 | 12 / 12 / 8 (each month's label in bold, once) | 2 a bar |
| 財務報表 › 收支, a year's bars dragged across, 9 picks: elements built again (WP8-C: the stretch picked a `ValueNotifier` heard by `PeriodBars` and `ReportReadout` alone; the buckets kept with the report) | 3,411 (about 379 a pick: hero, span switch, steps, cards, tabs) | 153 (17 a pick) | 60 a pick; `ReportHero`, `Segments`, `StepSwitch`, `CardGrid` 0 (`reports_page_state_test`) |

Where the bars are narrower than their widest label (自訂 has no cap on
its months: ten years is 120 bars, 2–7 px each), only every k-th label is
drawn, k = ⌈widest ÷ bar⌉, with the one picked always and those it would
run into left out (`period_charts_test`: 120 bars at 360 px draw no more
than fit, none over another). Where every label fits, as a year's twelve
do, all are drawn as before. Each stretch still reads out under the chart
when tapped or dragged over.

財務報表 › 分類's blocks (WP8-F, R155-9): the change on last year (▲ 12%)
is measured by the design system's `wordsWidth`, unscaled as it is drawn
(`scaler: TextScaler.noScaling`), kept with the other widths, where
`report_blocks.dart` laid out a `TextPainter` of its own on every layout
of every block. A block built again measures nothing (`wordsLaidOut`
unchanged, `report_blocks_test`); a new change is measured once. Where
the phone draws text bold it is now measured in bold as `Text` draws it
(w700), not at w800, so it is no longer measured wider than drawn.

## Review 155: an import's duplicate check (`modules/import_export/test/calc/import_matching_index_test.dart`, R155-5)

Rule 2 of the matching (an entry of the book stands for one line of a
file with no 編號) looked a line up by walking its month and making
every entry's `sameEntryKey` again, once for `_heldAs` (twice for a
line marked 改記支出), once for a positive 支出 of a signed file
(`_claimBookedAsSpending`) and once for a line with no 類型 held the
other way round (`_heldTheOtherWay`). `SameEntries` makes each month's
keys once, when a line of it is first looked for, and hands the
entries the same as a key in the month's order: whichever the walk
stopped at, the look stops at. The gate counts `sameEntryKeysMade`.

| (one month, a CSV of the bank's) | before | after | limit |
|---|---|---|---|
| keys made, 3,000 entries, 500 lines none in the book | 1,500,500 | 3,500 | M + 2L = 4,000 |
| keys made, 3,000 entries, 500 lines all in the book | 657,132 | 3,500 | 4,000 |
| keys made, 300 entries, 100 lines (either) | 30,100 / 11,162 | 400 | 500 |
| time, 3,000 / 500 (information, one run on a busy host) | 656 / 624 ms | 57 / 40 ms | — |

The outcome is the scan's to the line: 1,000 random books and files
(marks of 改記支出, refunds, two the same in the book or the file,
signed and plain 支出, lines with no 類型 read either way, two months)
read as the build before the index read them
(`import_matching_index.golden.txt`, written by it).

## Review 155: what the background backup opens in the phone's folder (`FolderMarksTest.kt`, R155-6)

To let go of what the plan does not keep, the job told the folder's
backups apart by the revision and lineage in each one's header, read
through the folder's provider at every run: two openings a file (the
header's length, then the header). The headers never change once
written; `FolderMarks` keeps what was read in `delivered.json`
(`marks`, by document id and last change, for one folder and one set of
versions read) and reads only the copy just written and any file new or
changed. Counted on a fake folder after a year of daily backups (7 days,
4 weeks, 6 months: 14 files kept, 17 at most), the write itself aside:

| openings per run | before | after |
|---|---|---|
| the list | 1 | 1 |
| the copy read back | 2 | 2 |
| the others' headers | 2 × 14 = 28 (2 × 17 = 34 at most) | 0 (2 a file new or changed) |
| in all | 31 (37 at most) | 3 |

What is let go is the same as when every header is read, for 400 days
of runs (`whatIsLetGoIsTheSameAsWhenEveryHeaderIsRead`).

## Review 156: large writes beside the paged reads (`row_writes_cost_test.dart`, R156-1)

Since WP4-L18 the paged reads' TEMP triggers on `rows` were made as the
store opened, and SQLite builds a table's triggers into every statement
that changes it as it is prepared (one upsert: 4.5 µs, 66–82 µs with
them, review 156 p20); `RowWriter` prepared each statement afresh for
each record. So every large write, with no backup anywhere near, was
five to nine times slower. Now the triggers are made as the first paged
read starts and dropped once none is registered (`startPagedRead`,
`endPagedReads`), and a write prepares each statement once
(`RowWriter._sql`, let go as its transaction ends).

Two gates, in `infrastructure/storage/test`, neither a time:
`paged_read_triggers_test` checks as facts that a store opened, and one
whose last read ended, keeps no trigger on `rows`, and that a write of
5,000 changes of every kind prepares 8 statements
(`RowWriter.prepared`). `row_writes_cost_test` writes 20,000 records
in one write and judges it as a share of the same records written
through a bare in-memory connection in the same process (each statement
prepared afresh, no triggers): the quickest of five writes by the store
over the quickest of five by the bare connection, taken in turn, so one
busy moment of a shared machine does not set the share; with no read,
after one and beside one (a read waiting at its second page); over the
limit once, measured again (TST-01).

| (host, load 8–10 on 4 cores, 2026-12-16) | before (579abb4) | after | limit |
|---|---|---|---|
| share of the bare write, no read | 4.5–6.6 | 0.18–0.20 | 3 |
| share, after a read | 7.5–8.4 | 0.25–0.36 | 3 |
| share, beside a read | 10.3–12.0 | 1.25–1.44 | 3 |
| statements a write of 5,000 changes prepares | 8,002 (one a statement run) | 8 | 8 (exact) |
| 100,000 records put in one write (review 156 p17, no read / after one) | 9,132 / 8,981 ms | 346–455 / 347–394 ms | — |
| the same 100,000 changed | 9,191 / 8,809 ms | 410–459 / 376–447 ms | — |
| `writeApart` dropping 50,000 | 2,697 / 2,441 ms | 365–371 / 215–301 ms | — |
| one record a write, median (3,000 writes) | 352 / 321 µs | 189–225 / 158–165 µs | — |

L17 (before the triggers came at the opening), on review 156's machine:
100,000 put 908–993 ms with no read, 8,466–8,590 ms after one; the
writes are now faster than L17's with no read as well, since a write no
longer prepares a statement per record.

## Saves beside a backup's paged read (`paged_read_save_bench_test.dart`, R160-1, WP12-B)

A backup reads the book a page at a time on a worker through the
screen's connection (`readPaged`); a save on the screen's isolate
(`EncryptedDatabase.write`, synchronous) waits for the statement the
worker is stepping, and a page a save lands in is read again (the
worker's `_quietly`). Review 160 measured the tail beside the 1,000-row
pages: p95 2–14 ms, max 8–34 ms (no read: p95 0.8–1.9 ms). A bench, not
a gate (times on a shared host): `BENCH=1 dart test
test/paged_read_save_bench_test.dart` in `infrastructure/storage`
(`PAGES`, `ROUNDS`, `RECORDS`, `DIR`). 100,000 records of about 200
bytes; each round reads the book once per page size, the sizes taking
turns, with a save every 2 ms for as long as the read runs, then 50
saves with no read, then the same read alone. Each save's wall time,
and that time less the waits of its thread for a core
(`/proc/thread-self/schedstat`), which the host's other work causes,
not the read. The worker seals each page as a backup does (JSON,
gzip).

Development host, 4 cores, shared (other agents' builds and tests), the
file on tmpfs (`DIR=/dev/shm`: the disk was shared too, its PSI `full`
up to 49%, and on disk every page size, the saves with no read among
them, had stalls of 25–440 ms from it), 3 runs of 5 rounds, load
2.7–3.1, 2026-12-16. µs; "less waits" is the wall time less the waits
for a core:

| page | saves | p95 wall / less waits | p99 wall / less waits | max wall / less waits | read beside the saves | read alone |
|---|---|---|---|---|---|---|
| no read | 750 a run | 238–290 / 234–290 | 377–448 / 355–448 | 1,023–2,091 / 608–2,091 | — | — |
| 1,000 (before) | 1,889–2,085 | 840–920 / 741–820 | 4,283–5,801 / 2,478–4,676 | 8,848–9,847 / 6,706–8,714 | 1,179–1,759 ms | 570–614 ms |
| 500 | 1,240–1,444 | 1,024–1,356 / 718–916 | 4,797–6,209 / 3,216–5,374 | 8,967–12,207 / 6,566–9,960 | 845–1,440 ms | 581–625 ms |
| 250 (now) | 1,202–1,307 | 757–951 / 694–888 | 1,948–2,631 / 1,025–1,575 | 7,893–9,609 / 7,893–9,609 | 757–1,158 ms | 545–611 ms |

What decided it:

- The tail. At 250 the p99 is about half that of 1,000 (less waits:
  1.0–1.6 ms against 2.5–4.7 ms). The slowest save of each read comes
  in the middle of the read at 1,000 (4 of 5 reads: 932–1,370 ms in),
  a page being read; at 250 it comes at the read's start (3–6 ms in), where the
  worker counts the book (`_countQuery`, one statement over the
  smaller index, whatever the page size), so the max is about the same
  at every size (5–9 ms on this host). That count is what is left of
  the tail; a smaller page cannot shorten it.
- The read itself. Alone, the three sizes take the same (545–625 ms):
  more pages, each a few statements more, cost nothing measurable.
  Beside saves the read at 250 is quicker (757–1,158 ms against
  1,179–1,759 ms), since a save that lands in a page has a smaller page
  read again.
- The whole backup (`LedgerBackup.write`, 100,000 records, tmpfs, 12
  each, the two sizes alternating, load 4.2–5.0): alone 704–1,032 ms at
  250 (median 840) against 726–950 ms at 1,000 (median 783), within the
  noise of this host; beside a save every 2 ms, 1,069–1,261 ms (median
  1,154) against 1,217–2,364 ms (median 1,424).
- Memory. A page is what a backup holds of the rows; at 250 a quarter as
  many. The 300,000-entry gate above (`memory_peak_gate_test`, run
  alternately, load 4.1–5.6): backup heap +7 and +53 MB, RSS +6 and +35
  MB at 250; +19 and +39 MB, +8 and +25 MB at 1,000: the collections'
  noise, both far under the limits (180 / 170).
- Not two connections (review 160): the worker still reads through the
  screen's own. `pagedReadAside` (2,000) counts records changed after
  the page read so far, not pages: it does not move with the page size.
  The tests that count pages give their own size (`paged_read_test`).

The emulator bench measures the same since WP12-B, with the app's own
backup and save (`keepBesideBackup`: `keep_beside_backup_p50_us`,
`_p95_us`, `_max_us`, `_n`, at each book size). The p95 at 100k was
3.1–8.3 ms on 48 CI runs; its limit is one frame (16.7 ms), which is also
about twice the slowest.


## A book of 300,000 entries on the computer (`scale_300k_bench_test.dart`, WP9-D, PRF-05)

A bench, not a gate, run at night or by hand, never in the ordinary
`flutter test` (skipped without `BENCH`): `BENCH=1 flutter test
test/perf/scale_300k_bench_test.dart` (about two and a half minutes;
`SIZE=100000` for another size). The book is the memory gates' own
(`many_entries_book.dart`: 300,000 entries over five years, a transfer in
ten, an instalment purchase now and then), written on an isolate of its
own first. Each step runs as the app runs it, once, and
`timeHeld` gives the longest the screen's isolate was held (the widest
gap of a 1 ms timer) and how busy the host was around it:

- backup: `LedgerBackup.write`, the book read a page at a time on a worker;
- restore: `LedgerBackup.restore` into an empty store, `accept:
  SqlLedgerDataSource.check`;
- rebuild (until the journal was removed): every posting made afresh on
  workers;
- open (information): `load`, then an earlier version's journal of an
  intent for each entry let go (`let go`);
- export: 全部, `exportEntries` here, then `writeApart(exportOf(…))`;
- import: as many CSV lines more, `importCsvApart` (read), then
  `addImport` (add), and what follows until `ledger.settled` (kept: the
  change written apart; until the journal was removed, the journal
  brought up to it, then `journal.settled`, posted).

Development host: Intel Xeon @ 2.10 GHz, 4 cores, 15 GiB, Linux, Flutter
3.47.5 `flutter test` (JIT, asserts on), shared with other agents' builds
and tests (load 4.3–4.5 on 4 cores, CPU PSI 2–70% around the steps, most
steps marked contended by the witness), 2026-12-16, at 22ad9e7 (pages of
250). Two runs at 300,000 (in the first, add and kept were one step) and
one at 100,000; ms:

| step | 300k held | 300k in all | 100k held | 100k in all |
|---|---|---|---|---|
| backup | 17 / 17 | 5,904 / 5,575 | 18 | 1,982 |
| restore | 13 / 14 | 8,816 / 8,559 | 12 | 2,974 |
| rebuild (分錄重建) | 18 / 14 | 7,474 / 7,283 | 8 | 2,575 |
| open (information) | 54 / 44 | 3,996 / 3,395 | 28 | 1,269 |
| export 全部 | 98 / 64 | 7,530 / 6,795 | 21 | 2,243 |
| import, read | 226 / 156 | 13,276 / 12,010 | 61 | 4,074 |
| import, add | 31,406 (add and kept) / 573 | 57,114 / 613 | 256 | 281 |
| import, kept | — / 30,343 | — / 22,372 | 6,668 | 4,915 |
| import, posted | — / 211 | — / 1,081 | 16 | 62 |

Every whole-book step keeps the screen's isolate within a few frames at
300,000 entries (backup, restore, rebuild 13–18 ms; the export 64–98 ms
and the import's read 156–226 ms, both growing with the book: what is
left is the collections of the isolate group and, for the export, taking
the entries here). The import's add is not: `addImport` itself, the
book in memory taking the entries, holds 256 ms at 100,000 and 573 ms at
300,000; what follows holds the screen about 30 s in one piece at
300,000 (6.7 s at 100,000, 1.2 s at 20,000). Not the write: the rows are made 8 ms at a time and kept on a
worker (instrumented once at 20,000: the widest slice 19–23 ms). It is
the journal brought up to the change on the screen's isolate in one call,
`JournalKeeper._apply` (at 20,000: about 0.57 s mapping the entries,
then 0.63 s in `Journal.putAll`, 1.2 s in all, instrumented once and
taken out). `batch_write_gate_test` does not see it: its data source
keeps no journal. A finding for a work package of its own (post a large
change on a worker as the opening does, or in slices), not changed here.
No limit is set: the figures are one host's, under load; compare runs of
this bench on the same host, and read the import's add as the one that
grows past a frame.

### Without the journal (D174, WP13-A)

Since D174 the bench measures the book as the app keeps it, with no
journal (`JOURNAL=1` measured it as before, the journal kept, until the
journal was removed; since then the journal let go is one an earlier
version left, made by the bench). Without it, the journal the rebuild
step just posted was let go after the opening
(`let go`: once, as at the first opening of this version: the tables'
rows deleted in one transaction on a worker, then `VACUUM`; its first
moments fall in the opening's 20 ms tail), and the import is not followed
by `import posted`. `save one` is the median of 15 saves of one entry,
until kept and, with the journal, posted and compared. The import's
hold was the journal brought up to the change on the screen's isolate
(`JournalKeeper._apply`, above): without the journal it is gone.

Same host as above, 2026-12-17, at 7352ebe, load 0.7–1.6 on 4 cores
(every step still marked contended by the witness), one run of each;
ms unless said:

| step | 20k journal | 20k none | 100k journal | 100k none |
|---|---|---|---|---|
| open (held) | 21 | 55 | 35 | 14 |
| let go, in all (held) | — | under 20 (1) | — | 225 (3) |
| file before → after let go | — | 13.4 → 5.7 MiB | — | 68.5 → 28.2 MiB |
| save one, median | 4.7 | 1.2 | 6.2 | 1.9 |
| import, add (held) | 54 | 51 | 276 | 279 |
| import, kept (held) | **1,746** | **14** | **9,349** | **103** |
| import, kept (in all) | 942 | 1,056 | 6,990 | 6,114 |
| import, posted (held) | 2 | — | 111 | — |

A first run the same hour gave the same picture: import kept held 1,470
→ 12 ms at 20,000 and 11,435 → 74 ms at 100,000; the file 70,132 →
28,880 KiB (the file and its log: the journal, the log the rebuild left,
and the records compacted). What is left of an import's hold is the
book in memory taking the entries (`import add`, as before).

With the journal's code gone too (D176), the same bench on a quiet host
(load 0.16–0.18 on 4 cores, 2026-12-18, one run) holds the screen's
isolate at most 114 ms at 100,000 entries, in the import's add (114 of
123 ms); every other step holds less (export 61, import kept 53, import
read 22, open 9, backup 7, restore 3, let go 1). An import of 100,000
entries is done once, and 114 ms is about seven frames, so the add stays
on the screen's isolate as one undoable change rather than a book built
on a worker and swapped in (decisions D208). No limit is set, for the
same reason as above.


## 淨資產走勢 before its page (`net_worth_trend_gate_test.dart`, D209)

The page planned for roadmap stage 4 reads the net worth of 150 days at once: each month's end over ten years (全部) and each day of the last 31 (1月). Before the page is built, the gate holds what that costs after an ordinary save on the trade books, 100,000 entries against 3,600, as a ratio under ×4.

On this container (2026-12-21) the 150 points after a save took 3.7–5.8 ms at 100,000 and 3.2–3.7 ms at 3,600 (×1.0–×1.8), and about 190 ms the first time on a cold 100,000 book, which the running balances built for the overview pay anyway. No cache of its own is needed: each point is answered from the running balances and the holdings kept by day, and a save works out again only what it touched. The page keeps to these reads (`BalanceService.netWorthAt`); one that summed the entries per point would grow with the book and fail the ratio.
