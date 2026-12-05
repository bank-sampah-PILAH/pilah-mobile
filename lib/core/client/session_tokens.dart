import 'dart:convert';
import 'package:pilah_mobile/core/constants/app_key.dart';
import 'package:pilah_mobile/core/database/secure_database.dart';

class SessionTokens {
  const SessionTokens(this.access, this.refresh, {this.roleConfirmed = false});
  final String? access;
  final String? refresh;

  /// Whether the active role in [access] is one the user deliberately chose,
  /// rather than the primary role the backend defaults a session to.
  ///
  /// Only the active-role picker and an in-app role switch set this. A login
  /// leaves it false, so a multi-role account that never answered the picker is
  /// still asked on the next start instead of silently resuming as its primary
  /// role. A legacy record without the field reads as false for the same
  /// reason. See [RoleSessionStore.save] and `AuthRepositoryImpl.selectRole`.
  final bool roleConfirmed;
  static const key = 'role_session';

  static Future<SessionTokens> read(SecureDatabase database) async {
    final record = await database.getString(key);
    if (record != null) {
      final tokens = _parse(record);
      if (tokens != null) return tokens;
      // A canonical session existed: legacy tokens may belong to an old role.
      // Retire them first so a later restart cannot fall back to that role.
      await database.delete(AppKey.token);
      await database.delete(AppKey.refreshToken);
      await database.delete(key);
      return const SessionTokens(null, null);
    }
    return SessionTokens(await database.getString(AppKey.token),
        await database.getString(AppKey.refreshToken));
  }

  static SessionTokens? _parse(String record) {
    try {
      final data = jsonDecode(record);
      if (data is! Map<String, dynamic>) return null;
      final access = data['access_token'];
      final refresh = data['refresh_token'];
      return access is String && refresh is String
          ? SessionTokens(access, refresh,
              roleConfirmed: data['role_confirmed'] == true)
          : null;
    } on FormatException {
      return null;
    }
  }

  /// The stored form of a session. One entry, so an access token can never be
  /// paired with the previous role's refresh token, and the confirmation flag
  /// can never outlive the tokens it describes.
  static String record(String access, String refresh,
          {required bool roleConfirmed}) =>
      jsonEncode({
        'access_token': access,
        'refresh_token': refresh,
        'role_confirmed': roleConfirmed,
      });
}
