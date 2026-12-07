# Usage analytics

PILAH sends a small number of events to PostHog so the team can see where
pengurus and nasabah slow down, give up, or run into errors. **The screen is recorded on
Android, iOS and the web, with personal data hidden and only the fixed labels of
the app readable** (see "Screen recording" below). Events say *what* a user did (which step, how long, how many, what went
wrong), never their name or what was on their screen. They do belong to an
account id (see "Who an event belongs to").

Nothing is sent until a pengurus or a nasabah has agreed in the consent dialog,
and nothing is sent for a Super Admin or a signed-out user. Both roles see the
same text, and both can withdraw in Profil. Login, registration and onboarding
are not recorded.

Taking over? Read "Account, plan and access" and "Dashboards". The figures that
can change (plan limits, saved filters, settings) are as of 7 December 2026.

## Account, plan and access

- PostHog Cloud (US), <https://us.posthog.com>: organization **PILAH**, with one
  project, "Default project" (id `693641`). Staging and production share it. The
  project's time zone is UTC, so a day in a chart starts at 07.00 WIB.
- **Free plan.** Per month: 1,000,000 events, 5,000 web recordings, 2,500 mobile
  recordings and 100,000 exceptions. Events are kept for 1 year, recordings for
  30 days. Support is community only. At a limit PostHog stops taking that kind
  of data, and owners are emailed at 80% and 100%. Usage was far below every
  limit on 7 December 2026. Check <https://posthog.com/pricing> for current
  figures.
- **Access.** Organization settings, Members, Invite. Before an owner leaves,
  make the next maintainer an owner too. Keep at least two owners with
  two-factor authentication, and an owner address that somebody reads.
- The data describes what real users did. Do not share it, or links to
  recordings, outside the team.
- **Two kinds of key.** The project key (`phc_…`) is public and ships in the
  app. A personal API key (`phx_…`) belongs to one person and must never be
  committed or shipped. CI uploads source maps and debug symbols with one, the
  repository secret `POSTHOG_CLI_API_KEY`. When its owner loses access, replace
  it with a key of the next maintainer (error tracking, write). A failed upload
  only prints a warning, so nothing turns red.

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

Four GitHub **environment secrets** in this repository, set in both the
`staging` and the `production` environment:

| Secret | Value |
|---|---|
| `ENABLE_POSTHOG` | `true` |
| `POSTHOG_API_KEY` | the project key (`phc_…`) |
| `POSTHOG_HOST` | `https://us.i.posthog.com` |
| `POSTHOG_ENVIRONMENT` | `staging` or `production`, the same as the GitHub environment |

CI checks them and writes them into `.env`: `scripts/prepare_web_env.py` for web
deploys and the production Android build, `scripts/append_posthog_env.py` for
the CI and staging APKs. A wrong value fails the build. With `ENABLE_POSTHOG`
not `true`, web and production builds leave analytics out, but the CI and
staging APK jobs fail until their script is changed too. Locally it stays off
(see `.env.example` and `docs/DASHBOARD_DEPLOYMENT.md`).

Staging and production share one PostHog project, so every insight is filtered
by `environment`. On the web, automatic capture of clicks and page views is off
in the client. Load time is the only automatic measurement, besides the screen
recording and the heatmaps described below.

## Screen recording (Android, iOS and web)

The mobile apps record the screen, and so does the web (below), so the team can
open the session of a user who got stuck and see what went wrong. The recording
is masked: `maskAllTexts` and `maskAllImages` are on, so every text, icon and image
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

Working with the recordings:

- They are under **Session replay** in PostHog and are deleted after 30 days.
- The project setting for console log capture is on. The client option
  `enable_recording_console_log: false` is what keeps the console out, so do not
  remove it.
- Recording was switched on only after the masks were checked in what is really
  sent (decoded web frames, and an Android emulator session). Do the same check
  before releasing a change to the recording setup. posthog-js is loaded from
  PostHog without a pinned version, so it can change between releases.
- Safari recordings are blank without the `preserveDrawingBuffer` patch in
  `web/index.html`. The patch has not been confirmed on a real iPhone. A
  `--wasm` build would probably bypass it (not verified).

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

### Looking at the heatmaps: use the toolbar

The toolbar is the recommended way. It draws the heatmap over the running app,
and you move from screen to screen as usual. PostHog's own Heatmaps page is more
work for this app: each screen has to be saved first, one at a time, from a
browser window stretched to show the whole page.

1. In PostHog open **Toolbar**. Three authorized URLs are enough, one per place
   the app runs:
   - `http://localhost:7359` for a local build (serve it on that port, with
     analytics switched on in the local `.env`);
   - `https://pilah-web-staging.fly.dev/` for staging;
   - `https://pilah.live/` for production.
2. Launch the toolbar on the one you want.
3. In the app, sign in with an account that may be recorded (pengurus or
   nasabah) and switch "Analitik penggunaan" on. The toolbar only opens where
   analytics is running, because that is when the library is loaded. Allow
   `posthog.com` in any ad or tracker blocker, including one built into the
   browser; with the library blocked the switch stays off.

Production also answers on `www.pilah.live`, and clicks made there are filed
under that address (most sessions on 4 December 2026 were). PostHog documents
that a `*` in the heatmap's URL combines addresses, for example
`https://*pilah.live/#/dashboard`; this was not tried here.

### If the Free plan limit shows up

PostHog documents that on Free, heatmaps in the toolbar need pay-as-you-go and
only 3 pages are collected. The team had not run into either by 7 December 2026.
If it happens:

- Choose what is collected under Settings, Heatmaps, *Heatmap capture URLs*.
  This is a different list from the toolbar's authorized URLs. With nothing
  listed, PostHog takes the pages of the 3 oldest saved heatmaps, which here are
  `localhost` ones. A `*` is allowed, so `https://pilah.live/*` may cover a whole
  site (not tried).
- Count clicks with SQL (SQL editor). This is per screen on production, with
  both addresses merged. The `heatmaps` table has no `environment` or `peran`;
  the address is what tells production from staging.

  ```sql
  select replaceRegexpOne(replaceRegexpOne(current_url,
           '^https://(www[.])?pilah[.]live', ''), '[?]surface=', ' > ') as screen,
         countIf(type = 'click') as clicks,
         uniq(session_id) as sessions
  from heatmaps
  where match(current_url, '^https://(www[.])?pilah[.]live/')
    and timestamp >= now() - interval 7 day
  group by screen
  order by clicks desc
  ```

### What the app does for the toolbar

The launch link looks like `/#__posthog=...`. `web/index.html` moves that state
out of the address before the router can read it as a route, and the web client
hands it to `posthog.loadToolbar`, but only when it is a toolbar login (`action:
ph_authorize`) with this project's token, as posthog-js itself asks of a link it
reads; anything else in the address is ignored.

**Authenticate.** The toolbar signs in to PostHog by leaving the app and coming
back with `__posthog_toolbar=code:...` in the address, which it reads only as it
starts. By then the app has rewritten the address, so `web/index.html` keeps the
code aside and `PosthogWebHeatmap.restoreToolbarLogin` puts it back until the
toolbar has read it. Without that the toolbar asks to authenticate forever. It
does nothing unless this browser started the login (`_postHogToolbarPKCE`).

**Save to PostHog** (only needed for the Heatmaps page). The toolbar saves a
picture of the page by copying the page at several widths, and it only copies canvases it finds in the normal page.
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
one PostHog project) and `platform` (`web`, `android` or `ios`). Web events add
`kelas_layar` (`ponsel`, `tablet` or `desktop`, from the screen width); the
mobile apps send no screen class, so a breakdown by it leaves them out. Filter
by `environment` in every insight. Other values in the project (`spike-…`,
`uji-…`, `local-…`, `contoh-…` and the like) are left over from tests.

PostHog also receives the IP address with each event and derives an approximate
location from it (IP anonymisation is off in the project and the GeoIP
transformation is on), as well as the device and browser. The consent dialog
says so.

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

## Pengurus events

Besides `app_dibuka` and `$screen`. Events of a form or flow carry `alur_id`, a
random id for one attempt, which ties its steps together.

| Event | Properties | Sent when |
|---|---|---|
| `setoran_dimulai` | | a new setoran is started |
| `setoran_nasabah_dipilih` | `durasi_langkah_detik` | the nasabah is chosen |
| `setoran_item_diisi` | `item_ke` | one more item row is filled |
| `setoran_simpan_ditekan` | `jumlah_item`, `percobaan_ke`, `durasi_langkah_detik` | Simpan is pressed |
| `setoran_disimpan` | `jumlah_item`, `jumlah_jenis_berbeda`, `berat_total_kg`, `durasi_detik`, `percobaan_ke` | the setoran is saved |
| `setoran_aksi_sesudah_simpan` | `aksi`: `kirim_wa` (with `berhasil`, `template_wa_dipakai`), `selesai` | what is done on the success panel |
| `setoran_dibatalkan` | `langkah_terakhir`: `nasabah`, `item`, `siap_simpan`; `durasi_detik` | the form is left unsaved |
| `setoran_ubah_dimulai` | | a correction is started |
| `setoran_diubah` | `jumlah_item`, `bidang_diubah`, `durasi_detik`, `jumlah_item_ditambah`, `jumlah_item_dihapus`, `jumlah_item_diubah_jenis`, `jumlah_item_diubah_berat`, `jeda_sejak_dibuat_hari_kelas`: `hari_ini`, `1_7_hari`, `lebih_7_hari` | the correction is saved |
| `setoran_ubah_dibatalkan` | `durasi_detik` | the correction is left unsaved |
| `validasi_gagal` | `tugas`: `setoran`, `tambah_nasabah`, `jadwal`; `masalah` or `bidang`; `jumlah_masalah` | the form refuses what was filled in |
| `nasabah_tambah_dimulai` | `sumber`: `halaman_nasabah`, `dashboard` | the add-nasabah form is opened |
| `nasabah_ditambah`, `nasabah_tambah_dibatalkan` | `durasi_detik`, `percobaan_ke` | it is saved, or left |
| `nasabah_pengajuan_diproses` | `keputusan`: `setuju`, `tolak`; `durasi_sejak_dibuka_detik` | an application is decided |
| `harga_form_dibuka` | `mode`: `baru`, `ubah` | the price form is opened |
| `harga_disimpan` | `mode`, `harga_berubah`, `kategori`, `durasi_detik`, `percobaan_ke` | a price is saved |
| `harga_dibatalkan` | `durasi_detik`, `percobaan_ke` | the price form is left |
| `harga_status_diubah` | `aksi`: `aktifkan`, `nonaktifkan` | a waste type is switched on or off |
| `harga_riwayat_dibuka` | | the price history is opened |
| `jadwal_form_dibuka` | `mode`: `baru`, `ubah` | the jadwal form is opened |
| `jadwal_dibuat`, `jadwal_diubah` | `jenis`, `cakupan`: `semua`, `terpilih`; `jeda_hari_kelas`, `lama_kegiatan_kelas`, `durasi_detik`, `percobaan_ke` | a jadwal is saved |
| `jadwal_dibatalkan` | `durasi_detik`, `percobaan_ke` | the jadwal form is left |
| `jadwal_status_diubah` | `aksi` (`terbitkan`, `selesaikan`, `batalkan`), `status_sebelumnya` | its status changes |
| `riwayat_filter_diubah` | `jenis_filter`: `periode`, `tipe`, `reset`; `nilai_kelas` | a Riwayat filter changes |
| `riwayat_detail_dibuka` | `jenis_aktivitas`: `setoran`, `pencairan` | an entry is opened |
| `riwayat_diekspor` | `format=xlsx`, `berhasil` | Riwayat is exported |
| `dashboard_dimuat` | `durasi_muat_detik`, `jumlah_bagian_gagal` | the dashboard has loaded |
| `dashboard_aksi_cepat_ditekan` | `aksi`: `transaksi_baru`, `tambah_nasabah` | a shortcut is pressed |
| `dashboard_periode_diubah` | `periode`: `hari_ini`, `7_hari`, `30_hari`, `kustom` (with `lama_kustom_hari_kelas`) | the report range changes |
| `profil_pengaturan_disimpan` | `bidang_diubah` | settings are saved (field names only) |
| `undangan_tautan_disalin`, `pengurus_utama_dialihkan`, `pengurus_dikeluarkan` | `berhasil` | team management |

## Search events (both roles)

`area` says which search box: `nasabah`, `pemilih_nasabah` (inside a setoran),
`riwayat`, `harga`, or `cari_bank` (nasabah). Text shorter than 2 characters is
not counted, and the text itself is never sent.

| Event | Properties |
|---|---|
| `pencarian_dimulai` | |
| `pencarian_hasil` | `jumlah_hasil_kelas`: `0`, `1_5`, `6_20`, `lebih_20`; `panjang_kueri_kelas`; `percobaan_ke`; `filter` |
| `pencarian_dipilih` | `posisi_hasil_kelas`: `1`, `2_3`, `4_10`, `lebih_10`; `percobaan_ke`; `durasi_detik` |
| `pencarian_ditinggalkan` | `percobaan_ke`, `hasil_terakhir_kelas`, `durasi_detik` |

All of them carry `alur_id` and `area`.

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

## Errors

Errors go to PostHog **Error tracking**, under the same consent as events. The
code is in `lib/core/errors/`.

- Reported: errors nobody caught, and server answers from 500 to 599. Not
  reported: refused input, a 404 the screen explains, a phone with no signal.
- The message is replaced by the error's type (a failed call becomes
  `ServerError 500`), because a message can hold a name or an amount. An error
  carries what is known of `layar`, `alur` (core flows), `jalur_api` (ids
  replaced by `:id`), `http_status` and `id_permintaan`. The last one is the
  `X-Request-Id` to search for in the backend log.
- Readable stack traces depend on uploads in CI: web source maps
  (`deploy-web.yml`, which also keeps the maps out of the deployed files) and
  Android debug symbols (`cd-staging.yml`, `cd-production.yml`).
- Crashes in native Android or iOS code are **not** captured, because they would
  skip the message cleaning. Keep the project's exception autocapture off; the
  web client also sets `capture_exceptions: false`.
- **No error alert is set up.** Somebody has to open Error tracking and filter
  by `environment`.

## Dashboards

The tile titles and notes are in Indonesian.

| Dashboard | Saved filters |
|---|---|
| [Pengalaman Pengurus](https://us.posthog.com/project/693641/dashboard/2298677) | `environment = production`, `peran = pengelola`, last 24 hours |
| [Pengalaman Nasabah](https://us.posthog.com/project/693641/dashboard/2446163) | `environment = production`, `peran = nasabah`, last 14 days |

**Set the date range before reading.** With a short range, quiet days show empty
tiles.

Both start with headline numbers (active users, flows completed, completion and
time per feature), then have one section per feature:

- **Pengurus:** setoran, setoran corrections, harga, nasabah, riwayat, search,
  input errors, feature use, one row per flow with a link to its recording,
  returning users, jadwal, and tiles waiting for more data.
- **Nasabah:** Beranda, Tabungan and riwayat, PDF report, jadwal, bank search,
  price comparison, "Bank sampah saya", profile editing, notifications, lists,
  screens, devices and load time, one row per session, returning users.

Things that mislead:

- **12 SQL tiles on the pengurus dashboard ignore the saved filters.** They are
  fixed to `production` and the last 30 days, so they stay put when you change
  the date or the environment: Alur diselesaikan, Tingkat Alur Selesai, Tingkat
  selesai per fitur, Dari buka aplikasi sampai menyelesaikan tugas, Setoran
  dibatalkan, Berapa lama mengatur harga, Form harga ditutup tanpa simpan, Form
  nasabah ditutup, Berapa lama menambah nasabah, Waktu penyimpanan setoran,
  Riwayat dipakai untuk apa, and Satu baris per alur.
- **Team members trying production are counted.** Most nasabah trend and funnel
  tiles leave out the "Internal / Test users" cohort, but nobody is marked as
  one, and the other tiles do not filter on it at all.
- A new tile needs the `peran` filter. A new SQL tile needs `{filters}` to
  follow the date and environment.

### Reading them

The aim is to see at which step people stop, how long tasks take, and whether
they keep coming back.

- With a handful of users, percentages are not statistics. Use them to choose
  which recordings to watch.
- **Setoran funnel**, counted per attempt (`alur_id`): `setoran_dimulai`,
  `setoran_nasabah_dipilih`, `setoran_item_diisi` with `item_ke = 1`,
  `setoran_disimpan`. `setoran_simpan_ditekan` is left out on purpose, being
  almost the same number as the saved ones; compare the two, with
  `validasi_gagal`, to find refused saves. Later items are optional, so they are
  not steps.
- **Corrections** are the measure for fixing wrong input: `setoran_diubah`
  against `setoran_disimpan`. A correction on the same day suggests a typo, one
  days later was probably found when reconciling. `setoran_ubah_dibatalkan` is
  where people give up.
- **Search:** success is picked over started, effort is `percobaan_ke` at the
  pick, and "easy" is picked within 1 or 2 tries in under 10 seconds. No results
  followed by leaving means the data is missing or the matching too strict.
- **Abandoned forms:** `percobaan_ke = 0` means left without trying to save. The
  tiles read under 3 seconds as opened by mistake and over 30 as giving up.
- **Jadwal life cycle** (`jadwal_dibuat`, then `terbitkan`, then `selesaikan`)
  compares totals. No jadwal id is sent, so one jadwal cannot be followed.
- **Time on a screen** includes time in the background. Compare screens with
  each other, do not quote the seconds.
- **One user:** Persons, search the backend user id, then their events and
  recordings. Events arrive about a minute after the action.
- In a test session, also note start and end times on paper. Nothing is recorded
  before consent, and what was not sent cannot be recovered.

### Not measured or not built

- No usage events for making payouts and payout drafts, pengumuman, login,
  registration and onboarding (apart from applying to a bank), or the "Bandingkan
  bank" page. An empty chart there means unmeasured, not unused.
- No usage alerts, for example on a drop in saved setoran. Whether the Free plan
  allows them was not checked.
- Session length. Own events for going to the background were tried and
  removed: closing a web tab, or Android killing the app, sends nothing, so the
  lengths came out too high. If needed, derive it from PostHog's sessions (30
  minutes without events ends one).
- The SDK's lifecycle events (installed, updated, opened, backgrounded) are off.
  The SDK starts only after consent, so "installed" would be wrong.
- No surveys.
