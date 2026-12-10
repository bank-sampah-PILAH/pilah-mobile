#!/usr/bin/env bash
# Measures the web-only code in Chrome and writes one LCOV trace for Sonar.
#
# CI and the release job both call this, so the two Sonar scans see the same
# browser coverage. Every suite under test/browser/ is plain `dart test` and is
# measured. Code that draws on Flutter cannot be compiled by `dart test` and
# Flutter records no coverage on the web, so those files are listed in
# sonar.coverage.exclusions instead.
#
# Usage: scripts/collect_browser_coverage.sh [output path]
set -euo pipefail

out="${1:-coverage/browser.lcov.info}"

# Suites that load the same file in parallel drop some of its lines from the
# merged trace, so they run one at a time.
dart run test --platform chrome \
  --concurrency=1 \
  --dart2js-args=-O0 \
  --coverage-path="$out" \
  test/browser/*_test.dart \
  test/core/analytics/analytics_props_test.dart

# Chrome records absolute paths; Sonar resolves only repo-relative ones.
sed -i "s|^SF:$PWD/|SF:|" "$out"
