#!/bin/sh
# Mobile quality gate: static analysis, every unit and widget test, a line
# coverage threshold for lib/ (generated *.g.dart files excluded), and the
# static release-configuration check (V11-MOB.3: no debug signing fallback,
# cleartext and the ATS local-network exception only in debug builds) with
# its mutation self-test.
#
#   tool/check.sh            # threshold from MOBILE_COVERAGE_MIN, default 80
#   MOBILE_COVERAGE_MIN=85 tool/check.sh
#
# Output stays in the ignored coverage/ directory. It never writes docs/qa;
# record evidence there separately. Device journeys (integration_test/) need a
# simulator or emulator and are run with:
#   flutter test integration_test/booking_journey_test.dart -d <device-id>
set -eu

cd "$(dirname "$0")/.."
minimum="${MOBILE_COVERAGE_MIN:-80}"

flutter analyze --no-pub
dart tool/verify_release_config.dart
dart tool/verify_release_config.dart --self-test
flutter test --no-pub --coverage --concurrency=3

awk -v minimum="$minimum" '
  /^SF:/ { file = substr($0, 4); counted = (file ~ /(^|\/)lib\// && file !~ /\.g\.dart$/) }
  /^DA:/ && counted {
    split(substr($0, 4), parts, ",")
    total++
    if (parts[2] > 0) hit++
  }
  END {
    if (total == 0) { print "No coverage data for lib/."; exit 1 }
    percent = hit * 100 / total
    printf "lib/ line coverage: %.1f%% (%d of %d lines, minimum %s%%)\n", percent, hit, total, minimum
    if (percent + 0 < minimum + 0) exit 1
  }
' coverage/lcov.info
