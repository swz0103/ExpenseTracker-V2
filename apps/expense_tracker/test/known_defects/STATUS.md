# Known defects: status

A defect found but not yet fixed has a test here that states the CORRECT
behaviour and is skipped until it is fixed (`skip: knownDefect(id,
package)`, see `known_defect.dart`), and a row in the table below. To run
them all:
`flutter test --dart-define=RUN_KNOWN_DEFECTS=true test/known_defects`.

`fails-when-enabled` says whether the test fails when run, that is whether
it detects the defect today. `registry_test.dart` requires every skipped id
to have a row and no row to say `no`; CI's step 「Known defects still fail」
(`tool/known_defects_still_fail.dart`) runs every skipped test and fails
when one passes. A defect fixed is un-skipped and its row deleted: the test
stays in this folder as a regression test.

| id | package | test file | fails-when-enabled | note |
|---|---|---|---|---|

No known defect is open.
