class Endpoints {
  // auth
  static const String login = "/api/v1/auth/login";
  static const String loginWithGoogle = "/api/v1/auth/google";
  static const String registerGoogleUser = "/api/v1/auth/google/register";
  static const String authMe = "/api/v1/auth/me";
  static const String logout = "/api/v1/auth/logout";
  static const String switchRole = "/api/v1/auth/switch-role";

  // onboarding
  static const String onboardingProfile = "/api/v1/onboarding/profile";
  static const String onboardingRole = "/api/v1/onboarding/role";
  static const String onboardingDiscardRegistration =
      "/api/v1/onboarding/discard-registration";
  static const String onboardingBankSampah = "/api/v1/onboarding/bank-sampah";
  static const String invitesPreview = "/api/v1/invites/preview";
  static const String invitesAccept = "/api/v1/invites/accept";
  static const String onboardingNasabah = "/api/v1/onboarding/nasabah";
  static const String bankSampahDirectory = "/api/v1/bank-sampah";
  static const String bankSampahCariTempat = "/api/v1/bank-sampah/cari-tempat";

  /// PIL-326: address → coordinate, or a pasted Google Maps link → coordinate.
  static const String bankSampahResolveKoordinat =
      "/api/v1/bank-sampah/resolve-koordinat";

  /// PIL-309: compare one waste type's current price across banks.
  static const String bankSampahHargaPerbandingan =
      "/api/v1/bank-sampah/harga-perbandingan";
  static const String nasabahMe = "/api/v1/nasabah/me";

  // profile / bank sampah / team / settings
  static const String bankSampahMe = "/api/v1/bank-sampah/me";
  static const String team = "/api/v1/team";
  static const String teamInvite = "/api/v1/team/invite";
  static const String teamTransfer = "/api/v1/team/transfer";
  static const String teamPromote = "/api/v1/team/promote";
  static const String teamDemote = "/api/v1/team/demote";
  static String teamMember(String id) => "/api/v1/team/$id";
  static const String waTemplate = "/api/v1/pengaturan/wa-template";

  // dashboard
  static const String dashboardStats = "/api/v1/dashboard/stats";
}
