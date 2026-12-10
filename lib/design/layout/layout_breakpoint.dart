import 'package:flutter/widgets.dart';

/// Kelas lebar layar yang dipakai seluruh layout responsif PILAH.
///
/// Satu-satunya sumber kebenaran untuk pertanyaan "layar ini selebar apa".
/// Jangan memeriksa `MediaQuery...width` dengan angka ajaib di tempat lain;
/// tambahkan atau pakai blok di sini supaya batasnya tidak bercabang.
///
/// Blok mengikuti Material 3 window size class, yang juga menjadi target
/// Flutter sendiri, sehingga perilakunya sejalan dengan komponen Material
/// seperti NavigationBar dan NavigationRail.
enum LayoutBreakpoint {
  /// Telepon. Navigasi tetap memakai bottom navigation yang sudah ada.
  compact,

  /// Tablet.
  medium,

  /// Desktop.
  expanded;

  /// Batas bawah blok `medium`, dalam logical pixel.
  ///
  /// Sama dengan `NasabahStyle.maxWidth` yang sudah ada di design system:
  /// basis kode memang telah memperlakukan 600 sebagai batas lebar konten.
  static const double mediumMinWidth = 600;

  /// Batas bawah blok `expanded`, dalam logical pixel.
  static const double expandedMinWidth = 840;

  /// Lebar maksimum konten pada blok `expanded`, dalam logical pixel.
  ///
  /// PRD 6.2.1 menetapkan margin layar mobile sekitar 16 px tetapi tidak
  /// menyebutkan batas lebar konten desktop, jadi angka ini adalah usulan yang
  /// masih perlu dikonfirmasi ke PO. Dipilih 1200 agar panjang baris tetap
  /// terbaca pada monitor lebar, sejalan dengan anjuran Material 3 untuk
  /// membatasi lebar badan konten pada jendela expanded.
  static const double contentMaxWidth = 1200;

  /// Lebar maksimum kolom formulir pada blok `expanded`, dalam logical pixel.
  ///
  /// Formulir satu kolom dan daftar catatan yang dibaca per baris tidak
  /// butuh 1200: kolom isian selebar layar desktop justru sulit dipindai.
  /// 640 sedikit di atas [mediumMinWidth], jadi formulir di desktop tampil
  /// kurang lebih selebar di tablet.
  static const double formMaxWidth = 640;

  /// Lebar panel samping pada blok `expanded`, dalam logical pixel.
  ///
  /// Panel yang memegang ringkasan dan tombol aksi di samping formulir:
  /// Setoran Baru, Catat Pencairan, dan editor draft pencairan. Sedikit lebih
  /// sempit dari telepon, cukup untuk satu kolom angka dan tombol selebar
  /// panel.
  static const double sidePanelWidth = 340;

  /// Tinggi jendela minimum yang masih memuat kaki rail selengkapnya, dalam
  /// logical pixel.
  ///
  /// Hampir seluruh layout PILAH hanya bertanya soal lebar, tetapi rail web
  /// adalah satu kolom penuh: header bank, daftar menu, kartu peran, lalu
  /// kartu profil. `NavigationRail` tidak menggulung daftar menunya, jadi
  /// isinya terpotong begitu jendelanya terlalu pendek, dan kartu peran yang
  /// baru itulah yang paling akhir ditambahkan ke kolom tersebut.
  ///
  /// Diukur, bukan ditebak: rail Pengurus dua peran dengan kartu peran
  /// lengkap masih muat pada 760 dan mulai terpotong pada 720. Di bawah batas
  /// ini kartu peran menanggalkan baris "Peran aktif" dan menyisakan
  /// tombolnya, yang menurunkan kebutuhannya ke sekitar 660 -- cukup untuk
  /// jendela browser pada layar 768 dan 800 piksel.
  static const double railRoleCaptionMinHeight = 760;

  /// Tinggi jendela minimum untuk label "Profil" di bawah avatar pada rail
  /// sempit, dalam logical pixel.
  ///
  /// Kolom yang sama dengan [railRoleCaptionMinHeight], tetapi untuk rail
  /// sempit, yang kartu perannya sudah berupa ikon. Diukur pada rail Pengurus
  /// dua peran selebar 820, lengkap dengan header bank dan tombol Tambah
  /// Transaksi: dengan label masih muat pada 690 dan terpotong 1 piksel pada
  /// 680 (21 pada 660). Labelnya 22 piksel, jadi tanpa label rail itu muat
  /// sampai sekitar 660. Batasnya diberi jarak 30 piksel dari 690 untuk
  /// perbedaan font dan zoom pada peramban.
  static const double railProfileCaptionMinHeight = 720;

  /// Mengklasifikasikan [width] logical pixel ke dalam satu blok.
  ///
  /// Batas dimiliki oleh blok yang lebih lebar: tepat 600 adalah [medium] dan
  /// tepat 840 adalah [expanded]. Lebar non-positif diperlakukan sebagai
  /// [compact] agar pemanggil tidak perlu menjaga kondisi degenerate, yang
  /// memang muncul pada frame pertama sebelum ukuran diketahui.
  static LayoutBreakpoint fromWidth(double width) {
    if (width >= expandedMinWidth) return expanded;
    if (width >= mediumMinWidth) return medium;
    return compact;
  }
}

/// Jalan baca breakpoint dari dalam widget tree.
extension LayoutBreakpointContext on BuildContext {
  /// Kelas lebar untuk jendela yang sedang menampung element ini.
  ///
  /// Dibaca lewat `MediaQuery.sizeOf`, bukan lewat `MediaQuery.of`, supaya
  /// element hanya ikut dibangun ulang ketika *ukuran* berubah dan bukan
  /// setiap kali ada bagian lain dari MediaQueryData yang berubah. Karena
  /// dibaca sebagai dependensi, nilainya ikut berubah saat jendela browser
  /// diubah ukurannya; itulah yang dijaga oleh test resize.
  LayoutBreakpoint get layoutBreakpoint =>
      LayoutBreakpoint.fromWidth(MediaQuery.sizeOf(this).width);

  /// Apakah jendela ini cukup tinggi untuk kaki rail selengkapnya.
  ///
  /// Lihat [LayoutBreakpoint.railRoleCaptionMinHeight]. Dibaca lewat
  /// `MediaQuery.sizeOf` seperti [layoutBreakpoint], jadi mengubah ukuran
  /// jendela ikut membangun ulang rail.
  bool get hasRoomForRoleCaption =>
      MediaQuery.sizeOf(this).height >=
      LayoutBreakpoint.railRoleCaptionMinHeight;

  /// Apakah jendela ini cukup tinggi untuk label "Profil" pada rail sempit.
  ///
  /// Lihat [LayoutBreakpoint.railProfileCaptionMinHeight].
  bool get hasRoomForProfileCaption =>
      MediaQuery.sizeOf(this).height >=
      LayoutBreakpoint.railProfileCaptionMinHeight;
}
