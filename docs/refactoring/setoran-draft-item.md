# Transaction draft items: maps to a Value Object

Previously, TransaksiBaruPage and ItemSetoranCard exchanged Map<String, dynamic>
values with the keys jenis, jenis_sampah_id, harga, and berat. Both widgets
repeated casts/defaults and subtotal arithmetic.

SetoranDraftItem replaces that representation with typed, immutable fields,
copyWith updates, Equatable value equality and hash codes, a shared selection
predicate, and an estimatedSubtotal property. This applies Replace Primitive
with Object and the Value Object pattern (an enterprise/domain pattern).

The initial draft still has no selection, zero price, and 1 kg weight. Clearing
the weight still yields zero; comma/dot decimal input and per-line rounding are
preserved. Both submission validation and field error display use the selected
ID. Dropdown matching by name is unchanged. API request mapping still sends
only the selected ID and weight; the server determines saved prices and totals.
WhatsApp draft mapping still uses the selected name, weight and estimated price.
No backend changes are needed. copyWith null arguments retain existing values;
clearing a whole draft uses a new const SetoranDraftItem().

## Incremental evidence

Commands used flutter test --no-pub with focused test paths.

1. Value equality: the scaffold compiled but identical non-const objects failed
   an equality assertion (Expected/Actual: Instance of SetoranDraftItem).
   After adding Equatable/props, 1 test passed.
2. Immutable updates: the next test failed to compile because copyWith did not
   exist. After adding it, 2 tests passed, covering zero weight, preservation of
   other fields, unchanged original values, and changing the selection.
3. Subtotal: the next test failed to compile because estimatedSubtotal did not
   exist. After adding the existing multiplication/rounding rule, all 3 domain
   tests and 6 existing weight-input widget tests passed (9 total).
4. Selection: the next test failed to compile because hasSelectedJenis did not
   exist. After adding the ID-based predicate, all 4 domain tests passed.

Each missing behavior was committed before its implementation, in explicit
RED/GREEN commits. Only cycle 1 demonstrated a runtime assertion failure;
cycles 2-4 demonstrated missing API compilation failures, not runtime assertions.

Before migrating the widgets, two additional characterization tests passed
against the original maps: empty weight yields zero, and choosing a waste type
preserves weight without mutating the original item. These were passing
characterization tests, not RED cycles. The migration was then a separate
refactor commit, retaining those assertions with typed fixtures.

## Validation (Flutter 3.41.3 / Dart 3.11.1)

- Transaction tests: 51 passed.
- Analysis scoped to all five changed Dart files: no issues.
- Full tests: 219 passed, 1 failed. The unchanged authentication_bloc_test.dart
  Google-login success test does not stub MockLoginWithGoogleUseCase.execute,
  so it returns null instead of a Future. Authentication code/tests were not
  modified by this refactor.
- Repository-wide analysis: 25 issues outside the changed files, including
  JsonKey annotation warnings, deprecations, async context lints, and an unused
  import. This check is not green.

Normal flutter pub get fails on the existing Freezed/analyzer/test dependency
constraints with this SDK. Validation used temporary local pubspec_overrides.yaml:

```yaml
dependency_overrides:
  matcher: 0.12.18
  test_api: 0.7.9
  test: 1.26.3
```

The override was removed after validation; pubspec.yaml and pubspec.lock were
not changed in the delivery. The example environment and generated sources
were used locally only. To reproduce dependency setup from scratch, apply that
local override, run flutter pub get and the documented build_runner generation,
then run flutter test --no-pub and flutter analyze --no-pub. Resolving the
repository dependency constraints is separate work.
