# Performance thresholds (rule C4)

Three kinds of figures are held here: the emulator bench's
(`thresholds.json`), gates that time one way of doing a thing against
another on the computer, and gates that count work. A limit is about
twice the worst figure measured, so a busy runner does not fail the build
and a real regression does. Raising a limit needs a reason in the commit
message; lowering one after an optimisation is welcome.

## The emulator bench (`thresholds.json`)

`integration_test/bench_test.dart` writes
`build/integration_response_data.json` on an Android 14 emulator (API 34,
x86_64, profile mode); `tool/check_bench.dart` fails the emulator workflow
when a figure is over its limit or missing. Keys are the bench's: `10k_`
and `100k_` prefix the runs of 10,000 and 100,000 entries, none means
3,600; a dotted key reads a field of a nested report.

| key | what | limit 3.6k / 10k / 100k |
|---|---|---|
| `load_ms` | the book opened | 400 / 150 / 1,700 ms |
| `save_shown_us` | a save until the screen shows it | 250 / 250 / 270 ms |
| `month_ms` | one month switched, from the finger's letting go | 240 / 240 / 240 ms |
| `reports_open_ms` | 財務報表 opened | 470 / 470 / 500 ms |
| `save.average_frame_build_time_millis` | the frame after a save | 4 / 5 / 13 ms |
| `memory_mb` | the process's memory with the book loaded | 470 / 580 / 950 MiB |
| `first_screen_ms` | from the opening until the shell's first frame | 300 / 500 / 2,200 ms |
| `startup_lock_ms` | from `main()` until the lock screen | 160 ms |
| `startup_overview_ms` | from the password until 總覽 | 2,600 ms |
| `keep_beside_backup_p95_us` | a save while a backup reads the book | — / — / 16.7 ms (one frame) |

The 3,600-entry load is the first thing measured after the app starts and
carries one-time start-up cost, so its limit is a loose ceiling; the
larger books' limits catch a regression in loading itself.

### The start from `main()`

The bench's first test starts the app from its own `main()` on a book of
3,600 entries with a password, made in the app's own folder first, with
the production key derivation. The engine and the Dart VM are already up,
so this is not Android's `Displayed` time. On a phone that already holds a
book it measures nothing (`startup_skipped`); a step that fails is
reported as `startup_error` with the screen it stopped on, never the
book's words or the password.

### The save frame

One frame on a shared runner is noise, so the bench saves seven times per
book, each in its own `watchPerformance` timeline, and takes each field's
median over the saves the host's witness (below) did not mark contended.
With fewer than three clean ones it takes up to eleven, then judges all
of them (`judged_on: all`): a busy emulator still gives a figure.

The witness compares the host with itself and cannot see an emulator slow
throughout. `save_frame_gate_test.dart` therefore counts the same frame's
work on the computer: widgets built, render objects laid out and painted,
words measured, timeline blocks.

### The same code on 48 runs

The runners differ by about two to one, with no trend in the app:

| figure | least | median | most | limit |
|---|---|---|---|---|
| `100k_load_ms` | 728 | 1,207 | 1,628 | 1,700 |
| `10k_load_ms` | 47 | 72 | 136 | 150 |
| `startup_lock_ms` | 15 | 27 | 80 | 160 |
| `startup_overview_ms` | 562 | 893 | 1,304 | 2,600 |
| `100k_keep_beside_backup_p95_us` | 3,078 | 3,989 | 8,314 | 16,700 |

`load_ms` is the least of three openings in a run, so one busy moment of
the runner is not in it.

## How a timing gate is judged

The gates below that take time are tagged `timing` (dart_test.yaml). CI
and `tooling/run-host-checks.ps1` run them on their own, one at a time and
without coverage, which would distort the ratios; what they print is kept
as the `timing` artifact.

- **Shares, not milliseconds.** A gate times the app's way against the
  plain way on the same machine and limits the ratio, so it holds on any
  host.
- **A slice's own time is taken off.** Work done a slice at a time holds
  the isolate for `workSlice` (8 ms) on any host, while the plain way
  takes half as long on one twice as fast. Over 125 pairs the rename held
  9.1 ms plus 1.3% of the plain way (320–660 ms), so a share of the whole
  hold was 0.026 on a slow runner and 0.047 on a fast one.
- **Holds.** `timeHeld` (test/support/held.dart) is a 1 ms timer whose
  widest gap is how long the screen's isolate was held.
- **A witness of the host.** The CPU pressure (`/proc/pressure/cpu`) in
  150 ms of quiet before and after each sample, and the steal ticks across
  it; elsewhere a fixed loop. Past 5% pressure, 1% steal or 1.5 times the
  loop's fastest, the sample is contended and dropped.
- **Interleaved pairs.** Both ways in turn, five times, up to nine when
  half were contended; the median of at least three clean pairs is judged.
  Fewer is `INCONCLUSIVE`: a failure on CI, a loud skip elsewhere.
- **Twice in a row.** Over its limit, a gate is measured once more and
  fails only when over it again; it then says `OVER ITS LIMIT ONCE`.

Figures taken on a busy host are not a basis for a limit.

## Whole-book work off the screen's isolate

The longest hold of the screen's isolate, as a share of the same work done
at once on it. What is left held is mostly garbage collection, which stops
every isolate of the group.

| gate | what | share measured | limit |
|---|---|---|---|
| `batch_write_gate_test.dart` | a merchant of 20,000 entries renamed, past a slice's 8 ms | 0.009–0.022 | 0.03 |
| `import_gate_test.dart` | a CSV of 100,000 lines | 0.007–0.048, median 0.013 | 0.045 |
| `export_gate_test.dart` | 100,000 entries exported | 0.015–0.065, median 0.027 | 0.045 |
| `backup_read_gate_test.dart` | 100,000 records backed up | 0.023–0.065 | 0.2 |

### Opening a large book

`open_gate_test.dart` opens 100,000 entries through
`SqlLedgerDataSource.load`, the median of the clean openings:

| what | measured | limit |
|---|---|---|
| the longest hold of the screen's isolate, of the opening | 0.013–0.041 | 0.08 |
| the opening spent outside the worker's own work | 0.026–0.046 | 0.06 |
| the worker's own time | 1,269–1,933 ms | 2,600 ms |

It also checks that half the entries were decoded on a second worker when
there is a core for it, and that what entries repeat (accounts, merchants,
tags, days) is one object per value: the shares alone miss both.
`market_open_gate_test.dart` holds an opening that has old market rows to
fold to 1.4 times one that has none (measured 1.03–1.08).

### A restore on the computer

`restore_gate_test.dart` counts, on the screen's isolate, the records
checked and the bodies decoded while 100,000 entries are restored: none of
either. Wherever it runs, the check decodes a record once. A chunk is
opened, checked and written on a worker, one alive at a time.

## After a save, the cost must not grow with the book

`after_save_gate_test.dart`: each read after an ordinary save, at 100,000
entries against 3,600.

| read | measured | limit |
|---|---|---|
| an account's balance | ×0.98–1.49 | 3 |
| net worth | ×0.98–2.47 | 5 |
| 投資's yearly rate of everything | ×0.82–1.41 | 3 |
| 即將扣款 and 定期交易 | ×0.87–2.16 | 5 |
| the reminders, budget notices and calendar events | ×1.4–3.1 | 6 |
| 更多's count of 待檢查紀錄 | ×0.88–1.27 | 5 |
| the same with 10,000 records listed, against 3,600 with few | ×0.06–0.08 | 5 |
| what is usual in 記一筆 (reads the last 90 days) | ×14–22 | 45 |
| 報表 › 比較, share of summing both spans from their entries | 0.017–0.024 | 0.05 |
| a sale saved, edited and deleted, share of one replay of the holdings | 0.20–0.30 | 0.6 |
| a day's turn and the first trade on it, share of the same | 0.035–0.054 | 0.1 |

`net_worth_trend_gate_test.dart` holds 淨資產走勢's 150 points after a save
to ×4 between the same books (measured ×1.0–1.8), and
`year_report_gate_test.dart` a year's report to ×5 of a month's (measured
×3.4–4.1).

## Kept answers against working them out from the whole book

Each is a share of the plain working, kept for the comparison in
`test/support/` or in the gate itself, at 100,000 entries.

| gate | what | worst share | limit |
|---|---|---|---|
| `returns_gate_test.dart` | the 投資 pages' reads after a save | 0.101 | 0.2 |
| | the same after 隱藏金額 | 0.0003 | 0.0006 |
| | a holding's next dividend | 0.0016 | 0.003 |
| `whole_book_reads_gate_test.dart` | 記一筆's five reads after a save | 0.139 | 0.28 |
| | all eight whole-book reads | 0.142 | 0.27 |
| `tag_reads_gate_test.dart` | 標籤與商家's reads after a save | 0.117 | 0.25 |
| | the same with nothing changed | 0.0004 | 0.001 |
| `integrity_gate_test.dart` | the check as a book opens | 0.295 | 0.6 |
| `market_read_gate_test.dart` | five years of market rows read | 0.11 | 0.22 |
| `trade_run_gate_test.dart` | 200 imported trades checked | 0.063 | 0.13 |
| `holds_with_gate_test.dart` | 40 sales, each asked before it is saved | 0.122 | 0.25 |
| | the first sale after opening, prepared between frames | 0.046 | 0.1 |
| | the longest step of preparing it | 0.171 | 0.35 |
| `sale_cost_gate_test.dart` | a sale's cost after its shares change | 0.086 | 0.2 |
| | the same with nothing changed | 0.00008 | 0.0005 |
| `index_follow_gate_test.dart` | an entry deleted, put back, moved to another day | 0.00023 | 0.0005 |
| `instalment_balance_gate_test.dart` | a card's balance with 20,000 instalment plans, against none | ×12–14 | ×30 |

### Loose ceilings beside the shares

A share cannot see a slowdown of the code both ways use. These gates also
hold the app's own time to about ten times the largest measured:

| gate | what | measured | ceiling |
|---|---|---|---|
| `integrity` | the check | 4.4 ms | 45 ms |
| `market_read` | the read | 9.4 ms | 100 ms |
| `trade_run` | 200 trades checked | 164 ms | 1,500 ms |
| `holds_with` | 40 saves asked | 79 ms | 750 ms |
| `holds_with` | the first sale once prepared | 0.56 ms | 6 ms |
| `whole_book_reads` | 記一筆's reads | 2.06 ms | 25 ms |
| `whole_book_reads` | the eight reads | 2.53 ms | 30 ms |
| `tag_reads` | the tag reads | 0.70 ms | 7 ms |
| `returns` | the reads after a save, the median | 0.14 ms | 1.5 ms |
| `seen_fixes` | 20,000 automatic fixes marked as seen | 7 ms | 500 ms |
| `seen_fixes` | the same fixes' row read and written whole | 117 ms | 500 ms |

### 紀錄 on a large book

`records_page_gate_test.dart` compares 紀錄 on the demo book with it on
100,000 entries more: at most ×1.5 the widgets built on 隱藏金額 or a save
(measured ×1.05), and ×2.5 the time of the first letter searched for after
a save (measured ×0.93–2.28 across runners). The first letter on a book
just opened takes at most 450 ms (203–305), since the words are keyed
ahead between frames, at most 120 ms a slice (28–49).

## Gates that count work

The same on every machine, so they are not timed.

- `entry_reads_gate_test.dart` counts how often an entry's date or amount
  is read, on 100,000 entries:

  | action | measured | limit |
  |---|---|---|
  | 總覽 of a book just opened | 1.05 an entry | 1.2 an entry |
  | 總覽 › the month before | 5,953 | 2.5 an entry of the month |
  | 預算管理 › the month picker | 25,077 | 30,000 |
  | 更多 opened | 53,834 | 60,000 |
  | 更多 again after a category added and an account renamed | 3 | 100 |
  | 記一筆 after a save, each kind | 507–528 | 3 an entry of the month |
  | 標籤與商家 after a save | 698 | 4 a tagged entry of the month, 1 an entry of it, and 500 |

- `rebuild_gate_test.dart` counts the widgets 總覽 builds after a budget,
  an entry or the amounts change; `save_frame_gate_test.dart` the frame
  after a save. Their limits are in the tests.
- The charts lay out each label once and rebuild only what the finger
  reads (`holding_price_chart_touch_test`, `period_charts_test`,
  `reports_page_state_test`, `report_blocks_test`).
- `modules/import_export/test/calc/import_matching_index_test.dart`: an
  import makes at most one key for each entry of the month and two for each
  line.
- `infrastructure/storage/test/opening_reads_test.dart`: an opening tests
  at most 1,000 rows to find the few records and where to split the
  entries (measured 200 and 2).
- `FolderMarksTest.kt`: the background backup opens three files of the
  phone's folder a run, however many are kept there.

## Memory

Both run only when asked, by the file alone:
`MEMORY_GATE=1 flutter test --enable-vmservice <file>`.
`tooling/run-host-checks.ps1`, and so CI, asks for both; the output is the
`memory` artifact. `MEMORY_GATE_COUNT` measures another size, printed only.

### What an open book keeps

`heap_gate_test.dart` reads the heap after a full collection, the same to
within a few hundred KB on every run: at 100,000 entries 380 KB for 1,000
entries, limit 400; one `Entry` itself 96 bytes, limit 96, so a field added
to it is seen. RSS is printed for information: how much garbage has been
collected moves it by hundreds of MB.

### What opening and a backup take at their peak

`memory_peak_gate_test.dart` samples the highest heap and RSS every 5 ms,
less the figure before, at 300,000 entries, where a read of the whole
store stands clear of the garbage's noise:

| MB above the start | measured | limit |
|---|---|---|
| opening, heap | 412–457 | 520 |
| opening, RSS | 455–492 | 560 |
| backup, heap | 7–156 | 180 |
| backup, RSS | 6–112 | 170 |

A backup holds one page of rows and one chunk being sealed, whatever the
book's size. Reading the store whole again fails all four.

## Large writes beside the paged reads

`infrastructure/storage/test/row_writes_cost_test.dart` writes 20,000
records and holds the time to 3 times a bare in-memory connection's:
measured 0.18–0.36, and 1.25–1.44 while a backup reads. The triggers that
follow a paged read are made as it starts and dropped as the last one ends
(`paged_read_triggers_test`): SQLite builds a table's triggers into every
statement that changes it.

## Saves beside a backup's paged read

A save waits for the statement the backup's worker is stepping. A bench,
not a gate, since it times a shared host:
`BENCH=1 dart test test/paged_read_save_bench_test.dart` in
`infrastructure/storage`. It is why a page is 250 rows: the slowest 1% of
saves wait 1.9–2.6 ms beside pages of 250 and 4.3–5.8 ms beside pages of
1,000, the read alone takes as long, and a page is all a backup holds of
the rows. The emulator bench gates the same (`keep_beside_backup_p95_us`).

## A book of 300,000 entries on the computer

`scale_300k_bench_test.dart`, a bench run by hand
(`BENCH=1 flutter test test/perf/scale_300k_bench_test.dart`, about two and
a half minutes; `SIZE` for another size), runs a backup, a restore, an
opening, an export and an import as the app does. No limit is set: compare
runs on the same host. At 100,000 entries the longest hold is the import's
add, 114 ms: an import is done once, and it stays one undoable change.
