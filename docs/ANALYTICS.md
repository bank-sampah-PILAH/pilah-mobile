# Usage analytics

PILAH sends a small number of events to PostHog so the team can see where
pengurus and nasabah slow down, give up, or run into errors. **The screen is recorded on
Android, iOS and the web, with personal data hidden and only the fixed labels of
the app readable** (see "Screen recording" below). Events say *what* a user did (which step, how long, how many, what went
wrong), never *who* they are or what was on their screen.

Nothing is sent until a pengurus or a nasabah has agreed in the consent dialog,
and nothing is sent for a Super Admin or a signed-out user. Both roles see the
same text, and both can withdraw in Profil. Login, registration and onboarding
are not recorded.

## Sending an event

```dart
ref.read(analyticsClientProvider).capture('setoran_disimpan', {
  'jumlah_item': request.items.length,
});
```

`capture` does nothing before the user agrees or after they withdraw, so call it
without checking. See `transaksi_baru_page.dart` for a real one.

Screens are reported automatically: `AnalyticsScreenTracker` names each screen
after its route pattern (`nasabah/:id`, never the real id). Each `$screen` event
says which screen the user came from (`layar_sebelumnya`) and how many seconds
they stayed there (`durasi_layar_sebelumnya_detik`). `app_dibuka` is sent once
when analytics starts. Do not send those yourself.

## Naming

* `snake_case`, Indonesian, past tense: `<objek>_<aksi>`, such as
  `setoran_disimpan` or `jadwal_dibuat`.
* One event for one thing that happened. Put variations in properties, not in
  new event names.
* Keep each feature's event names in a file of its own, such as
  `lib/features/transaksi/analytics/transaksi_events.dart`, so features do not
  conflict when worked on together.

## Properties

Only the names in `AnalyticsProps.allowed` (`lib/core/analytics/analytics_props.dart`)
may be sent. Anything else fails an assertion in debug builds and tests, and is
quietly left out of a release build. To send something new, add its name to that
list after checking it holds **none** of these:

* a name, email address, phone number, address or id of a person;
* a money amount, price, balance or total;
* text somebody typed, including search words;
* an address with real values in it (use the route pattern);
* a raw error message (use `error_code`, `jenis_error`, `http_status`).

Good properties are counts (`jumlah_item`), durations in seconds
(`durasi_detik`), steps (`langkah`), outcomes (`berhasil`), error codes, and
names from a fixed set (`jenis_filter`, `masalah`). Text that looks like an email
address or phone number is refused even under an allowed name.

## Testing

Use `FakeAnalyticsClient` from `test/support/fake_analytics_client.dart`. It
runs every event through the same property check, so a test that sends a
property that is not allowed fails right there.

```dart
final analytics = FakeAnalyticsClient();
// override analyticsClientProvider with analytics, then:
expect(analytics.events.single.name, 'setoran_disimpan');
expect(analytics.events.single.properties, {'jumlah_item': 1});
```

## How it is switched on

`ENABLE_POSTHOG`, `POSTHOG_API_KEY`, `POSTHOG_HOST` and `POSTHOG_ENVIRONMENT`
in the web `.env` (see `.env.example` and `docs/DASHBOARD_DEPLOYMENT.md`).
Staging and production share one PostHog project, so every event can be filtered
by `environment`. On the web, automatic capture is switched off in the client and
only load time is measured automatically; the screen recording and the heatmaps
are described below.

## Screen recording (Android, iOS and web)

The mobile apps also record the screen (PIL-473), so the team can open the
session of a user who got stuck and see what went wrong. The recording is
masked: `maskAllTexts` and `maskAllImages` are on, so every text, icon and image
is a black block, except what is revealed on purpose (below). No name, balance,
address, photo, email or phone number can be read in it. Do not turn those off.
The consent text says the same: personal data is masked and the fixed labels of
the app stay visible. It must never say that only the layout is visible.

Three things are shown on purpose, so a viewer can tell which screen and which
step it is: field captions (`AppFieldLabel`), page and sheet titles
(`AppPageHeader`, `BottomSheetHeader`) and button labels (`AppButton`). They are
wrapped in `RevealInReplay` (`lib/core/analytics/replay_masks.dart`). Before you
reveal anything else, or pass a dynamic value to one of these widgets, check it
can never hold what a user typed or what the server sent (a name, an
address, an amount, a note). The charts of the dashboard are drawn on a canvas
that the masks do not reach, so they are wrapped in `HideInReplay`; do the same
for anything new that draws figures itself.

- It starts and stops together with analytics: after the user agrees, never
  for a Super Admin, and not after they withdraw. The maps that can show where
  the device is (the bank search map and the map picker) are wrapped in
  `HideInReplay`.
- Agreements given before recording existed are not honoured for it: the
  user is asked again with the new text (`AnalyticsConsentStore.read(screen:
  true)`). A refusal stays a refusal.
- The web records too, as pictures of Flutter's one canvas. A DOM mask cannot
  reach text drawn on a canvas, so the plugin walks the widget tree and sends
  the rectangles to cover through `canvasCapture.maskRegionsFn` (posthog-js
  1.408 or newer). A frame without rectangles is skipped, not sent. The page's
  own text is masked (`maskTextSelector: '*'`), the accessibility copy of the
  widgets (`flt-semantics-host`) is blocked, and neither the browser console
  nor network requests are recorded: a debug build prints what the server
  answered in the console, and that holds names. Proven on 5 Nov 2026 by
  decoding the `$snapshot` frames of a real session: every text and icon was a
  black box, and no name or email was found in the payload. The recording does
  not carry the route of the page: no rrweb Meta event and no `#/…` route were
  found in the frames. It does carry the site's origin and the addresses of its
  static files, as part of the recorded page structure (`<base href>`, script
  and icon links), so the consent text says the route is not sent but the site
  address and its files are recorded.
- posthog-js treats a headless browser as a bot and drops every event, so an
  automated check must run with a normal user agent.
- The recorder (`PostHogWidget`) is put around the app by
  `AnalyticsRecordingRoot` once analytics has started. The app is kept under a
  global key, so adding the recorder does not rebuild it.

## Heatmaps (web)

The web client also records where users click and move the pointer, so the
team can see which buttons are used and which are missed (the click, rageclick
and mouse-movement heatmaps of PostHog). Like the screen recording it starts
after the user agrees and stops when they withdraw, and it is on in every
environment: `enable_heatmaps` is true whenever the recording client is used.

What is sent is one `$$heatmap` event every few seconds with a list of points
per screen: `x`, `y`, the type (`click`, `rageclick` or `mousemove`) and the
viewport size that posthog-js adds. Nothing of the screen is in it: the app is
one canvas, so there are no elements, texts or ids to send.

What this depends on (`lib/core/analytics/heatmap/`):

- **A screen is named by its route pattern, never by its address.** `before_send`
  files each point under `/#/nasabah/:id` instead of `/#/nasabah/<id>`, drops the
  query, and drops points on a screen that matches no route
  (`HeatmapUrlSanitizer`, fed by `AppRouterConfig.routePatterns()`). No id can
  leave in the key, and `$current_url` stays denied. The key keeps the origin and
  the path the app is served under (`https://host/sub/#/nasabah/:id`), so the
  toolbar finds it. A new route is picked up from the router; do not put data in
  a path pattern.
- **Dead clicks are not sent.** A canvas has no page changes to react to, so
  posthog-js flags every click as dead and the data says nothing.
- **The position is on the page, not on the screen.** Flutter scrolls inside its
  canvas, so the document never scrolls and posthog-js would put every click on
  the first screenful. `ScrollOffsetTracker` learns how far each vertical
  scrollable is scrolled, and `PosthogWebHeatmap` replaces the library's
  `scrollManager.scrollY` and `scrollX`: a click gets the offset of the list that
  was tapped (0 for fixed chrome such as a bar), and between clicks the main
  list's offset, so the toolbar overlay follows the page. This reads posthog-js
  internals; the browser test fails if the library stops using them.

To look at the heatmaps, open the app from PostHog's toolbar launch link
(`/#__posthog=...`). `web/index.html` moves that state out of the address before
the router can read it as a route, and the web client hands it to
`posthog.loadToolbar`, but only when it is a toolbar login (`action:
ph_authorize`) with this project's token, as posthog-js itself asks of a link it
reads; anything else in the address is ignored. The toolbar needs a PostHog plan
with toolbar heatmaps.

The toolbar only opens where analytics is running, because that is when the
library is loaded: sign in with an account that may be recorded (pengurus or
nasabah), switch "Analitik penggunaan" on, and allow `posthog.com` in any ad or
tracker blocker, including one built into the browser. With the library blocked
the switch stays off.

**Authenticate.** The toolbar signs in to PostHog by leaving the app and coming
back with `__posthog_toolbar=code:...` in the address, which it reads only as it
starts. By then the app has rewritten the address, so `web/index.html` keeps the
code aside and `PosthogWebHeatmap.restoreToolbarLogin` puts it back until the
toolbar has read it. Without that the toolbar asks to authenticate forever. It
does nothing unless this browser started the login (`_postHogToolbarPKCE`).

**Save to PostHog.** The toolbar saves a picture of the page by copying the page
at several widths, and it only copies canvases it finds in the normal page.
Flutter's canvas sits inside a shadow root, so the picture would be white. For
people who are viewing heatmaps, `HeatmapMirrorCanvas` puts a hidden copy of
Flutter's canvas first in `<body>`, redrawn twice a second, never visible and
never taking input. It exists only when `localStorage.ph_heatmap_view` is `1`:
opening the app from the toolbar launch link sets it, and it stays for that
browser and address (clear it with `localStorage.removeItem('ph_heatmap_view')`).
Ordinary visitors never get the copy. The Chrome extension does not use the
launch link, so there the flag is set by hand. Save captures the screen that is
visible at each width; use a tall browser window to capture a whole page.

### Panels over a page

Drawers, sheets, dialogs and pickers are drawn over a page that keeps its
address, so their taps would be filed under the page behind them (with that
page's scroll offset added). While a panel is open, the address carries its name,
`#/dashboard?surface=drawer`. posthog-js files taps per address and the toolbar
follows it, so each panel has a heatmap of its own. `PosthogWebHeatmap` writes
the name, takes it out when the panel closes, and checks the address again just
before posthog-js reads it at each click.

- The shared helpers (`showAdaptiveSurface`, `showAdaptivePicker`,
  `showAdaptiveConfirmation`, `showAppConfirmDialog`), `AppDialog`,
  `AppIconDialog`, `AppMediaDialog`, the side menu and the side sheet mark their
  panels with a generic name through `HeatmapSurface`: `sheet`, `picker`,
  `confirmation`, `confirm`, `dialog`, `media`, `drawer`, `side-sheet`.
- Give the widget of a new panel its exact name with
  `.heatmapLabel('detail-nasabah')` (or `HeatmapSurfaceLabel`) at the end of its
  `build`. Without one the generic name is used. Where the same widget is shown
  inline in a page, the label does nothing.
- Name a panel for its purpose, as the widget is called in the app
  (`detail-nasabah`, `pilih-periode`): lowercase words joined by hyphens, never
  data, and never a state or a copy of one, so no digits (not
  `riwayat-detail-2`). One label names one widget.
  `test/design/heatmap_panel_names_test.dart` checks all of this. Names are
  stored in PostHog: renaming one splits its history, so treat each as permanent.
- While a panel is open only the scrollables inside it place a tap, not the page
  behind it.

### Pages opened with push

go_router leaves the address unchanged when a page is pushed
(`GoRouter.optionURLReflectsImperativeAPIs` is false), so a pushed page's taps
would be filed under the page behind it. Mark such a page with
`.heatmapPushed('profil', route: ProfilePage.route)` at the end of its `build`
(`PushedPageSurface`): it acts as a panel only when it was pushed, and is left
alone when it is reached with `go`, so it is never filed under two names. A page
opened with `Navigator.push` uses `heatmapPanel('name', builder)` on the builder
of its route, and `test/design/heatmap_panel_names_test.dart` fails for a custom
route that does not. Marked today: Transaksi Baru, profile, the draft list and
editor, pengumuman detail and form, notifications, the PDF previews and the map
pages; the legal, registration and onboarding pages opened with `context.push`
are not. Do not turn on
`optionURLReflectsImperativeAPIs` instead: pages that need `extra` then fall back
to another page on reload or from a copied link.

Not available: scroll depth (it needs `$current_url`, which is denied) and any
heatmap on Android or iOS (PostHog has none there).

## Who an event belongs to

After a user agrees, analytics is told their **id from the backend**
(`AuthEntity.id`), never a name, email address or phone number, and their role.
Every event after that belongs to that id, which is what lets funnels and
retention count people instead of clicks. Withdrawing, or signing out, forgets
the user (`reset`), so whoever uses the device next is not tied to them.

Every event also carries `environment` (`staging` or `production`, which share
one PostHog project), `platform` (`web`) and `kelas_layar` (`ponsel`, `tablet`
or `desktop`, from the screen width). Filter by `environment` in every insight.

**This id is personal data.** We can link it to a real person through our own
database, so it is pseudonymous, not anonymous. Treat it that way: it is sent
only with the user's consent, nothing else that names them is sent with it,
and the privacy policy must say what is noted, why, who processes it (PostHog,
servers in the US), how long it is kept, and how to refuse or withdraw. Whether
this meets UU PDP, including sending data abroad, has not been checked by a
lawyer.

### Deleting one person's analytics data

When a user asks for their data to be deleted:

1. Find their id: it is the user id the backend holds for their account, so the
   person who handles the request looks it up there.
2. In PostHog, open **Persons**, search for that id, open the person and choose
   **Delete person** (delete their events too).
3. Record the request and the date, and tell the user it is done.

PostHog keeps no name or email for them, so the id is the only way to find the
person. Withdrawing consent in Profil stops new events at once but does not
delete earlier ones; that needs the steps above.

## Two roles in one project

Pengurus and nasabah share the project, many screen names (`dashboard`,
`jadwal`, `profile`) and several events (`app_dibuka`, `$screen`, search and
validation events). **Filter every insight by `peran`**, the event property, not
a person property: an account with both roles is one person. When such an
account switches role, `peran` is registered again at once. HogQL insights only
follow the dashboard filters when their query uses `{filters}`.

On the web every event also carries `versi_app` (the build's `APP_VERSION`), to
compare before and after a change. The Android SDK sends `$app_version` itself.

Heatmaps are filed under route patterns, so on the shared routes the clicks of
both roles land on one heatmap.

## Nasabah events

Besides `app_dibuka` and `$screen`, which every user sends. Names starting with
`nasabah_` are what a pengurus does *to* a nasabah, so a nasabah's own events
do not use that prefix. Pages opened with `push` (bank detail, price comparison,
"Bank sampah saya") are not seen by `$screen`; their events are how they show.

| Event | Properties | Sent when |
|---|---|---|
| `beranda_dimuat` | `durasi_muat_detik`, `jumlah_bagian_gagal` | the first load of the home ends |
| `tabungan_dibuka` | `sumber`: `kartu_saldo`, `lihat_semua`, `navigasi` | Tabungan is opened |
| `kalender_jadwal_dibuka` | `sumber`: `kartu_beranda`, `lihat_semua`, `navigasi` | Jadwal is opened |
| `jadwal_tanggal_dilihat` | `cara`: `awal`, `ketuk`, `minggu`, `bulan`; `ada_hasil`; `ada_mendatang` (`awal` only) | the agenda of a day comes on screen |
| `jadwal_tampilan_diubah` | `tampilan`: `minggu`, `bulan` | the calendar is expanded or collapsed |
| `riwayat_filter_diubah` | `jenis_filter=tipe`, `nilai_kelas` | Setoran/Pencairan tab changes |
| `riwayat_detail_dibuka` | `jenis_aktivitas` | a setoran or payout detail is opened |
| `riwayat_diekspor` | `format=pdf`, `berhasil` | the report is prepared |
| `laporan_diunduh` | `format` | Unduh is pressed on the report |
| `bank_saya_dibuka` | `sumber` | "Bank sampah saya" is opened |
| `bank_pic_dihubungi` | `sumber` | the bank's call button is pressed |
| `bank_aktif_diganti` | `sumber` | another bank is made active |
| `pengajuan_bank_dimulai`, `pengajuan_bank_dikirim` | `sumber` | the application form is opened, and closes as sent |
| `pengajuan_bank_gagal` | `alasan`: `bank_belum_dipilih`, `ditolak_server`; `durasi_detik` | Send does not go through |
| `pengajuan_bank_dibatalkan` | `langkah_terakhir`: `belum_pilih`, `sudah_pilih`; `durasi_detik` | the form is left unsent |
| `perbandingan_dibuka` | `sumber` | a price comparison is opened |
| `perbandingan_bank_ditambah` | `jumlah_dipilih` | a bank is added to it |
| `notifikasi_dibuka` | `via`: `lonceng`, `push` | the notification list is opened (any role) |
| `notifikasi_dibersihkan` | `berhasil` | clearing the list is confirmed (any role) |
| `profil_ubah_dimulai` | | Ubah profil is opened |
| `profil_ubah_gagal` | `http_status` when the server answered, `durasi_detik` | a save fails |
| `profil_ubah_dibatalkan` | `durasi_detik`, `jumlah_bidang_diubah` | the edit is given up, by Batal or by leaving |
| `profil_pengaturan_disimpan` | `bidang_diubah` | the profile is saved (field names only) |

A first application, from the waiting screen, is only seen being started.

### Lists

`BrowseAnalytics` follows a visit to a list that grows. Every first page starts
a new `alur_id`; `area` is `riwayat_setoran`, `riwayat_pencairan`,
`cari_bank` or `notifikasi` (any role; opening a row means marking it read).

| Event | Properties |
|---|---|
| `jelajah_dimulai` | `jumlah_hasil_kelas` of the first page (history) or of all matches (bank search) |
| `jelajah_dimuat_lagi` | `halaman_ke` |
| `jelajah_item_dibuka` | `posisi_hasil_kelas`, `durasi_detik` since the first page, `halaman_ke` |

Read them per `alur_id`: a visit with no `jelajah_item_dibuka` opened nothing.
The bank search also sends the `pencarian_*` events (`area = cari_bank`); filter
the pengurus search insights by `area` as well as `peran`. Not followed yet:
the search boxes in "Bank sampah saya" and in the price comparison.

## Reading the results

The dashboard guide, and how to build funnels and retention from these events,
is in PIL-456 and PIL-466.
