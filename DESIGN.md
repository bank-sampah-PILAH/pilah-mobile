# PILAH Mobile design guide

How the app should look and how to build UI so it stays consistent across developers.
Read this before adding or changing a screen. Each rule is marked **in code** (enforced by the theme or a shared piece today) or **proposed** (agreed direction, not yet in code).

The visual counterpart of this guide is the Figma design kit, see [section 8](#8-figma-design-kit).

## 1. Principles

1. **Use the theme before styling.** A stock Material widget (`AlertDialog`, `AppBar`, `TextButton`, bottom sheet, plain `Text`) already looks right through `AppTheme`. Do not restyle it per screen; only override what is genuinely different.
2. **Tokens, not literals.** Colors come from `AppColors`, text from `AppTextStyle` or `NasabahStyle`. No new `Color(0xFF…)` or `fontSize:` in a feature.
3. **Money first.** On any screen with an amount, the amount is the most prominent element.
4. **Two audiences, one system.** Nasabah screens and Pengurus screens may differ in density and card style. They share the same palette, type, radii, and component behavior.
5. **Every list has loading, empty, and error states.**
6. **WCAG 2.1 AA is the accessibility baseline** (see 5.3).

## 2. Foundations

### Color (`lib/design/constants/colors.dart`)

| Role | Token | Value | Status |
|---|---|---|---|
| Primary action (buttons, FAB, nav, hero cards, links) | `AppColors.greenDark` | `#006D44` | in code; also `colorScheme.primary`; the logo's emerald; WCAG AA (6.4:1 on white) |
| Primary tint (avatars, soft backgrounds) | `AppColors.greenLight` | `#EAF5EC` | in code |
| Text | `AppColors.black` | `#04021D` | in code |
| Secondary text | `AppColors.grey100` | `#686777` | in code |
| Border | `AppColors.grey200` | `#686777` at 38% | in code |
| Card off-white | `AppColors.cardOffWhite` | `#FAFAFA` | in code |
| Danger (errors, destructive actions) | `AppColors.danger`, tint `AppColors.dangerLight` | `#C62828`, `#FEF2F2` | in code; WCAG AA (5.6:1 on white, 5.1:1 on the tint) |
| Warning (pending, draft, caution) | `AppColors.warning`, tint `AppColors.warningLight` | `#976200`, `#FEF3C7` | in code; WCAG AA (5.2:1 on white, 4.6:1 on the tint) |
| Page / card background | `AppColors.surface` | `#F9FAFB` | in code |
| Chips, inputs, badges | `AppColors.fill` | `#F3F4F6` | in code |
| Dividers and outlines | `AppColors.border` | `#E5E7EB` | in code |
| Strong secondary text | `AppColors.inkSoft` | `#374151` | in code; 10:1 on white |

Avatars are the one place that keeps several hues on purpose. The list avatars (`core/utils/avatar_style.dart`) are light tints with dark initials, six pairs held as `AppColors.avatar*` tokens, guarded in `test/core/utils/avatar_style_contrast_test.dart`. The profile header avatar picks from `AppColors.avatarFills` (dark fills behind white initials), guarded in `test/design/contrast_test.dart`. The gender icons in the profile form are neutral (`AppColors.inkSoft`), not blue and pink.

Retired colors: the greys, ambers, green tints and reds that used to be copied into screens are listed in `test/design/retired_palette_test.dart`, which fails if one comes back. If a screen needs a new color, add a token here and a contrast pair in `test/design/contrast_test.dart` instead of a literal.

Flutter's stock palette is guarded too: `Colors.grey`, `Colors.black87`, `Colors.red` and the like are not the app's colours (`Colors.grey` is `#9E9E9E`, 2.7:1 on white, below WCAG AA for text). `test/design/hardcoded_material_colors_test.dart` fails on any of them outside `lib/design/constants/colors.dart`, with no baseline. That includes the translucent whites (`Colors.white70`); a plain `Colors.white` and `Colors.transparent` are fine.

`AppColors.primary` (`#2B637B`, teal-blue) is **not** the app's accent. It was the Material seed until this theme change and still leaks into the browser tab color in `lib/app.dart`. Do not use it for new UI.

### Typography (`lib/design/constants/text_style.dart`)

Font: **Poppins**, bundled in `assets/fonts` (regular, medium, semibold, bold). `AppTheme` sets it as the default text font, so a bare `Text` is Poppins and `fontWeight` picks the real face. `AppTextStyle` still loads Poppins through `google_fonts` at runtime; both look the same. Choosing another family in a screen (`fontFamily:`, `GoogleFonts`) fails `test/design/hardcoded_font_family_test.dart`; the family is named only in `lib/design/`.

| Style | Size / weight | Use |
|---|---|---|
| `AppTextStyle.headline1` | 24 / w600 | Page titles |
| `AppTextStyle.title1`, `appBar` | 18 / w600 | Section titles, app bar titles |
| `AppTextStyle.headline3` | 16 / w500 | Emphasized body |
| `AppTextStyle.small` | 12 | Body, captions |
| `AppTextStyle.extraSmall` | 10 | Meta text, nav labels |

`NasabahStyle.text(size, …)` exists for nasabah screens. **In code**, every font size is a step of `AppFontSize` (`lib/design/constants/font_size.dart`): `xs` 10, `sm` 12, `md` 14, `lg` 16, `xl` 18, `xxl` 20, `display` 24, `figure` 28 (a big number) and `jumbo` 48. A bare `fontSize: 15` fails `test/design/hardcoded_styles_test.dart`; the old off-scale sizes were moved to the nearest step (11 and 13 to `sm`, 15 to `md`, 17 to `lg`, 22 to `xxl`, 26 to `display`). Weights are a scale too: `AppFontWeight` (`lib/design/constants/font_weight.dart`) has `regular` 400, `medium` 500, `semibold` 600 and `bold` 700, the four faces of the bundled Poppins. A stock `FontWeight.w600` or `FontWeight.bold` fails `test/design/hardcoded_font_weight_test.dart`.

### Shape and spacing

| | Scale | Status |
|---|---|---|
| Radius | 4 (thumbnails, small clips), 8 (chips, small tiles), 12 (inputs, buttons), 16 (cards, dialogs), 24 (sheets, hero cards), pill (fully round) | **in code**: `AppRadius.xs`, `sm`, `md`, `lg`, `xl`, `pill` (`lib/design/constants/radius.dart`). A bare number in `BorderRadius.circular(...)` fails `test/design/hardcoded_radius_test.dart` anywhere outside that file; there is no baseline. |
| Spacing | 4, 8, 12, 16, 24, 32 | **in code**: `AppSpacing.xs` … `xxl` (`lib/design/constants/spacing.dart`), plus `webGutter` and `webTop` for the web shell. Existing screens still use bare numbers; move them over as you touch them. |
| Content width | 600 max on nasabah pages (`NasabahStyle.maxWidth`, `ContentBounds`) | in code |
| Content width on a scrolling page | `ContentFrame` (`lib/design/layout/content_frame.dart`) | **in code**: the cap is a side inset, not a narrower column. The scroll view spans the body, so its scrollbar is at the window edge, and each scroll view adds `ContentFrame.insetOf(context)` to its `padding` (a header or bar that does not scroll uses `ContentInset`). Do not wrap a scroll view in `ContentBounds`: the scrollbar would float in the middle of a wide window. `ContentBounds` is for things that do not scroll (a bottom bar, a table card). A fixed side panel next to a form grows by the inset on its outer side so its scrollbar is at the edge too. `MasterDetailLayout(masterScrolls: true)` frames a scrolling master this way (Jadwal agenda); a master that does not scroll (a table in a card) keeps `ContentBounds`, and its scrollbar sits inside the card. |
| Full-screen map picker | `MapPickerPage` (`lib/features/map/presentation/pages/`), `LayoutBreakpoint` | **in code**: on a phone the map fills the screen, the place search floats over it and the radius/coordinate controls sit in the bottom card. From `medium` up (web desktop) it follows Google Maps' shape: the controls — header, search with its results, radius, Lintang/Bujur and Simpan — are the `sidePanelWidth` panel on the **left**, and the map fills the rest of the window with the hint pill and locate button over it. Opened without a saved point it starts from the device fix, falling back to the UI campus (`-6.3703148, 106.8273785`). |
| Map outage | `TileHealth` (`lib/features/map/presentation/widgets/tile_health.dart`), `osmTileLayer()` | **in code**: one shared signal, flipped after `TileHealth.ambang` tiles fail on **every** configured source (OSM then CARTO, set in `osmTileLayer`). Screens never detect this themselves. When it is bad: Cari Bank keeps one banner and drops the Peta pill, the bank location page swaps the map for the coordinate plus "Buka di Maps", the picker keeps working (GPS, search, manual fields) with a notice, and bank registration still offers its three tile-free doors — Lokasi saya, Dari alamat, Tempel tautan. Never present an empty map grid as a map. |
| Page kinds on wide screens | `DataTableCard` (`lib/design/layout/data_table_card.dart`) | **in code**: a **data page** (Nasabah, Harga, Riwayat Aktivitas: a table with pagination) keeps its title, search and filters fixed at the top; the table is a card that fills the rest of the height and is the only thing that scrolls, so its scrollbar is inside the card. Pagination is the card's footer (`DataTableCard.footer`), never a footer of the page. Summary figures sit in the card's `toolbar` as one line. A **content page** (Dashboard, Profil, forms) scrolls as a whole under `ContentFrame`, header included, and has no pagination. Phones keep one column of cards, whichever kind. |

### Surfaces (**in code**, `lib/design/theme/app_theme.dart`)

- Dialogs: white, 16 radius, no Material tint.
- Bottom sheets: white, 24 top radius, no tint.
- Sheets and dialogs on wide windows (**in code**): never open a bottom sheet with `showModalBottomSheet`; a guard test (`test/design/raw_bottom_sheets_test.dart`) fails on it. Use `showAdaptiveSurface` (a form or detail), `showAdaptivePicker` (a list to choose from) or `showAdaptiveConfirmation` (a few lines and a choice). Each is a bottom sheet on a phone and a centred dialog from the medium breakpoint up, so a sheet as wide as a browser window never appears. A panel beside the list (Harga, Jadwal at expanded) is still preferred where it exists.
- Side sheets on wide windows (**in code**): a form that needs a whole screen on a phone opens as a panel against the right edge of a medium or wider **browser** window rather than covering the page — `SideSheetPage` (`lib/design/layout/side_sheet_presentation.dart`). It is a declared route with its own page, not a dialog opened on the navigator and not an `OverlayEntry`, so the browser back button, Esc and a click on the scrim all close the panel, and all three run the guard that asks before unsaved input is discarded. Opened with showGeneralDialog instead it added no browser history entry, so the browser back button popped the page underneath it and destroyed a half-typed setoran silently — measured in a browser on 30 Oct 2026. Below the medium breakpoint, and in the native app at every width including a tablet, the form keeps its own full-screen route — the panel exists to leave the web shell visible, and the native app has no shell to leave. That is why this is not one of the `showAdaptive…` family: the two containers differ by *navigation*, not just by wrapper, so the choice is a `resolve` the call site makes rather than a branch inside one helper. PRD 6.2.5 lists a toast, a confirmation modal, a bottom sheet and a skeleton but no side sheet; this fills that gap and should be folded back into the PRD.
- Create button (**in code**): on wide windows it is an `AppButton` in the page header (`AppPageHeader` or `AppBackHeader` `actions`), as on Nasabah, Harga, Kelola Pengumuman (web) and Draft Pencairan, which switch at the medium breakpoint, and Jadwal, which switches at expanded. The floating button remains below those widths.
- Pages: a `Scaffold` with no background of its own is white (`AppTheme.scaffoldBackgroundColor`); the Material default was a green-tinted off-white that made a screen unlike the rest.
- App bars: white, no scroll tint, 18/w600 Poppins title.
- Scrollbars: an 8 px rounded thumb (12 when hovered) in the soft grey of `AppColors.grey200`, 2 px off the edge it sits on, so it does not sit on the content. A scrollbar sits at the window edge because the scroll view spans the body (see `ContentFrame`).
- Web shell (browser, wide): the navigation rail is a white panel with a 1 px `AppColors.border` on its right edge; pages sit on white, the same as on the phone, and their cards stay white with a 1 px border. A page that paints its own `Scaffold` background must not hard-code a colour: call `WebContentSurface.pageColor(context, phone: …)`, which gives white inside the web shell and the phone colour everywhere else.
- Web page header (**in code**, `AppPageHeader`): every tab page in the web shell starts the same way. The body has `AppSpacing.webGutter` (32) left and right and `AppSpacing.webTop` (24) above the title. Title (`headline1`), optional subtitle, a 360 wide search and the page actions share one row on an expanded window; below that the search drops under the title. Do not build a page title, search placement or `AppBar` per page. Lists of records follow the same split: on a wide window Daftar Nasabah (`NasabahTable`) and Jenis Sampah & Harga (`HargaTable`) are tables with a header row, hover and a tinted selected row, and on a phone they are cards. Tapping a jenis sampah opens its detail (`HargaDetailSheet`: a bottom sheet on a phone, a dialog on a wide window) with two actions, Edit and Riwayat harga; editing is never the direct result of a tap. On an expanded window that detail, the edit form and the price history (`RiwayatHargaContent`, a timeline with the change from the version before) take turns in one side panel beside the table (`HargaDetailFlow`), so the table stays visible; below it they are a bottom sheet. The panel and the pair around it reach the right edge of the window: the shell no longer centres the body, `MasterDetailLayout` bounds the list to the content width only while no panel is open. Jadwal Kegiatan puts the month calendar (400 wide, always the whole month) beside the agenda when the list is at least 900 wide, and stacks them, with the week or month toggle, below that or while the form panel is open. The calendar and the "Berikutnya" card stay put while only the agenda scrolls. The card has one row per month, from the next 90 days, counting only the scheduled days that have not passed (this month is "Bulan ini", from today on); tapping a row opens that month from its first such day to the end, and the row holding the selected day is tinted. In an expanded window the agenda runs from the selected day to the end of its month, grouped by day with a heading and count each (one request with `date_from` and `date_to`); below it, and for a nasabah, it is the selected day only. "Buat Jadwal" is a header button in an expanded window and the floating button below it. Rail labels are 12 (`AppTextStyle.small`) in both the expanded and the narrow rail, in `AppColors.inkSoft`; the selected item uses `greenDark` on a `greenLight` indicator.
- Profile page (**in code**, `ProfilePage`): in the browser it is a destination of the shell, opened with `goBranch` from the rail profile tile, so the rail stays and no menu item is marked; it has the web page header and gutter and no back button. The account card is white with an outline in both the browser and the app: identity (avatar, name, role badge, email), with **Keluar** on its right in the browser and as the last item of the page in the app. **Simpan** is not on the page until a field changes; then a bar appears with "Perubahan belum disimpan" and goes away once saved.
- Menus (**in code**, `AppTheme`): a dropdown's list and a `PopupMenuButton` are white, not the seed-tinted canvas; hovered and focused rows are the soft green of a hovered table row (`greenLight` at 45%). A popup menu has a 12 radius and an `AppColors.border` outline. A `DropdownButton` takes its radius from a parameter, so pass `borderRadius: BorderRadius.circular(AppRadius.md)`; the framework gives it a shadow rather than an outline.
- Cards: white, flat, 16 radius, a 1 dp `AppColors.border` outline, no tint and no margin (put the margin where the card sits). A stock `Card(...)` needs no `color`, `shape` or `elevation`.

## 3. Components

Use these instead of building another one.

| Need | Use | Notes |
|---|---|---|
| Sheet header (title + close) | `BottomSheetHeader`, `AppSheetHandle` (`design/widgets`) | `BottomSheetHeader` already draws the drag handle. A sheet that lays out its own header uses `AppSheetHandle`; do not hand-build the bar. |
| Panel of a bottom sheet | `AppSheetContainer` (`design/widgets`) | White, 24 rounded top, rises above the keyboard, clears the system bar and scrolls. Put the sheet's own `Column` (or a `Form`) inside. |
| Label and value line of a detail | `AppDetailRow` (`design/widgets`) | `Metode  Tunai`: muted 13 label left, 13 medium value right; a long value wraps. Used by the pencairan and setoran sheets and the revisi page. |
| Header of a full Pengurus page | `AppBackHeader` (`design/widgets`) | Grey back button ("Kembali", 48 dp), a 20 bold title and optional `actions`. Without `onBack` it uses `maybePop`, so a `PopScope` is asked. Do not build a stock `AppBar`: `test/design/hardcoded_app_bars_test.dart` fails on a new one. |
| Caption above a form field | `AppFieldLabel` (`design/widgets`) | `NAMA LENGKAP`: small bold capitals in `AppColors.grey100`, hint inside the field. Do not use a floating `labelText`. **In code**: a field that refuses to submit while empty passes `isRequired: true`, which appends a `*` in `AppColors.danger` and makes a screen reader read the caption as "NAMA LENGKAP, wajib diisi" rather than announcing the asterisk. Mark an input, or the caption of a list whose inputs sit in repeated cards (`DAFTAR SETORAN`, `RINCIAN SETORAN` in the edit sheet): the cards carry their own per-field errors, so the inputs inside them stay unmarked. A caption over read-only content is a heading, not a field, and stays unmarked even when it reads the same. An optional field stays unmarked too (say `(opsional)` in its hint instead). Guarded in `test/design/widgets/app_field_label_test.dart`. |
| Button | `AppButton` (`design/widgets`) | Variants `primary`, `outlined`, `neutral` (cancel, back), `destructive`, `destructiveOutlined`, `warning`, `warningOutlined`, `tonal` (soft green, beside a primary) and `text` (a bare link inside a line of content). `size: AppButtonSize.compact` is 40 high with a 12 label and a 16 icon, for an action inside a card or a row; the regular size is 48 high, radius 12, 14 semibold label. Optional leading or trailing icon, `isLoading` and `expand`. Do not write a raw `ElevatedButton`, `FilledButton` or `OutlinedButton` in a screen, and no `styleFrom`: `test/design/raw_buttons_test.dart` and `test/design/hardcoded_button_styles_test.dart` fail on one outside `lib/design/`. A variation is a parameter of `AppButton`, not a new style. `TextButton` stays allowed. |
| Search | `CustomSearchField` | On a web tab page put it in `AppPageHeader`'s `search` slot, which sets the 360 width and the place. |
| Header of a side panel or sheet view | `AppPanelHeader` (`design/widgets`) | The only header of a panel view: back at the left (only in a view inside another view, always to its parent), title and a subtitle, close at the right (not in a sheet, which is dragged away). Fixed 56 high so the content under it does not jump between views; back and close are the same 40 dp ghost icon button. |
| Long form over a wide page | `SideSheetPage` (`design/layout`) | A panel at the right edge from the medium breakpoint up, with the page still visible behind it: for a form long enough to deserve its own screen on a phone, such as Setoran Baru. `SideSheetPresentation.resolve` says which windows get one — web only, so a phone and the native app alike keep the form's full-screen route — and `widthFor` keeps at least 160 px of the page uncovered, so a 600 wide window gets a narrower panel than a desktop. Pass a `SideSheetGuard` and the container asks before a stray click on the scrim, Esc or the browser back button throws the form away; leave it off and every one of those just closes the panel. Pair it with `AppPanelHeader`. `test/design/raw_side_sheets_test.dart` fails on a hand-rolled `showGeneralDialog` or `endDrawer`. |
| Header of a web tab page | `AppPageHeader` (`design/layout`) | Title, optional subtitle, search and `actions` on one row in an expanded window, search under the title below it. Pair with `AppSpacing.webGutter` and `webTop` padding. Used by Daftar Nasabah, Jenis Sampah & Harga, Riwayat Aktivitas and Jadwal Kegiatan. |
| Icon-only action beside buttons | `AppIconButton` (`design/widgets`) | White 48 square, 12 radius, hairline border, `tooltip` doubles as the screen reader label. Used for export and reset next to a period field. |
| Status chip | `CustomStatusBadge` | |
| Filter / tab pill | `AppChip` (`design/widgets`) | Announced to screen readers as a selected or unselected button, ripple, 48 dp hit area, optional icon and count. Used by the nasabah, harga and pencairan filters and the metode of both pencairan forms; `PencairanChip` wraps it. `test/design/single_chip_test.dart` fails on a stock `ChoiceChip(` or `FilterChip(`. |
| Tappable icon, link or field | `AppTapTarget` (`design/widgets`) | Button role, optional `label` for icon-only controls, ripple, 48 dp hit area, optional selected state for options in a group. Use instead of a bare `GestureDetector`. |
| Tappable white card | `AppTappableCard` (`design/widgets`) | Button role that reads the card's own text, ripple on top of the fill. Used by the nasabah, harga and membership cards. A card that also holds its own actions (the Jadwal card with Batalkan and Terbitkan) wraps the whole card, action row included, in one `InkWell` with the soft green `hoverColor`, so the hover and ripple reach the rounded edge; `AppTappableCard` is not used there because it merges the buttons into one semantics node. |
| Confirm dialog | `showAppConfirmDialog` (`core/bases/widgets`) | A plain yes or no; answers `true` only on confirm. Built on `AppDialog`. Used by logout, leaving onboarding, Jadwal, pencairan and superadmin approvals. |
| Dialog with a form | `AppDialog` (`design/widgets`) | Title, a message or any `content` (a text field, for instance), a quiet cancel and a confirm `AppButton`; `destructive` paints confirm red. |
| Decision about a person or an item | `AppIconDialog` (`design/widgets`) | An icon in a tinted circle (`AppDialogTone.positive`, `warning`, `danger`), a centred title, a message with spans so a name can be bold, and two equal buttons. `isLoading` locks both while the action runs. Used to activate or deactivate a nasabah or a jenis sampah. `test/design/hardcoded_dialogs_test.dart` fails on a new `AlertDialog(` or `Dialog(` in a screen, with no exceptions. |
| Dialog for a photo or other media | `showAppMediaDialog` (`design/widgets`) | A white dialog with a close icon at the top right, the media padded in the middle and a neutral close `AppButton` below (`closeLabel`). The barrier is Flutter's default, like every other dialog. Used by the proof photo of a bank sampah. |
| Empty state | `EmptyView` | |
| Loading list | `SkeletonListItem` | Avoid a bare spinner for lists. |
| Loading / empty / error / content in one | `PageStateView` (`design/layout`) | New; adopt on new pages. |
| Pull to refresh | `AppRefreshIndicator` | |
| Feedback after an action | `AppNotification.showSuccess` / `showError` / `showWarning` | Do not use `SnackBar`. |
| Form field look | `appInputDecoration`, `appInputStyle` (`design/constants/form_style.dart`) | White, 12 rounded, green focus, `AppColors.danger` on error. Takes `hintText`, `errorText`, `prefixText`, `prefixIcon`, `suffixIcon`, `hasError` and `focusColor` (seven at most, which SonarCloud allows); add a `labelText` or `helperText` with `copyWith` on the result; use `PhonePrefix` for the "+62" of a phone field. Text-field borders are intentionally not in the theme, so build the decoration through these functions: `test/design/hardcoded_input_decoration_test.dart` fails on a new raw `InputDecoration(`. |
| Search field, value inside a card | `appSearchDecoration`, `appBorderlessInputDecoration` (same file) | Soft fill with no outline and a search icon; no border at all. `CustomSearchField` and `NasabahSearchBar` use the first. |
| Labelled text field with a password toggle | `AppTextField` (`design/widgets/atom`) | Built on `appInputDecoration`. |
| Nasabah cards and app bar | `NasabahCard`, `NasabahPageAppBar` | `NasabahPageAppBar(showBack: true)` for a Nasabah page reached from another one (approval, bank detail, PDF preview); an optional `subtitle` sits under the title (Riwayat Harga shows the jenis sampah there). |
| Nasabah data screens | `NasabahResource` | One load/error/retry/reload shape. |

## 4. Patterns worth repeating

These came out of the audit as the strongest existing screens.

- **Label over value** rows with a leading icon and a divider (nasabah profile).
- **Amount hero**: one large number on a green card, secondary info under it (dashboard, beranda, tabungan).
- **Detail sheet**: title + status chip, an identity block, a tabular breakdown with a bold total, then a highlighted balance block (`DetailTransaksiBottomSheet`).
- **Forms**: uppercase small label above each field, inline error under the field with a red border, a sticky primary action at the bottom.
- **Confirm dialogs** state the consequence ("Saldo nasabah … akan dihitung ulang"), not just "Are you sure?".

## 5. Open decisions

### 5.1 One green (decided)

`AppColors.greenDark` (`#006D44`) is the only primary green: buttons, FAB, nav, hero cards, links, selected filter chips and amounts. It is the emerald of the logo (the logo's main green is about `#04845C`). The earlier muted sage `#5D8E6C` was a different color family and failed contrast, so it is gone; `test/design/single_primary_green_test.dart` pins the value and fails if a screen defines its own copy. `NasabahStyle.emerald` and `emeraldDark` are aliases of the same green.

The mint tint that used to sit next to it is gone; badges and the saldo block use `AppColors.greenLight`.

### 5.3 Accessibility baseline: WCAG 2.1 AA (decided)

The app follows WCAG 2.1 AA for color: 4.5:1 for normal-size text and for white text on a fill, 3:1 for large text and UI components. The primary emerald `#006D44` is 6.4:1 on white and clears 4.5:1 on the card off-white, `greenLight` and the mint tint. (The earlier sage `#5D8E6C` was 3.78:1; a darkened sage `#4D765A` passed but looked olive next to the logo.) `test/design/contrast_test.dart` checks these pairs and runs Flutter's `textContrastGuideline` on themed buttons. A new color pair used for text should be added to that test.

Known gaps against this baseline, not yet audited screen by screen: light grey hint and caption text (`Colors.grey[400]` and similar), touch targets under 48 dp, and the one remaining `GestureDetector`, the payment summary header, which needs its swipe gesture and is given button and expanded semantics by hand.

## 6. Content and formatting rules

- **Rupiah** with a dot as thousands separator and `Rp ` prefix: `Rp 41.250`, never `Rp 3500`. Use `CurrencyFormatter` (`formatRupiah`, `formatNumber` without the prefix, `formatRupiahValue` for backend values); `test/design/single_rupiah_formatter_test.dart` fails if a file groups digits by hand.
- **Weight** in kg with a decimal comma and no trailing zeros: `3 kg`, `1,5 kg`. Never `3.000 kg` (reads as three thousand). Use `WeightFormatter.formatKg`.
- **Dates** `dd/MM/yyyy`; Indonesian month names in long form.
- **Role names**: Pengurus (`pengelola`) is the staff account role for managing a bank sampah. `induk` and `unit` describe bank sampah organization types, not account roles; the primary Pengurus distinction remains separate. Nasabah is the customer; Superadmin.
- **Filters**: Riwayat Aktivitas has one filter row, not a chip per option: a `SegmentedButton` for the type (Semua, Setoran, Pencairan), one outlined period button that opens `PeriodePickerSheet` (every preset plus "Rentang tanggal…"; a bottom sheet on a phone, a dialog on a wide window), a Reset that shows only when something differs from the default (text button on a wide window, `AppIconButton` on a phone), and the XLSX export (a labeled outlined button on a wide window, an icon button with a tooltip on a phone). The summary is one white bordered strip of five metrics (Saldo emphasised) on a wide window; on a phone it is Setoran (green) beside Pencairan (red), Saldo full width below and a caption with the count and weight. It is hidden when the period has no activity. On a wide window the feed is a table (`AktivitasTable`: Waktu, Nasabah, Tipe, Rincian, Nominal); on a phone it stays day-grouped cards.
- **Pencairan detail**: opens like the harga detail (`showAdaptiveSurface`: sheet on a phone, dialog on a wide window): the nasabah as avatar, name and badges (status, Diperbarui), a card with the nominal in `AppColors.danger` above Potongan and Dibayar, a card with Metode, Tanggal, Keterangan and Dicatat oleh, a green saldo block (before → after), then Riwayat Perubahan (outlined, only when edited) beside Edit Pencairan. Riwayat Perubahan lists the current version, then each change as what moved, old value struck through then the new one, with the reason, who and when; it does not repeat unchanged fields.
- **Navigation**: the tab is called Aktivitas and opens the screen titled Riwayat Aktivitas.
- **Language**: all user-visible text is Indonesian, including Material widgets such as the date picker (`locale: id` with `flutter_localizations` in `lib/app.dart`).
- **Destructive actions** (logout, delete, cancel) ask for confirmation with `showAppConfirmDialog` (`destructive: true` paints the confirm button red). Do not build an `AlertDialog` per screen.

## 7. Checklist for a new screen

- [ ] Colors and text from tokens, no new literals. `test/design/hardcoded_styles_test.dart` fails on any raw `Color(0x…)`, `Color.fromARGB`, `Color.fromRGBO`, `Color.from` or `fontSize:` outside `lib/design/` (font sizes only live in `font_size.dart`). There is no baseline.
- [ ] Stock widgets left alone, so the theme applies.
- [ ] Sheets use `BottomSheetHeader`.
- [ ] The screen or overlay has a counterpart in the Figma kit, built from its components. If you introduce a new pattern, add it to Figma and to the mapping table in section 8.
- [ ] Loading, empty and error states handled.
- [ ] Amounts and weights go through the formatters.
- [ ] Feedback through `AppNotification`.
- [ ] Checked at a narrow phone width and, for web roles, a wide one.
- [ ] Long names truncate with an ellipsis and do not collide with amounts.

## 8. Figma design kit

The design kit is the visual twin of this guide: the same tokens, the same components, and a mirror of the screens and overlays that exist in the app for **Pengurus** and **Nasabah**.

- **File:** [PILAH 2.0](https://www.figma.com/design/VF8jKsBUS0K8jIG8ZEaIad), in the **PILAH 2.0** Figma team. The link only opens for team members; ask a team admin for access.
- **Source of truth:** the code. Figma copies values from Flutter (`colors.dart`, `text_style.dart`, `app_theme.dart` and the shared widgets), not the other way round. When Figma and the code disagree, the code wins and Figma gets fixed. A few values in Figma deliberately follow the code where the code is off the scale (see 8.5).

### 8.1 What is on each page

| Page | Contents | Use it for |
|---|---|---|
| **Components** | Variables (colors, radius, spacing), text styles `AppText/*`, and every component listed in 8.3 | Building any new screen or overlay |
| **Mobile Screens** | Pengurus (dashboard, nasabah, harga, aktivitas, jadwal, profil, pencairan), Superadmin, auth, and the **Nasabah (mobile)** section (beranda, tabungan, jadwal, profil, approval, onboarding) | Reference for layout and hierarchy |
| **Mobile Overlays** | Bottom sheets, dialogs, date and time pickers, popup menus, drawer, toast, and a few extra pages, each on top of its base screen with the 54% scrim. Grouped by role and type | Reference for anything that opens over a screen |
| **Dashboard Web** | The Pengurus dashboard at desktop width | Web layout reference |
| **Existing UI** | Raw screenshots of the running app (mobile, web, overlays) | **Archive only.** Compare against it, never build from it |

Frames are 390 wide. The real app is shown at 486 in the screenshots, so text looks about 25% larger in Figma at the same proportions. This is expected.

### 8.2 Tokens

Figma variable and style names mirror the Flutter tokens:

| Figma | Flutter |
|---|---|
| `brand/greenDark`, `brand/greenLight` | `AppColors.greenDark`, `AppColors.greenLight` |
| `text/black`, `text/grey100`, `text/inkSoft` | `AppColors.black`, `grey100`, `inkSoft` |
| `surface/surface`, `surface/cardOffWhite`, `surface/fill` | `AppColors.surface`, `cardOffWhite`, `fill` |
| `border/border`, `border/grey200` | `AppColors.border`, `grey200` |
| `danger/danger`, `danger/dangerLight` | `AppColors.danger`, `dangerLight` |
| `warning/warning`, `warning/warningLight` | `AppColors.warning`, `warningLight` |
| `radius/sm…xl` (8, 12, 16, 24), `spacing/xs…2xl` (4, 8, 12, 16, 24, 32) | the scales in section 2 |
| `AppText/Headline 1`, `Title 1`, `Headline 3`, `Body Small`, `Extra Small` | `AppTextStyle.headline1`, `title1`, `headline3`, `small`, `extraSmall` |

Apply a variable or style instead of typing a color or size. A literal in Figma is the same mistake as a `Color(0xFF…)` in Dart.

### 8.3 Component to widget map

Find the component in Figma, then use the Flutter widget on the right. **No shared widget** means the Flutter side still builds it inline; do not invent a second copy, reuse the existing pattern or extract a shared widget first.

| Figma component | Flutter | Notes |
|---|---|---|
| `Button` (Primary, Outlined, Destructive) | `CustomPrimaryButton`, `CustomOutlinedButton` | 48 high, radius 16 |
| `Chip` | `AppChip` | |
| `Card` | `AppTappableCard`, `NasabahCard` | |
| `Sheet Header` | `BottomSheetHeader` | Grabber, 20 bold title, 36 close button |
| `Status Badge` | `CustomStatusBadge` | Aktif, Nonaktif, Menunggu |
| `App Bar`, `Page Header`, `Section Header` | `NasabahPageAppBar`, theme app bar | |
| `Text Field`, `Field/Select`, `Field/Date`, `Field/Area`, `Field/Phone`, `Field/Money` | `appInputDecoration`, `appInputStyle` | Label above the field, uppercase |
| `Search Field` | `CustomSearchField` | |
| `FAB` | `FloatingActionButton` (theme) | 56, radius 16 |
| `Stat Card`, `Total Kas Card`, `KPI Card` | `StatCard`, `TotalKasCard` | |
| `Nasabah List Item`, `List Row`, `Activity Item` | `NasabahListItem`, `ActivityItem` | |
| `Bottom Nav`, `Bottom Nav (Nasabah)`, `Nav Item` | `RoleNavigationBar`, `RoleNavigationRail`, `RoleNavigationDrawer` | Bar on phones, rail and drawer on web |
| `Dialog/Confirm` (Destructive true or false) | `showAppConfirmDialog` | |
| `Dialog/Icon Confirm` (Warning, Success) | `HargaConfirmationDialog`; the Nasabah deactivate dialog is built inline | Candidate for one shared widget |
| `Toast` (Success, Error, Warning) | `AppNotification.showSuccess`, `showError`, `showWarning` | Appears at the top |
| `Menu Item` | `PopupMenuButton` items | |
| `Checkbox` | `Checkbox` (theme) | |
| `Notice`, `Detail Row`, `Option Card` | **no shared widget** | Used in detail sheets, edit forms and the Transaksi Baru chooser |
| Date picker, time picker (frames in *Mobile Overlays*) | Material `showDatePicker`, `showTimePicker` | Not components; the time picker is an approximation |
| `Icon/*` | Material icons of the same name | Redrawn as vectors; swap by instance, do not paste an image |

### 8.4 How to use it

**Designing or changing a screen** (when you ship UI work, the `ship` skill runs this design-first loop for you)
1. Start from the components on the *Components* page. Do not detach instances to tweak them; if a variant is missing, add it to the component.
2. Bind colors, radii and text to variables and styles (8.2).
3. Put overlays on top of their base screen with the same scrim as the app (54% black), as in *Mobile Overlays*.
4. Add the new screen or overlay to *Mobile Screens* or *Mobile Overlays* in the same change that ships it in Flutter.

**Building a screen in Flutter**
1. Find the screen or overlay that is closest in Figma and read which components it uses (8.3).
2. Use the widgets in the right-hand column. If a row says no shared widget, follow the nearest existing implementation and mention it in the PR.
3. Check the result against the frame: hierarchy, spacing and which component is used matter more than exact pixels.

**Changing a token or a shared component**
1. Change the code first (`colors.dart`, `text_style.dart`, `app_theme.dart` or the widget).
2. In the same PR, update the matching variable, style or component in Figma and mention it in the PR description.
3. Update the tables in this section when a component is added, renamed or gets a shared widget.

**Do not**
- Build from *Existing UI*; it is a dated capture of the app, not a design.
- Copy hex values out of Figma into Dart. Use the token.
- Edit the file from a view-only seat and expect it to save; ask a team admin for an edit seat.

### 8.5 Known gaps

- Some values follow the code where the code is off the scale: the total-kas card uses radius and padding 20, list avatars are 50, and several texts use 14, 15 and 16. Figma leaves those unbound until the code is moved onto the scale (see section 2).
- Pages that are not rebuilt from components yet: the PDF preview, and the web desktop screens other than the dashboard. They exist only as screenshots in *Existing UI*.
- The Superadmin and Pengurus Induk screens are only partly mirrored. The proof-image dialog and the approval message dialog are not.
- Nasabah has no web version; its frames are phone-only.
