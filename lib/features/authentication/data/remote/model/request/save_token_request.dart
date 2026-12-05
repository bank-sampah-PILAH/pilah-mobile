class SaveTokenRequest {
  final String accessToken;
  final String refreshToken;

  /// Whether the active role in [accessToken] is the user's own choice. False
  /// for a plain login, true once the picker or a role switch committed one.
  /// See [SessionTokens.roleConfirmed].
  final bool roleConfirmed;

  const SaveTokenRequest({
    required this.accessToken,
    required this.refreshToken,
    this.roleConfirmed = false,
  });
}
