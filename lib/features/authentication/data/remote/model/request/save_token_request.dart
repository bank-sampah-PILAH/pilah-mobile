class SaveTokenRequest {
  final String accessToken;
  final String refreshToken;

  /// Whether the active role in [accessToken] is the user's own choice. False
  /// for a plain login, true once the picker or a role switch committed one.
  /// See [SessionTokens.roleConfirmed].
  final bool roleConfirmed;

  /// [roleConfirmed] is required rather than defaulted: a caller that saves a
  /// refreshed token while leaving it out would silently downgrade a confirmed
  /// session and re-open "Masuk sebagai" on the next restore. Making it
  /// explicit turns that mistake into a compile error instead of a bug the
  /// user only meets after a token refresh.
  const SaveTokenRequest({
    required this.accessToken,
    required this.refreshToken,
    required this.roleConfirmed,
  });
}
