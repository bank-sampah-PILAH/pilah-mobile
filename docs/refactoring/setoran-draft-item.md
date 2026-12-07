# Transaction draft items: maps to a Value Object

The create and edit deposit forms previously exchanged Map<String, dynamic>
items with ItemSetoranCard. Field names, casts and subtotal calculations were
repeated across those consumers.

SetoranDraftItem applies Replace Primitive with Object and the Value Object
pattern. Its typed fields are immutable, copyWith creates updated instances,
and Equatable supplies equality and hash codes over all fields. An optional
analyticsRow preserves the stable form-row metadata through edits.

## Current implementation

- SetoranFormView stores typed items, including its duplicate checks,
  validation-draft mapping, API request mapping and WhatsApp draft mapping.
- EditSetoranSheet uses the same typed representation while retaining
  historical prices, correction validation and item-change analytics.
- ItemSetoranCard receives and emits SetoranDraftItem rather than maps. Its
  picker, keyboard submission and comma/dot weight input remain unchanged.
- estimatedSubtotal delegates to the existing setoranSubtotal helper. This
  preserves current staging's per-item floor rounding, including its epsilon
  correction for floating-point artifacts. Saved totals remain server-owned.
- Defaults remain an unselected type, zero price and 1 kg. A cleared weight is
  zero. copyWith null arguments retain current values; a new default object
  clears a whole draft.
- Existing SetoranDraft/SetoranItemDraft still own submission validation. This
  refactoring does not change those rules or the API payload.

The initial implementation was based on 74c03ebb. Before delivery, staging
cd429fc1 was merged and the refactoring was adapted to its Riverpod forms,
adaptive picker, edit flow, analytics and backend-aligned floor rounding.
TransaksiBaruPage remains the current staging page shell.

## Incremental test evidence

The initial scaffold's identical non-const instances failed a value-equality
assertion. Equatable made that test pass. The following focused tests for
copyWith, estimatedSubtotal and hasSelectedJenis initially failed to compile
because the respective APIs did not exist, then passed after implementation.
Those compile failures are not claimed as runtime assertion failures.

During staging integration, the new floor-rounding regression failed with
Expected 3499 / Actual 3500. Reusing setoranSubtotal made it pass. A focused
analytics-row preservation test initially failed to compile because that field
was missing, then passed after immutable copies retained it. Each missing
behavior was committed before implementation with explicit RED/GREEN messages.
Existing widget/picker/duplicate fixtures were migrated with their assertions
preserved, including historical-price selection and retained weights.

## Validation

Environment: Flutter 3.41.3 / Dart 3.11.1.

- flutter pub get: passed with current staging's existing lockfile; no overrides.
- dart run build_runner build --delete-conflicting-outputs: completed. It emits
  an existing CariBankCubit/AppStorage registration warning; this refactoring
  does not add dependency-injection registrations.
- flutter analyze --no-pub: passed, no issues.
- flutter test --no-pub --reporter json: 4475 passed, 2 failed, 1 skipped.
  All 546 tests under test/features/transaksi passed. The failures are the
  unchanged profile_photo_upload_test.dart browser-filename assertion and
  profile_page_test.dart cropped-logo preview case. Both were also checked
  against an untouched staging snapshot before delivery.
- flutter build web --release -t lib/main_development.dart --no-pub: passed.
- flutter build apk --debug -t lib/main_development.dart --no-pub: passed with
  a process-local org.gradle.java.home override to the installed JDK 22. The
  machine's default Android Studio JDK 25 is incompatible with this Gradle.
- git diff --check: passed.

No credentials, Firebase configuration, runtime files or dependency changes
are included in the refactoring diff. Fresh Sonar Vortex analysis was attempted
with approval but the connection does not provide Vortex; the scan skipped all
three files. This is not represented as a clean Sonar result.

## Before and after visual evidence

Current staging and the adapted implementation were rendered with identical
sample data, production theme and locally loaded Poppins fonts in a controlled
Flutter widget harness. Empty, filled and validation states were captured at
430 x 932 and 1280 x 900 logical pixels, at 2x capture scale.

All six pairs have zero changed pixels. These are widget renders, not emulator,
physical-device or Playwright browser screenshots; they establish equivalence
only for the captured states and viewports. Screenshots are hosted as GitHub
user attachments in the PR description, outside the source branch, as required
by AGENTS.md. The fixture uses demo data only.
