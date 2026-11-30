class AuthEntity {
  final String? id;
  final String name;
  final String email;
  final String photoUrl;
  final String token;
  final String? nextStep;
  final String? bankSampahNama;
  final String? bankSampahStatus; // pending | active | rejected | null
  final String? role;
  final List<String>? roles;

  /// A missing list is the legacy single-role contract; an explicit list must
  /// describe a valid account, including the role carried by its token.
  bool get hasValidAssignedRoles {
    final assigned = roles;
    if (assigned == null) return true;
    return assigned.isNotEmpty &&
        assigned.toSet().length == assigned.length &&
        assigned.contains(role) &&
        assigned.every(const {'nasabah', 'pengelola', 'superadmin'}.contains);
  }

  AuthEntity withRoles(List<String> owned) => AuthEntity(
        id: id,
        name: name,
        email: email,
        photoUrl: photoUrl,
        token: token,
        nextStep: nextStep,
        bankSampahNama: bankSampahNama,
        bankSampahStatus: bankSampahStatus,
        role: role,
        isPrimaryPengelola: isPrimaryPengelola,
        roles: List.unmodifiable(owned),
        noHp: noHp,
        jenisKelamin: jenisKelamin,
        tanggalLahir: tanggalLahir,
        alamat: alamat,
      );

  List<String> get ownedRoles =>
      roles == null ? [if (role != null) role!] : List.unmodifiable(roles!);

  /// Whether this pengurus is the Pengurus Utama of their bank sampah. Read
  /// again after a hand-over so the session never disagrees with the roster.
  final bool isPrimaryPengelola;

  /// Backend-saved profile fields (empty/null when not yet filled). Lets
  /// complete_profile prefill from the account's actual data — e.g. a
  /// nasabah synced from a pengurus-entered record (PIL-154) — instead of
  /// always starting blank.
  final String noHp;
  final String jenisKelamin;
  final String? tanggalLahir;
  final String alamat;

  const AuthEntity({
    this.id,
    required this.name,
    required this.email,
    required this.photoUrl,
    required this.token,
    this.nextStep,
    this.bankSampahNama,
    this.bankSampahStatus,
    this.role,
    this.roles,
    this.isPrimaryPengelola = false,
    this.noHp = '',
    this.jenisKelamin = '',
    this.tanggalLahir,
    this.alamat = '',
  });
}

sealed class GoogleAuthOutcome {
  const GoogleAuthOutcome();
}

class GoogleSession extends GoogleAuthOutcome {
  final AuthEntity auth;

  const GoogleSession(this.auth);
}

class GoogleRegistrationRequired extends GoogleAuthOutcome {
  final String registrationToken;
  final int expiresIn;
  final String name;
  final String email;
  final String photoUrl;

  const GoogleRegistrationRequired({
    required this.registrationToken,
    required this.expiresIn,
    required this.name,
    required this.email,
    required this.photoUrl,
  });
}

enum GoogleRegistrationRole {
  nasabah('nasabah'),
  pengelola('pengelola');

  const GoogleRegistrationRole(this.wireValue);

  final String wireValue;
}
