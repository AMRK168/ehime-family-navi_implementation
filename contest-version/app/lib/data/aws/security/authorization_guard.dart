/// 認可ガードユーティリティ
///
/// 認証ユーザーが自身所有または明示的に共有されたリソースのみアクセスできることを検証する。
/// アクセス拒否時はリソースの存在を開示しない汎用エラーメッセージを返す。
///
/// Requirements 15.3: 認証ユーザーが自身所有/明示共有リソースのみアクセス可能
/// Requirements 15.7: アクセス拒否時にリソース存在を開示しない
class AuthorizationGuard {
  AuthorizationGuard._();

  /// リソースへのアクセスが許可されているかチェック
  ///
  /// [currentUserId] が [resourceOwnerId] と一致するか、
  /// [sharedWithUserIds] に含まれている場合にアクセスを許可する。
  ///
  /// - [currentUserId]: 現在認証されたユーザーのID
  /// - [resourceOwnerId]: リソース所有者のID
  /// - [sharedWithUserIds]: リソースが明示的に共有されたユーザーIDリスト（省略可）
  ///
  /// Returns: アクセスが許可されている場合 true、それ以外 false
  static bool canAccess({
    required String currentUserId,
    required String resourceOwnerId,
    List<String>? sharedWithUserIds,
  }) {
    // 所有者本人であればアクセス許可
    if (currentUserId == resourceOwnerId) {
      return true;
    }

    // 明示的に共有されたユーザーであればアクセス許可
    if (sharedWithUserIds != null && sharedWithUserIds.contains(currentUserId)) {
      return true;
    }

    return false;
  }

  /// リソースへのアクセスが拒否された場合のエラーメッセージ
  ///
  /// リソースの存在を開示しない汎用メッセージを使用する。
  /// 404 ではなく常に同じメッセージを返すことで、リソースの存在有無を推測されない。
  static const String accessDeniedMessage =
      'リクエストされたリソースにアクセスする権限がありません';

  /// アクセスチェックを行い、拒否された場合に [AuthorizationException] をスロー
  ///
  /// [canAccess] が false を返した場合、リソースの存在を開示しない
  /// 汎用エラーメッセージと共に例外をスローする。
  static void assertAccess({
    required String currentUserId,
    required String resourceOwnerId,
    List<String>? sharedWithUserIds,
  }) {
    if (!canAccess(
      currentUserId: currentUserId,
      resourceOwnerId: resourceOwnerId,
      sharedWithUserIds: sharedWithUserIds,
    )) {
      throw AuthorizationException(accessDeniedMessage);
    }
  }
}

/// 認可エラー例外
///
/// アクセス権限がない場合にスローされる。
/// メッセージはリソースの存在を開示しない汎用的な内容にする。
class AuthorizationException implements Exception {
  /// エラーメッセージ
  final String message;

  const AuthorizationException(this.message);

  @override
  String toString() => 'AuthorizationException: $message';
}
