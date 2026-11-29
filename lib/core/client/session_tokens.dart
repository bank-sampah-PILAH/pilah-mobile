import 'dart:convert';
import 'package:pilah_mobile/core/constants/app_key.dart';
import 'package:pilah_mobile/core/database/secure_database.dart';

class SessionTokens {
  const SessionTokens(this.access, this.refresh);
  final String? access;
  final String? refresh;
  static const key = 'role_session';

  static Future<SessionTokens> read(SecureDatabase database) async {
    final record = await database.getString(key);
    if (record != null) {
      final tokens = _parse(record);
      if (tokens != null) return tokens;
      await database.delete(key);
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
          ? SessionTokens(access, refresh)
          : null;
    } on FormatException {
      return null;
    }
  }
}
