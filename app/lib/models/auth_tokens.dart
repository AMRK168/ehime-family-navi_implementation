/// `POST /auth/guest` の応答(api_contract 2.1)。
class AuthTokens {
  const AuthTokens({
    required this.userId,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
  });

  final String userId;
  final String accessToken;
  final String refreshToken;

  /// アクセストークンの有効秒数。
  final int expiresIn;

  factory AuthTokens.fromJson(Map<String, dynamic> json) => AuthTokens(
    userId: json['userId'] as String,
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
    expiresIn: (json['expiresIn'] as num?)?.toInt() ?? 0,
  );
}

/// `POST /auth/refresh` の応答。
class AccessTokenGrant {
  const AccessTokenGrant({required this.accessToken, required this.expiresIn});

  final String accessToken;
  final int expiresIn;

  factory AccessTokenGrant.fromJson(Map<String, dynamic> json) =>
      AccessTokenGrant(
        accessToken: json['accessToken'] as String,
        expiresIn: (json['expiresIn'] as num?)?.toInt() ?? 0,
      );
}
