import 'dart:async';

import 'package:pilah_mobile/features/bank_sampah_approval/presentation/widgets/bank_membership_panel.dart';
import 'package:pilah_mobile/features/bank_sampah_approval/analytics/bank_saya_analytics.dart';
import 'package:pilah_mobile/core/analytics/heatmap/heatmap_surface.dart';
import 'package:pilah_mobile/core/privacy/replay_privacy.dart';
import 'package:pilah_mobile/features/analytics/presentation/providers/analytics_client_provider.dart';
import 'package:pilah_mobile/features/jadwal/analytics/jadwal_analytics.dart';
import 'package:pilah_mobile/design/constants/font_size.dart';
import 'package:pilah_mobile/design/layout/dialog_surface.dart';
import 'package:pilah_mobile/design/layout/adaptive_surface.dart';
import 'package:clock/clock.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:pilah_mobile/design/constants/spacing.dart';
import 'package:pilah_mobile/design/layout/app_page_header.dart';
import 'package:pilah_mobile/design/layout/content_frame.dart';
import 'package:pilah_mobile/design/widgets/app_date_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pilah_mobile/features/main/presentation/widgets/web_content_surface.dart';
import 'package:pilah_mobile/core/bases/widgets/app_confirm_dialog.dart';
import 'package:pilah_mobile/core/bases/widgets/bottom_sheet_header.dart';
import 'package:pilah_mobile/design/constants/radius.dart';
import 'package:pilah_mobile/design/widgets/app_button.dart';
import 'package:pilah_mobile/design/constants/colors.dart';
import 'package:pilah_mobile/design/layout/layout_breakpoint.dart';
import 'package:pilah_mobile/design/layout/master_detail_layout.dart';
import 'package:pilah_mobile/design/constants/form_style.dart';
import 'package:pilah_mobile/design/widgets/app_field_label.dart';
import 'package:pilah_mobile/design/widgets/nasabah_page_app_bar.dart';
import 'package:pilah_mobile/features/jadwal/domain/entities/jadwal_entity.dart';
import 'package:pilah_mobile/features/jadwal/domain/entities/jadwal_status.dart';
import 'package:pilah_mobile/features/jadwal/presentation/providers/jadwal_provider.dart';
import 'package:pilah_mobile/features/jadwal/presentation/states/jadwal_state.dart';
import 'package:pilah_mobile/features/jadwal/presentation/widgets/jadwal_calendar.dart';
import 'package:pilah_mobile/features/jadwal/presentation/widgets/jadwal_upcoming_months.dart';
import 'package:pilah_mobile/design/widgets/app_tap_target.dart';
import 'package:pilah_mobile/core/bases/widgets/app_notification.dart';
import 'package:pilah_mobile/design/constants/font_weight.dart';

const _createScheduleLabel = 'Buat Jadwal';

class JadwalPage extends ConsumerStatefulWidget {
  static const route = '/jadwal';
  final bool customerMode;
  final DateTime? initialDate;

  /// The bank whose schedules this page reads, for a nasabah who may belong to
  /// several (PIL-235). The route resolves it from the active-bank scope; the
  /// pengurus side has one bank and passes none.
  final String? membershipId;

  const JadwalPage({
    super.key,
    this.customerMode = false,
    this.initialDate,
    this.membershipId,
  });

  @override
  ConsumerState<JadwalPage> createState() => _JadwalPageState();
}

class _JadwalPageState extends ConsumerState<JadwalPage> {
  late DateTime _selectedDate;
  bool _isMonthExpanded = false;
  late final ScrollController _scrollController;
  DateTime? _markerMonth;

  /// Apakah panel form sedang terbuka di samping agenda. Hanya dipakai pada
  /// expanded; di bawah itu form dibuka sebagai bottom sheet, lihat [_openForm].
  bool _panelOpen = false;
  JadwalEntity? _panelInitial;

  /// Agenda Pengurus di jendela expanded memuat dari tanggal terpilih sampai
  /// akhir bulan; selain itu satu hari saja.
  late bool _rangeMode;

  bool _wantsRange(LayoutBreakpoint breakpoint) =>
      !widget.customerMode && breakpoint == LayoutBreakpoint.expanded;

  /// Memuat agenda untuk [date] sesuai [_rangeMode]. Tanpa rentang, argumen
  /// `dateTo` tidak dikirim sama sekali.
  Future<void> _loadAgenda(DateTime date, {bool silent = false}) {
    final cubit = ref.read(jadwalProvider.notifier);
    final end = _rangeMode ? DateTime(date.year, date.month + 1, 0) : null;
    if (end == null) {
      return silent
          ? cubit.loadJadwal(silent: true, date: date)
          : cubit.loadJadwal(date: date);
    }
    return silent
        ? cubit.loadJadwal(silent: true, date: date, dateTo: end)
        : cubit.loadJadwal(date: date, dateTo: end);
  }

  /// Whether this page has asked for its own schedules yet.
  ///
  /// The provider is global and outlives the screen, so a page built for
  /// another bank, or for another account, would otherwise paint whatever the
  /// previous one left in it for the frame before its first load.
  var _askedForOwn = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateUtils.dateOnly(widget.initialDate ?? DateTime.now());
    // Before the first load below, and unconditionally: a page opened without
    // a bank must clear whichever one the previous session left behind.
    ref.read(jadwalProvider.notifier).useMembership(widget.membershipId);
    _scrollController = ScrollController()..addListener(_loadNextPageNearEnd);
    // Belum boleh berlangganan MediaQuery di sini; lebar dibaca tanpa
    // dependensi dan didChangeDependencies menjaga perubahannya.
    final width =
        context.getInheritedWidgetOfExactType<MediaQuery>()?.data.size.width;
    _rangeMode = _wantsRange(LayoutBreakpoint.fromWidth(width ?? 0));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _askedForOwn = true);
      final agenda = _loadAgenda(_selectedDate);
      final upcoming = ref.read(jadwalProvider.notifier).loadUpcomingDates();
      unawaited(_noteDayViewed(Future.wait([agenda, upcoming]), _selectedDate,
          ScheduleDayReach.opened));
      _loadCalendarDatesFor(_selectedDate);
    });
  }

  /// Menutup panel ketika jendela berhenti menjadi expanded.
  ///
  /// [_openForm] memilih wadah sekali, saat dibuka, tetapi lebar jendela dapat
  /// berubah setelah itu — dan tanpa ini panel yang sudah terbuka justru
  /// berakhir di lebar yang [_openForm] sengaja hindari. Pada medium
  /// [MasterDetailLayout] tetap merender detail, jadi form berada di panel 2/5
  /// yang sekitar 320 piksel. Pada compact ia melepas detail sama sekali, jadi
  /// form dibuang sementara [_panelOpen] tetap true: halaman kehilangan
  /// formnya dan tidak punya apa pun untuk ditutup.
  ///
  /// Dengan ini syarat "panel hanya ada pada expanded" berlaku terus, bukan
  /// hanya pada saat dibuka. Mengecilkan jendela mengembalikan lebar penuh ke
  /// agenda, dan menekan tombol tambah lagi memberi bottom sheet, wadah yang
  /// memang benar untuk lebar itu.
  ///
  /// `MediaQuery` dibaca sebagai dependensi, sehingga method ini ikut
  /// terpanggil setiap kali ukuran jendela berubah. Field diubah langsung
  /// tanpa `setState` karena build selalu menyusul.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_panelOpen && context.layoutBreakpoint != LayoutBreakpoint.expanded) {
      _panelOpen = false;
      _panelInitial = null;
    }
    final wantsRange = _wantsRange(context.layoutBreakpoint);
    if (wantsRange != _rangeMode) {
      _rangeMode = wantsRange;
      // Memuat mengubah state kubit, yang tidak boleh terjadi di tengah build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadAgenda(_selectedDate);
      });
    }
  }

  @override
  void didUpdateWidget(covariant JadwalPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final requestedDate = widget.initialDate ??
        (oldWidget.initialDate == null ? null : DateTime.now());
    if (requestedDate == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _selectDate(requestedDate);
    });
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_loadNextPageNearEnd)
      ..dispose();
    super.dispose();
  }

  void _loadNextPageNearEnd() {
    if (!_scrollController.hasClients ||
        _scrollController.position.extentAfter > 320) {
      return;
    }
    ref.read(jadwalProvider.notifier).loadNextPage();
  }

  Future<void> _loadCalendarDatesFor(DateTime date) {
    final month = DateTime(date.year, date.month);
    _markerMonth = month;
    final first = DateTime(date.year, date.month, 1);
    final offset = first.weekday - DateTime.monday;
    final firstVisible = first.subtract(Duration(days: offset));
    final daysInMonth = DateTime(date.year, date.month + 1, 0).day;
    final weekCount = (offset + daysInMonth + 6) ~/ 7;
    final lastVisible = firstVisible.add(Duration(days: weekCount * 7 - 1));
    return ref.read(jadwalProvider.notifier).loadCalendarDates(
          startDate: firstVisible,
          endDate: lastVisible,
        );
  }

  Future<void> _refreshAgenda() async {
    await Future.wait([
      _loadAgenda(_selectedDate, silent: true),
      _loadCalendarDatesFor(_selectedDate),
    ]);
  }

  /// Notes the day a nasabah got to see, once its schedules are in. A day left
  /// before they arrived was not looked at.
  Future<void> _noteDayViewed(
      Future<void> loading, DateTime date, ScheduleDayReach reach) async {
    if (!widget.customerMode) return;
    await loading;
    if (!mounted || !DateUtils.isSameDay(date, _selectedDate)) return;
    final loaded = ref.read(jadwalProvider);
    if (loaded is! JadwalLoaded || loaded.isLoading) return;
    scheduleDayViewed(
      ref.read(analyticsClientProvider),
      reach,
      hasSchedules: _publishedOn(loaded, date).isNotEmpty,
      hasUpcoming: reach == ScheduleDayReach.opened
          ? loaded.upcomingDates.any((day) => !DateUtils.isSameDay(day, date))
          : null,
    );
  }

  /// What a nasabah is shown for [date].
  Iterable<JadwalEntity> _publishedOn(JadwalLoaded loaded, DateTime date) =>
      loaded.items.where(
        (item) =>
            item.status == 'diterbitkan' &&
            DateUtils.isSameDay(item.mulaiPada.toLocal(), date),
      );

  void _selectDate(DateTime date, [ScheduleDayReach? reach]) {
    final selectedDate = DateUtils.dateOnly(date);
    if (DateUtils.isSameDay(selectedDate, _selectedDate)) return;
    setState(() => _selectedDate = selectedDate);
    final agenda = _loadAgenda(selectedDate);
    if (reach != null) {
      unawaited(_noteDayViewed(agenda, selectedDate, reach));
    }
    final month = DateTime(selectedDate.year, selectedDate.month);
    if (_markerMonth != month) _loadCalendarDatesFor(selectedDate);
  }

  void _navigateCalendar(int direction, {bool wholeMonth = false}) {
    if (!wholeMonth && !_isMonthExpanded) {
      _selectDate(_selectedDate.add(Duration(days: direction * 7)),
          ScheduleDayReach.week);
      return;
    }

    final firstOfMonth = DateTime(
      _selectedDate.year,
      _selectedDate.month + direction,
    );
    final lastDay = DateTime(firstOfMonth.year, firstOfMonth.month + 1, 0).day;
    final day = _selectedDate.day > lastDay ? lastDay : _selectedDate.day;
    _selectDate(DateTime(firstOfMonth.year, firstOfMonth.month, day),
        ScheduleDayReach.month);
  }

  void _openForm([JadwalEntity? initial]) {
    // Hanya expanded, bukan medium. Pada medium panel hanya mendapat dua dari
    // lima bagian lebar, sekitar 320 piksel, dan form ini berisi dropdown serta
    // dua pemilih tanggal yang tidak muat di sana. Di bawah expanded bottom
    // sheet tetap wadah yang lebih baik.
    if (context.layoutBreakpoint == LayoutBreakpoint.expanded) {
      setState(() {
        _panelOpen = true;
        _panelInitial = initial;
      });
      return;
    }

    final container = ProviderScope.containerOf(context);
    showAdaptiveSurface<void>(
      context,
      builder: (_) => UncontrolledProviderScope(
        container: container,
        child: _JadwalForm(
          initial: initial,
          initialDate: initial == null ? _selectedDate : null,
        ),
      ),
    );
  }

  void _closePanel() {
    if (!_panelOpen) return;
    setState(() {
      _panelOpen = false;
      _panelInitial = null;
    });
  }

  /// Form sebagai panel di samping agenda, atau null bila tidak ada yang
  /// sedang disunting. [MasterDetailLayout] sendiri yang mengabaikannya pada
  /// compact, sehingga telepon tetap memakai bottom sheet.
  Widget? _buildFormPanel() {
    if (!_panelOpen) return null;
    return _JadwalForm(
      key: ValueKey('jadwal-panel-${_panelInitial?.id ?? 'baru'}'),
      initial: _panelInitial,
      initialDate: _panelInitial == null ? _selectedDate : null,
      onClose: _closePanel,
    );
  }

  Future<void> _changeStatus(JadwalEntity item, JadwalAction action) async {
    final analytics = ref.read(analyticsClientProvider);
    final notifier = ref.read(jadwalProvider.notifier);
    // A change that is skipped because another is running looks like a success
    // to the caller, so it is not reported, and not tried, here.
    if (!notifier.canChangeStatus) return;
    final failure = await notifier.changeStatus(item.id, action.wireValue);
    if (failure == null) {
      jadwalStatusChanged(analytics,
          action: action.wireValue, statusBefore: item.status);
    }
    if (!mounted || failure == null) return;
    AppNotification.showError(
      context,
      title: 'Gagal',
      message: failure.displayMessage,
    );
  }

  Future<void> _confirmCancellation(JadwalEntity item) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Batalkan jadwal?',
      message: 'Jadwal yang dibatalkan tidak dapat dipulihkan.',
      confirmLabel: 'Ya, batalkan',
      cancelLabel: 'Kembali',
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    await _changeStatus(item, JadwalAction.batalkan);
  }

  Future<void> _confirmCompletion(JadwalEntity item) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: 'Tandai jadwal selesai?',
      message: 'Jadwal yang diselesaikan tidak dapat diubah.',
      confirmLabel: 'Ya, selesaikan',
      cancelLabel: 'Kembali',
      destructive: false,
    );
    if (!mounted || !confirmed) return;
    await _changeStatus(item, JadwalAction.selesaikan);
  }

  /// Layar lebar memakai kepala halaman yang sama dengan tab web
  /// lain, di dalam daftar, bukan `AppBar`.
  bool get _webHeader => context.layoutBreakpoint != LayoutBreakpoint.compact;

  /// Di jendela expanded "Buat Jadwal" ada di kepala halaman seperti tab web
  /// lain, bukan tombol mengambang; di bawahnya tombol mengambang tetap.
  bool get _createInHeader =>
      !widget.customerMode &&
      context.layoutBreakpoint == LayoutBreakpoint.expanded;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor:
          WebContentSurface.pageColor(context, phone: Colors.white),
      appBar: _webHeader
          ? null
          : NasabahPageAppBar(
              title: widget.customerMode
                  ? 'Jadwal Bank Sampah'
                  : 'Jadwal Kegiatan'),
      floatingActionButton: widget.customerMode || _createInHeader
          ? null
          : Builder(
              builder: (context) {
                final state = ref.watch(jadwalProvider);
                return FloatingActionButton(
                  heroTag: 'jadwal_page_fab',
                  tooltip: _createScheduleLabel,
                  onPressed: state is JadwalLoaded &&
                          (state.isTransitioning || state.isSaving)
                      ? null
                      : () => _openForm(),
                  backgroundColor: AppColors.greenDark,
                  child: const Icon(Icons.add, color: Colors.white),
                );
              },
            ),
      body: _buildAgendaBody(),
    );
  }

  Widget _buildAgendaBody() {
    final state = ref.watch(jadwalProvider);
    if (!_askedForOwn || state is JadwalInitial || state is JadwalLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state is JadwalLocked) {
      return _LockedMessage(
        message: state.message,
        showBanks: widget.customerMode,
      );
    }
    if (state is JadwalError) {
      return _RetryableMessage(
        message: state.message,
        buttonLabel: 'Coba Lagi',
        onPressed: () => _loadAgenda(_selectedDate),
      );
    }
    return _buildLoadedAgenda(state as JadwalLoaded);
  }

  Widget _buildLoadedAgenda(JadwalLoaded loadedState) {
    final visibleItems = widget.customerMode
        ? _publishedOn(loadedState, _selectedDate)
        : loadedState.items;
    final items = List<JadwalEntity>.of(visibleItems)
      ..sort((a, b) => a.mulaiPada.compareTo(b.mulaiPada));
    return RefreshIndicator(
      onRefresh: _refreshAgenda,
      child: widget.customerMode
          ? ContentFrame(child: _buildCustomerAgenda(items, loadedState))
          : MasterDetailLayout(
              masterScrolls: true,
              master: _buildPengurusAgenda(items, loadedState),
              detail: _buildFormPanel(),
            ),
    );
  }

  Widget _buildCustomerAgenda(
    List<JadwalEntity> items,
    JadwalLoaded loadedState,
  ) =>
      LayoutBuilder(builder: (context, constraints) {
        final sideBySide =
            _webHeader && constraints.maxWidth >= _sideBySideMinWidth;
        final sideInset = ContentFrame.insetOf(context) +
            EdgeInsets.symmetric(
              horizontal: _webHeader ? AppSpacing.webGutter : AppSpacing.lg,
            );
        final calendar = _agendaCalendar(loadedState, sideBySide: sideBySide);
        final agenda = _customerAgendaChildren(items, loadedState);
        final header = _agendaHeader(loadedState);
        return sideBySide
            ? _sideBySideAgenda(
                sideInset: sideInset,
                header: header,
                calendar: calendar,
                agenda: agenda,
                loadedState: loadedState)
            : _stackedAgenda(
                sideInset: sideInset,
                header: header,
                calendar: calendar,
                agenda: agenda);
      });

  List<Widget> _customerAgendaChildren(
    List<JadwalEntity> items,
    JadwalLoaded loadedState,
  ) =>
      [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                formatJadwalDayHeading(_selectedDate),
                style: const TextStyle(
                  color: AppColors.black,
                  fontSize: AppFontSize.xl,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
            ),
            if (!loadedState.isLoading)
              Text(
                '${loadedState.totalCount} jadwal',
                style: const TextStyle(
                  color: AppColors.grey100,
                  fontSize: AppFontSize.sm,
                  fontWeight: AppFontWeight.medium,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (loadedState.isLoading && items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (items.isEmpty)
          _EmptyScheduleDay(
            date: _selectedDate,
            dateHint: 'Tanggal dengan jadwal ditandai titik.',
            onRefresh: () => _loadAgenda(_selectedDate),
          )
        else
          ...items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ScheduleCard(
                item: item,
                onTap: () => context.go(Uri(
                  path: '${JadwalPage.route}/${Uri.encodeComponent(item.id)}',
                  queryParameters: {
                    'date': '${_selectedDate.year}-'
                        '${_selectedDate.month.toString().padLeft(2, '0')}-'
                        '${_selectedDate.day.toString().padLeft(2, '0')}',
                    // The detail answers for one bank, so the link says which
                    // one rather than making it resolve the question again.
                    if (widget.membershipId != null)
                      'keanggotaan_id': widget.membershipId!,
                  },
                ).toString()),
                onCancel: null,
                onPublish: null,
                onComplete: null,
                readOnly: true,
              ),
            ),
          ),
        if (!loadedState.isLoading && loadedState.hasMore)
          _buildLoadMoreFooter(loadedState),
      ];

  Widget _buildPengurusAgenda(
    List<JadwalEntity> items,
    JadwalLoaded loadedState,
  ) {
    final dayItems = _rangeMode
        ? items
        : items
            .where(
              (item) =>
                  DateUtils.isSameDay(item.mulaiPada.toLocal(), _selectedDate),
            )
            .toList();

    // Lebar daftar, bukan jendela: dengan panel form terbuka daftar tinggal
    // sebagian lebar dan kembali bertumpuk.
    return LayoutBuilder(
      builder: (context, constraints) {
        final sideBySide =
            _webHeader && constraints.maxWidth >= _sideBySideMinWidth;
        // Batas lebar konten sebagai jarak samping (nol bila panel terbuka),
        // supaya area gulir selebar badan dan scrollbarnya di tepi jendela.
        final gutter = _webHeader ? AppSpacing.webGutter : 16.0;
        final sideInset = EdgeInsets.symmetric(horizontal: gutter) +
            ContentFrame.insetOf(context);
        final calendar = _agendaCalendar(loadedState, sideBySide: sideBySide);
        final agenda = _pengurusAgendaChildren(dayItems, loadedState);
        final header = _agendaHeader(loadedState);
        return sideBySide
            ? _sideBySideAgenda(
                sideInset: sideInset,
                header: header,
                calendar: calendar,
                agenda: agenda,
                loadedState: loadedState,
              )
            : _stackedAgenda(
                sideInset: sideInset,
                header: header,
                calendar: calendar,
                agenda: agenda,
              );
      },
    );
  }

  JadwalCalendar _agendaCalendar(
    JadwalLoaded loadedState, {
    required bool sideBySide,
  }) =>
      JadwalCalendar(
        selectedDate: _selectedDate,
        scheduledDates: loadedState.scheduledDates,
        isMonthExpanded: sideBySide || _isMonthExpanded,
        showToggle: !sideBySide,
        onSelectDate: (date) => _selectDate(date, ScheduleDayReach.tapped),
        onNavigate: (direction) =>
            _navigateCalendar(direction, wholeMonth: sideBySide),
        onToggleMonth: _toggleMonth,
      );

  void _toggleMonth() {
    setState(() => _isMonthExpanded = !_isMonthExpanded);
    if (widget.customerMode) {
      scheduleCalendarViewChanged(ref.read(analyticsClientProvider),
          month: _isMonthExpanded);
    }
  }

  List<Widget> _agendaHeader(JadwalLoaded loadedState) => [
        AppPageHeader(
          title: widget.customerMode ? 'Jadwal Bank Sampah' : 'Jadwal Kegiatan',
          actions: [
            if (_createInHeader)
              AppButton(
                label: _createScheduleLabel,
                icon: Icons.add,
                expand: false,
                onPressed: loadedState.isTransitioning || loadedState.isSaving
                    ? null
                    : _openForm,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
      ];

  /// Kalender dan "Berikutnya" diam di kiri; hanya agenda yang bergulir, jadi
  /// kolom kiri tidak kosong saat agenda panjang.
  Widget _sideBySideAgenda({
    required EdgeInsets sideInset,
    required List<Widget> header,
    required JadwalCalendar calendar,
    required List<Widget> agenda,
    required JadwalLoaded loadedState,
  }) =>
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.webTop),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: sideInset.left),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: header,
              ),
            ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: sideInset.left),
                  SizedBox(
                    width: _sideCalendarWidth,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          calendar,
                          const SizedBox(height: AppSpacing.lg),
                          JadwalUpcomingMonths(
                            upcomingDates: loadedState.upcomingDates,
                            today: clock.now(),
                            selectedDate: _selectedDate,
                            onSelect: _selectDate,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xl),
                  Expanded(
                    child: ListView(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(
                        right: sideInset.right,
                        bottom: 24,
                      ),
                      children: agenda,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  /// Kalender di atas agenda, satu kolom yang bergulir bersama.
  Widget _stackedAgenda({
    required EdgeInsets sideInset,
    required List<Widget> header,
    required JadwalCalendar calendar,
    required List<Widget> agenda,
  }) =>
      ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          sideInset.left,
          _webHeader ? AppSpacing.webTop : 16,
          sideInset.right,
          104,
        ),
        children: [
          if (_webHeader) ...header,
          calendar,
          const SizedBox(height: 24),
          ...agenda,
        ],
      );

  /// Daftar lebar daftar jadwal yang cukup untuk kalender di samping agenda.
  static const _sideBySideMinWidth = 900.0;
  static const _sideCalendarWidth = 400.0;

  /// Judul hari, kartu jadwal (atau keadaan kosong), dan pemuat berikutnya.
  ///
  /// Satu hari: [items] sudah hanya hari terpilih. Rentang: [items] adalah sisa
  /// bulan; tiap hari berjadwal mendapat judul sendiri, dan hari terpilih
  /// selalu tampil, kosong atau tidak, sebagai titik awal.
  List<Widget> _pengurusAgendaChildren(
    List<JadwalEntity> items,
    JadwalLoaded loadedState,
  ) {
    final byDay = <DateTime, List<JadwalEntity>>{};
    for (final item in items) {
      byDay
          .putIfAbsent(DateUtils.dateOnly(item.mulaiPada.toLocal()), () => [])
          .add(item);
    }
    final days = (_rangeMode ? {_selectedDate, ...byDay.keys} : {_selectedDate})
        .toList()
      ..sort();
    return [
      for (var i = 0; i < days.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        ..._dayAgenda(
          days[i],
          byDay[days[i]] ?? const [],
          // Satu hari memakai jumlah dari server; rentang menghitung per hari.
          _rangeMode
              ? (byDay[days[i]] ?? const []).length
              : loadedState.totalCount,
          loadedState,
        ),
      ],
      if (!loadedState.isLoading && loadedState.hasMore)
        _buildLoadMoreFooter(loadedState),
    ];
  }

  List<Widget> _dayAgenda(
    DateTime day,
    List<JadwalEntity> dayItems,
    int count,
    JadwalLoaded loadedState,
  ) {
    final isTransitioning = loadedState.isTransitioning;
    final isLifecycleActionDisabled = isTransitioning || loadedState.isSaving;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              formatJadwalDayHeading(day),
              style: const TextStyle(
                color: AppColors.black,
                fontSize: AppFontSize.xl,
                fontWeight: AppFontWeight.bold,
              ),
            ),
          ),
          Text(
            '$count jadwal',
            style: const TextStyle(
              color: AppColors.grey100,
              fontSize: AppFontSize.sm,
              fontWeight: AppFontWeight.medium,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (dayItems.isEmpty)
        _EmptyScheduleDay(
          date: day,
          dateHint: 'Jadwal di tanggal lain ditandai dengan titik.',
          onCreate: _openForm,
          onRefresh: () => _loadAgenda(_selectedDate),
        )
      else
        ...dayItems.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _ScheduleCard(
              item: item,
              onTap: isTransitioning ? null : () => _openForm(item),
              onCancel: isLifecycleActionDisabled
                  ? null
                  : () => _confirmCancellation(item),
              onPublish: isLifecycleActionDisabled
                  ? null
                  : () => _changeStatus(item, JadwalAction.terbitkan),
              onComplete: isLifecycleActionDisabled
                  ? null
                  : () => _confirmCompletion(item),
            ),
          ),
        ),
    ];
  }

  Widget _buildLoadMoreFooter(JadwalLoaded loadedState) {
    if (loadedState.loadingMoreError != null) {
      return Center(
        child: TextButton.icon(
          onPressed: ref.read(jadwalProvider.notifier).loadNextPage,
          icon: const Icon(Icons.refresh),
          label: const Text('Coba muat lagi'),
        ),
      );
    }
    if (loadedState.isLoadingMore) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    return const SizedBox(height: 1);
  }
}

/// The bank is not the caller's to read, so there is nothing to reload.
///
/// A nasabah is pointed at "Bank sampah saya", which is where they can switch
/// to a bank that is theirs. A pengurus has one bank and nowhere else to go,
/// so they get the reason alone.
class _LockedMessage extends StatelessWidget {
  const _LockedMessage({required this.message, required this.showBanks});

  final String message;
  final bool showBanks;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              if (showBanks)
                AppButton(
                  label: 'Bank sampah saya',
                  variant: AppButtonVariant.text,
                  icon: Icons.fact_check_outlined,
                  onPressed: () => showBankMembershipPanel(context,
                      from: MyBanksEntryPoint.schedule),
                ),
            ],
          ),
        ),
      );
}

class _RetryableMessage extends StatelessWidget {
  final String message;
  final String buttonLabel;
  final VoidCallback onPressed;

  const _RetryableMessage({
    required this.message,
    required this.buttonLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            TextButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.refresh),
              label: Text(buttonLabel),
            ),
          ],
        ),
      );
}

class _EmptyScheduleDay extends StatelessWidget {
  final DateTime date;
  final String dateHint;
  final VoidCallback? onCreate;
  final VoidCallback onRefresh;

  const _EmptyScheduleDay({
    required this.date,
    required this.dateHint,
    required this.onRefresh,
    this.onCreate,
  });

  @override
  Widget build(BuildContext context) {
    final onCreate = this.onCreate;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
      decoration: BoxDecoration(
        color: AppColors.cardOffWhite,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(
            Icons.event_available_outlined,
            size: 36,
            color: AppColors.greenDark.withValues(alpha: 0.8),
          ),
          const SizedBox(height: 12),
          const FixedText('Belum ada jadwal kegiatan',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: AppFontSize.lg, fontWeight: AppFontWeight.bold)),
          const SizedBox(height: 6),
          FixedText(
              'Tidak ada jadwal pada ${formatJadwalDayHeading(date)}. $dateHint',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.grey100,
                fontSize: AppFontSize.sm,
                height: 1.4,
              )),
          if (onCreate == null)
            const SizedBox(height: 12)
          else ...[
            const SizedBox(height: 18),
            // Penuh lebar di ponsel, tetapi tidak melebar di agenda web.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: SizedBox(
                width: double.infinity,
                child: AppButton(
                  key: const Key('jadwal-empty-create'),
                  label: _createScheduleLabel,
                  icon: Icons.add,
                  onPressed: onCreate,
                ),
              ),
            ),
          ],
          TextButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Muat Ulang'),
          ),
        ],
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  final JadwalEntity item;
  final VoidCallback? onTap;
  final VoidCallback? onCancel;
  final VoidCallback? onPublish;
  final VoidCallback? onComplete;
  final bool readOnly;

  const _ScheduleCard({
    required this.item,
    required this.onTap,
    required this.onCancel,
    required this.onPublish,
    required this.onComplete,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final startsAt = item.mulaiPada.toLocal();
    final endsAt = item.selesaiPada.toLocal();
    final timeRange = DateUtils.isSameDay(startsAt, endsAt)
        ? '${_formatTime(startsAt)} – ${_formatTime(endsAt)}'
        : '${_formatDateTime(startsAt)} – ${_formatDateTime(endsAt)}';

    // Seluruh kartu satu area ketuk, termasuk baris aksi: hover dan riak
    // menutup kartu sampai sudut membulat. Tombol aksi menangkap ketukannya
    // sendiri, jadi menekannya tidak ikut membuka formulir.
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: AppColors.greenLight.withValues(alpha: 0.45),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _activityLabel(item.jenisKegiatan),
                style: const TextStyle(
                  color: AppColors.black,
                  fontSize: AppFontSize.lg,
                  fontWeight: AppFontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              _ScheduleInfoLine(
                icon: Icons.schedule_outlined,
                text: timeRange,
              ),
              const SizedBox(height: 8),
              _ScheduleInfoLine(
                icon: Icons.place_outlined,
                text: item.lokasi,
              ),
              if (item.keterangan.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                _ScheduleInfoLine(
                  icon: Icons.notes_outlined,
                  text: item.keterangan,
                ),
              ],
              const SizedBox(height: 8),
              // Status and actions share one row; on a narrow card the actions
              // wrap under the badge, right-aligned, rather than overflow.
              Row(
                children: [
                  _ScheduleStatus(status: item.status),
                  if (!readOnly && item.isOverlapping) ...[
                    const SizedBox(width: 8),
                    const Tooltip(
                      message: 'Jadwal bertumpuk di lokasi yang sama',
                      child: Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.warning,
                        size: 20,
                      ),
                    ),
                  ],
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (!readOnly)
                            for (final action in _availableActions)
                              _actionButton(action),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Aksi yang sah dari status jadwal ini.
  ///
  /// Status yang tidak dikenali build ini tidak memberi aksi apa pun, bukan
  /// aksi penuh: pengurus melihat kartunya tetapi tidak dapat mengubahnya.
  Set<JadwalAction> get _availableActions =>
      JadwalStatus.fromWire(item.status)?.availableActions ?? const {};

  Widget _actionButton(JadwalAction action) => switch (action) {
        JadwalAction.batalkan => TextButton(
            onPressed: onCancel,
            child: Text(action.label),
          ),
        JadwalAction.terbitkan => AppButton(
            label: action.label,
            expand: false,
            onPressed: onPublish,
          ),
        JadwalAction.selesaikan => AppButton(
            label: action.label,
            variant: AppButtonVariant.tonal,
            expand: false,
            onPressed: onComplete,
          ),
      };
}

class _ScheduleInfoLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _ScheduleInfoLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.grey100, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.inkSoft,
                fontSize: AppFontSize.sm,
                height: 1.35,
              ),
            ),
          ),
        ],
      );
}

class _ScheduleStatus extends StatelessWidget {
  final String status;

  const _ScheduleStatus({required this.status});

  @override
  Widget build(BuildContext context) {
    final resolved = JadwalStatus.fromWire(status);
    final (background, foreground) = switch (resolved) {
      JadwalStatus.draf => (AppColors.warningLight, AppColors.warning),
      JadwalStatus.diterbitkan => (AppColors.greenLight, AppColors.greenDark),
      JadwalStatus.dibatalkan => (AppColors.dangerLight, AppColors.danger),
      JadwalStatus.selesai => (AppColors.fill, AppColors.inkSoft),
      null => (AppColors.cardOffWhite, AppColors.inkSoft),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        resolved?.label ?? status,
        style: TextStyle(
          color: foreground,
          fontSize: AppFontSize.sm,
          fontWeight: AppFontWeight.bold,
        ),
      ),
    );
  }
}

String _activityLabel(String activity) => switch (activity) {
      'penimbangan' => 'Penimbangan Sampah',
      'pencairan' => 'Pencairan Dana',
      _ => activity,
    };

String _formatTime(DateTime value) {
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${twoDigits(value.hour)}:${twoDigits(value.minute)}';
}

class _JadwalForm extends ConsumerStatefulWidget {
  final JadwalEntity? initial;
  final DateTime? initialDate;

  /// Diisi hanya ketika form tampil sebagai panel. Panel tidak berada di atas
  /// navigator, jadi ia ditutup lewat callback, bukan dengan `Navigator.pop`.
  /// Nilainya sekaligus menjadi penanda wadah: null berarti bottom sheet.
  final VoidCallback? onClose;

  const _JadwalForm({
    super.key,
    this.initial,
    this.initialDate,
    this.onClose,
  });

  /// Apakah form sedang tampil sebagai panel, bukan sebagai bottom sheet.
  bool get isPanel => onClose != null;

  @override
  ConsumerState<_JadwalForm> createState() => _JadwalFormState();
}

class _JadwalFormState extends ConsumerState<_JadwalForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _locationController;
  late final TextEditingController _descriptionController;
  late String _activity;
  late String _audience;
  late DateTime _startsAt;
  late DateTime _endsAt;
  late final JadwalFormAnalytics _analytics;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _analytics = JadwalFormAnalytics(ref.read(analyticsClientProvider))
      ..opened(editing: initial != null);
    _locationController = TextEditingController(text: initial?.lokasi ?? '');
    _descriptionController = TextEditingController(
      text: initial?.keterangan ?? '',
    );
    _activity = initial?.jenisKegiatan ?? 'penimbangan';
    _audience = initial?.cakupanPenerima ?? 'semua_nasabah';
    _startsAt =
        initial?.mulaiPada.toLocal() ?? _defaultStartTime(widget.initialDate);
    _endsAt = initial?.selesaiPada.toLocal() ??
        _startsAt.add(const Duration(hours: 2));
  }

  DateTime _defaultStartTime(DateTime? date) {
    // coverage:ignore-start
    // Defensive: _openForm always passes the selected date for a new schedule
    // and an existing one carries its own start time.
    if (date == null) return DateTime.now().add(const Duration(days: 1));
    // coverage:ignore-end

    final selectedDate = DateUtils.dateOnly(date);
    final preferred = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      9,
    );
    final now = clock.now();
    if (!DateUtils.isSameDay(selectedDate, now) || preferred.isAfter(now)) {
      return preferred;
    }

    final nextHour = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
    ).add(const Duration(hours: 1));
    return DateUtils.isSameDay(nextHour, selectedDate)
        ? nextHour
        : now.add(const Duration(minutes: 1));
  }

  @override
  void dispose() {
    _analytics.closed();
    _locationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime({required bool start}) async {
    final current = start ? _startsAt : _endsAt;
    final currentDate = DateUtils.dateOnly(current);
    final today = DateUtils.dateOnly(DateTime.now());
    final firstDate = currentDate.isBefore(today) ? currentDate : today;
    final lastDate = today.add(const Duration(days: 730));
    final date = await showAppDatePicker(
      context: context,
      initialDate: currentDate.isAfter(lastDate) ? lastDate : currentDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null) return;
    final value = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (start) {
        final duration = _endsAt.difference(_startsAt);
        _startsAt = value;
        _endsAt = value.add(
          duration.isNegative ? const Duration(hours: 2) : duration,
        );
      } else {
        _endsAt = value;
      }
    });
  }

  Future<void> _submit() async {
    _analytics.submitTapped();
    if (!_formKey.currentState!.validate()) {
      _analytics.rejected(JadwalProblem.requiredFieldEmpty);
      return;
    }
    if (widget.initial == null && _startsAt.isBefore(DateTime.now())) {
      _analytics.rejected(JadwalProblem.startInPast);
      AppNotification.showWarning(
        context,
        title: 'Waktu tidak valid',
        message: 'Waktu mulai harus di masa depan',
      );
      return;
    }
    if (!_endsAt.isAfter(_startsAt)) {
      _analytics.rejected(JadwalProblem.endBeforeStart);
      AppNotification.showWarning(
        context,
        title: 'Waktu tidak valid',
        message: 'Waktu selesai harus setelah waktu mulai',
      );
      return;
    }
    final initial = widget.initial;
    _analytics.sending();
    final failure = await ref.read(jadwalProvider.notifier).saveJadwal(
          JadwalEntity(
            id: initial?.id ?? '',
            bankSampahId: initial?.bankSampahId ?? '',
            jenisKegiatan: _activity,
            mulaiPada: _startsAt,
            selesaiPada: _endsAt,
            lokasi: _locationController.text,
            keterangan: _descriptionController.text,
            cakupanPenerima: _audience,
            penerimaIds: initial?.penerimaIds ?? const [],
            status: initial?.status ?? 'draft',
            isOverlapping: initial?.isOverlapping ?? false,
          ),
        );
    // The schedule was saved whether or not the form is still open, so the
    // event goes out before the check that only guards what is drawn.
    if (failure == null) {
      _analytics.saved(
        editing: initial != null,
        activity: _activity,
        audience: _audience,
        startsAt: _startsAt,
        endsAt: _endsAt,
      );
    }
    if (failure != null) _analytics.sendFailed();
    if (!mounted) return;
    if (failure == null) {
      final close = widget.onClose;
      if (close != null) {
        close();
      } else {
        Navigator.of(context).pop();
      }
    } else {
      AppNotification.showError(
        context,
        title: 'Gagal',
        message: failure.displayMessage,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: DialogSurface.keyboardInset(context)),
      child: Container(
        key: const ValueKey('jadwal-form'),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BottomSheetHeader(
                  title: widget.initial == null
                      ? _createScheduleLabel
                      : 'Ubah Jadwal',
                  showDragHandle: !widget.isPanel,
                  onClose: widget.onClose,
                ),
                const SizedBox(height: 24),
                const AppFieldLabel('JENIS KEGIATAN'),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  initialValue: _activity,
                  decoration: appInputDecoration(),
                  items: const [
                    DropdownMenuItem(
                      value: 'penimbangan',
                      child: Text('Penimbangan'),
                    ),
                    DropdownMenuItem(
                      value: 'pencairan',
                      child: Text('Pencairan'),
                    ),
                  ],
                  onChanged: (value) => setState(() => _activity = value!),
                ),
                const SizedBox(height: 20),
                const AppFieldLabel('LOKASI'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _locationController,
                  decoration: appInputDecoration(hintText: 'Lokasi'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Lokasi wajib diisi'
                      : null,
                ),
                const SizedBox(height: 20),
                const AppFieldLabel('KETERANGAN'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _descriptionController,
                  decoration: appInputDecoration(hintText: 'Keterangan'),
                  maxLines: 2,
                ),
                const SizedBox(height: 20),
                _DateTimeTile(
                  key: const ValueKey('jadwal-mulai'),
                  label: 'Mulai',
                  value: _startsAt,
                  decoration: appInputDecoration(),
                  onTap: () => _pickDateTime(start: true),
                ),
                const SizedBox(height: 12),
                _DateTimeTile(
                  key: const ValueKey('jadwal-selesai'),
                  label: 'Selesai',
                  value: _endsAt,
                  decoration: appInputDecoration(),
                  onTap: () => _pickDateTime(start: false),
                ),
                const SizedBox(height: 20),
                const AppFieldLabel('CAKUPAN PENERIMA'),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  initialValue: _audience,
                  decoration: appInputDecoration(),
                  items: [
                    const DropdownMenuItem(
                      value: 'semua_nasabah',
                      child: Text('Semua nasabah'),
                    ),
                    if (widget.initial?.cakupanPenerima == 'nasabah_terpilih')
                      const DropdownMenuItem(
                        value: 'nasabah_terpilih',
                        child: Text('Nasabah terpilih'),
                      ),
                  ],
                  onChanged: (value) => setState(() => _audience = value!),
                ),
                const SizedBox(height: 24),
                Builder(
                  builder: (context) {
                    final state = ref.watch(jadwalProvider);
                    final isSaving = state is JadwalLoaded && state.isSaving;
                    return SizedBox(
                      width: double.infinity,
                      child: AppButton(
                        label: isSaving
                            ? 'Menyimpan...'
                            : widget.initial == null
                                ? 'Simpan Jadwal'
                                : 'Simpan Perubahan',
                        onPressed: isSaving ? null : _submit,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    ).heatmapLabel('form-jadwal');
  }
}

class _DateTimeTile extends StatelessWidget {
  final String label;
  final DateTime value;
  final InputDecoration decoration;
  final VoidCallback onTap;

  const _DateTimeTile({
    super.key,
    required this.label,
    required this.value,
    required this.decoration,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => AppTapTarget(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InputDecorator(
          decoration: decoration.copyWith(
            labelText: label,
            suffixIcon: const Icon(Icons.calendar_today_outlined),
          ),
          child: Text(_formatDateTime(value)),
        ),
      );
}

String _formatDateTime(DateTime value) {
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${twoDigits(value.day)}/${twoDigits(value.month)}/${value.year}, '
      '${twoDigits(value.hour)}:${twoDigits(value.minute)}';
}
