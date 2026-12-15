# V11 release gate (platform hardening and car rentals)

**Result: pass, verified 2026-12-09 on build `mock-fa3fb08459cb0bd2`.** Approved for local synthetic use. All 11 V11 tasks and their 28 checks pass. The per-check evidence is in `PRD.json` (tasks `V11-*`), and the decisions are in `PRD.json` `v11_decisions` (1 to 61).

| Fingerprint | Value |
| --- | --- |
| Build | `mock-fa3fb08459cb0bd2` |
| API | `3271968aade74760` |
| Web | `6fa1c329fe478776` (served build `tJ09GuSFYLs-GG5170Xon`) |
| Staff | `2dd6b30df79916d9` (served build `m6e7SQg8o0pdGgcxJ4hM3`) |
| Mobile | `a63460c8f998e457` |
| Contracts | `bcc4ae8b7b1a3d50` (contract v1.2.2) |

## Runs on this build

| Run | Command | Result |
| --- | --- | --- |
| Strict run `20261209T160154Z` | `python3 infra/local/test-all.py --browser --staff --strict` | 35 of 35 rows pass, exit 0, no strict failures. Row counts: runner-self-test 33; qa-platform-unit 131; api-unit 341; api-unit-no-db 341; api-contract 443 of 444 (live adapter skipped); security-unit 84; web-vitest 583; staff-vitest 425; both typechecks pass; mobile-flutter 581 tests at 96.3% lib coverage, analyze clean, release check passed; a11y --staff 0 failing; cancellation-cards 48/48; purchase-replay 25/25; staff-live 51/51; cars 68/68; cars-staff-records 26/26; docs-qa-unchanged 1213 files |
| Database suites `db-suites-20261209T155942Z` | `python3 infra/local/db-suites.py` | Pass: api-integration-db 28/28 (isolated restore verified), security-db 10/10, reviewer-db 5/5, browser-privacy. Runs on a disposable copy; the live stack was unchanged |
| Clean check `clean-stack-20261209-162111` | `python3 infra/local/clean-check.py --mobile` | 28 PASS, 0 FAIL, including the Flutter gate on the copy (analyze clean, 581 tests, 96.3%). Staff evidence: [screenshots/staff_web/clean-stack-20261209-162111](screenshots/staff_web/clean-stack-20261209-162111/) |

The build id was identical before and after the clean check.

## Native runs (Computer Use on running targets)

Each folder holds the sanitized `run.json` (build, fixture and clock, environment, role alias, steps, expected and observed outcomes) and its captures.

- **Car booking, cancellation and refund (V11-CAR-MOB.1):** [ios/wave2ij-car-book-cancel-refund](screenshots/ios/wave2ij-car-book-cancel-refund/) and [android/wave2ij-car-book-cancel-refund](screenshots/android/wave2ij-car-book-cancel-refund/), on build `mock-961ee296a04a26f1`. Rerun on the final mobile source (`a63460c8f998e457`) as part of the decision 29 runs: [ios/wave2k-d29-quote-used-terminal-then-second-offer-proxy](screenshots/ios/wave2k-d29-quote-used-terminal-then-second-offer-proxy/), [android/wave2k-purchase-conflict-quote-used-d29](screenshots/android/wave2k-purchase-conflict-quote-used-d29/) and both cleanup folders.
- **Release configuration (V11-MOB.3):** [ios/wave2ij-release-config](screenshots/ios/wave2ij-release-config/) and [android/wave2ij-release-config](screenshots/android/wave2ij-release-config/). The release-configuration files have not changed since this run, and `tool/verify_release_config.dart` passes on this build.
- **Wave 2k decisions 29, 46, 47 and 50:** every `wave2k-*` folder under [screenshots/ios](screenshots/ios/) and [screenshots/android](screenshots/android/). 20 runs pass and 1 is blocked (VoiceOver speech, below).

## Not verified (tracked, outside this gate)

- VoiceOver and TalkBack speech cannot be heard on a simulator or emulator. The iOS announcement texts were observed at the Dart call (25 texts, all matching the screen). Next step: a physical iPhone with VoiceOver and the Caption Panel.
- No container image build, no compose up, and CI has never run (decision 35 scoped V11-PORTS.3 to static checks).
- The browser-cross-client and cars-deadline rows are manual and were not run. The live adapter contract test waits for the LIVE gate.
- a11y has 20 items that need manual review, all on traveler routes.
- One held car booking (high_velocity, synthetic qa owner) from strict run `20261209T150100Z` remains in the risk queue. Decision 52 extends the hold sweep to clear it.

## Follow-ups

Decisions 52 to 59 (platform follow-ups) and 60 to 61 (mobile redesign) are tracked as the `V12-*` tasks and the `v12` gate in `PRD.json`. The redesign replaces the mobile screens, so V11-MOB and V11-CAR-MOB evidence will be recorded again on the V12 build.
