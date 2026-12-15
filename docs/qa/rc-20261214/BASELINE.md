# RC-20261214 | Pre-change Flutter regression

Clean copy of mock-8d654ef34ee0a8a6, local Flutter 3.38.5, macOS arm64, dependencies from offline caches. `flutter analyze --no-pub` passed. `flutter test --no-pub --concurrency=2 -r expanded --coverage` finished in 26m52s with 4,987 passes, 784 failures and two skips. This is the baseline on which the repair work began. The 641 tests in the plan's focused set all passed on that same source. The broad result overrides any inference of full readiness from the focused run.

Each failure remains assigned to RC-Q02 (mobile and QA). Prioritize account expiry, checkout, app navigation, narrow layouts and accessibility behavior. Re-run the visual suite after reviewing current outputs and fixing any underlying failures. Preserve the functional purpose of previous tests when screens have moved.

| Test file relative to apps/mobile/test | Failures |
| --- | ---: |
| `features/r9_k_test.dart` | 118 |
| `features/r6_l3_test.dart` | 96 |
| `features/r6_text_scan_test.dart` | 75 |
| `features/r6_text_test.dart` | 68 |
| `goldens/p6_goldens_test.dart` | 60 |
| `goldens/p1_goldens_test.dart` | 33 |
| `ui/shell_capsule_test.dart` | 27 |
| `features/r9_fix_test.dart` | 27 |
| `features/r9_e_test.dart` | 24 |
| `goldens/p5_goldens_test.dart` | 21 |
| `features/r4_nav_test.dart` | 20 |
| `goldens/r4_text_goldens_test.dart` | 16 |
| `features/r6_l4_test.dart` | 14 |
| `features/home/explore_form_rows_test.dart` | 13 |
| `features/home/explore_page_test.dart` | 13 |
| `features/r4_results_test.dart` | 13 |
| `goldens/shell_goldens_test.dart` | 10 |
| `goldens/r4_results_goldens_test.dart` | 10 |
| `goldens/r4_nav_goldens_test.dart` | 9 |
| `features/r9_s_test.dart` | 8 |
| `features/r8b_t_test.dart` | 8 |
| `features/r6_integrate_test.dart` | 8 |
| `features/app_shell_test.dart` | 7 |
| `features/r4_money_test.dart` | 6 |
| `features/home/explore_tabs_fit_test.dart` | 6 |
| `features/r8b_n_test.dart` | 6 |
| `features/integration_review_test.dart` | 6 |
| `features/r8b_c_test.dart` | 5 |
| `features/r9_n_test.dart` | 5 |
| `goldens/components_goldens_test.dart` | 5 |
| `features/integration_wiring_test.dart` | 4 |
| `features/r9_c_test.dart` | 4 |
| `goldens/p4_goldens_test.dart` | 4 |
| `features/session_expiry_test.dart` | 3 |
| `features/home/explore_large_text_test.dart` | 3 |
| `features/redesign_journey_test.dart` | 3 |
| `goldens/r6_text_goldens_test.dart` | 3 |
| `core/travel_icons_test.dart` | 2 |
| `features/purchase_conflict_test.dart` | 2 |
| `features/home/explore_first_screen_test.dart` | 2 |
| `features/booking_journey_test.dart` | 2 |
| `features/r3_review_test.dart` | 2 |
| `features/r4_integration_test.dart` | 2 |
| `features/r6_review_test.dart` | 2 |
| `goldens/p2_goldens_test.dart` | 2 |
| `ui/f1d_design_system_test.dart` | 1 |
| `features/r4_text_test.dart` | 1 |
| `features/r5_test.dart` | 1 |
| `features/results_routes_test.dart` | 1 |
| `features/round3_decisions_test.dart` | 1 |
| `features/r11_t_test.dart` | 1 |
| `features/filter_research_test.dart` | 1 |
