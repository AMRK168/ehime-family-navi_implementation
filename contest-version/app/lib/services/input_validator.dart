/// 入力バリデーションの違反タイプ
enum ViolationType {
  /// 違反なし
  none,

  /// SQLインジェクション検出
  sqlInjection,

  /// クロスサイトスクリプティング検出
  xss,
}

/// 入力バリデーション結果
class InputValidationResult {
  /// バリデーション合格かどうか
  final bool isValid;

  /// 違反タイプ
  final ViolationType violationType;

  /// 検出されたパターン（違反時のみ）
  final String? detectedPattern;

  const InputValidationResult._({
    required this.isValid,
    required this.violationType,
    this.detectedPattern,
  });

  /// バリデーション合格
  factory InputValidationResult.valid() => const InputValidationResult._(
        isValid: true,
        violationType: ViolationType.none,
      );

  /// バリデーション不合格
  factory InputValidationResult.invalid({
    required ViolationType violationType,
    required String detectedPattern,
  }) =>
      InputValidationResult._(
        isValid: false,
        violationType: violationType,
        detectedPattern: detectedPattern,
      );
}

/// 入力バリデーションサービス（SQLi/XSS対策）
///
/// ユーザー入力に含まれるSQLインジェクションおよびXSSパターンを検出し、
/// 不正な入力を拒否する。
/// Requirements 15.5: Lambda がユーザー提供入力のSQLi/XSSパターンを検出し拒否する
class InputValidator {
  InputValidator._();

  /// SQLインジェクションパターン（大文字小文字不問で検出）
  static final List<RegExp> _sqlInjectionPatterns = [
    // DROP TABLE / DELETE FROM / UPDATE ... SET
    RegExp(r"';\s*drop\s+table", caseSensitive: false),
    RegExp(r"';\s*delete\s+from", caseSensitive: false),
    RegExp(r"';\s*update\s+\w+\s+set", caseSensitive: false),
    // OR-based injection
    RegExp(r"'\s+or\s+'[^']*'\s*=\s*'[^']*'?", caseSensitive: false),
    RegExp(r"'\s+or\s+\d+\s*=\s*\d+", caseSensitive: false),
    RegExp(r"\bor\s+1\s*=\s*1\b", caseSensitive: false),
    // UNION SELECT
    RegExp(r"\bunion\s+select\b", caseSensitive: false),
    RegExp(r"\bunion\s+all\s+select\b", caseSensitive: false),
    // SQL comments
    RegExp(r"--\s"), // -- followed by space (SQL line comment)
    RegExp(r"/\*.*?\*/", caseSensitive: false), // block comment /* */
    // Stored procedure / exec
    RegExp(r"\bexec\s*\(", caseSensitive: false),
    RegExp(r"\bexecute\s*\(", caseSensitive: false),
    // Extended stored procedures
    RegExp(r"\bxp_\w+", caseSensitive: false),
  ];

  /// XSSパターン（大文字小文字不問で検出）
  static final List<RegExp> _xssPatterns = [
    // Script tags
    RegExp(r"<\s*script", caseSensitive: false),
    RegExp(r"<\s*/\s*script\s*>", caseSensitive: false),
    // javascript: protocol
    RegExp(r"javascript\s*:", caseSensitive: false),
    // Event handlers (onclick, onerror, onload, onmouseover, etc.)
    RegExp(r"\bon\w+\s*=", caseSensitive: false),
    // Dangerous HTML tags
    RegExp(r"<\s*iframe", caseSensitive: false),
    RegExp(r"<\s*object", caseSensitive: false),
    RegExp(r"<\s*embed", caseSensitive: false),
    // data:text/html
    RegExp(r"data\s*:\s*text/html", caseSensitive: false),
    // CSS expression
    RegExp(r"\bexpression\s*\(", caseSensitive: false),
    // Dangerous JS functions
    RegExp(r"\beval\s*\(", caseSensitive: false),
    RegExp(r"\balert\s*\(", caseSensitive: false),
    RegExp(r"\bprompt\s*\(", caseSensitive: false),
    RegExp(r"\bconfirm\s*\(", caseSensitive: false),
  ];

  /// 単一入力のバリデーション
  ///
  /// [input] にSQLインジェクションまたはXSSパターンが含まれる場合、
  /// バリデーション失敗の結果を返す。
  static InputValidationResult validate(String input) {
    // SQLインジェクションチェック
    for (final pattern in _sqlInjectionPatterns) {
      final match = pattern.firstMatch(input);
      if (match != null) {
        return InputValidationResult.invalid(
          violationType: ViolationType.sqlInjection,
          detectedPattern: match.group(0) ?? pattern.pattern,
        );
      }
    }

    // XSSチェック
    for (final pattern in _xssPatterns) {
      final match = pattern.firstMatch(input);
      if (match != null) {
        return InputValidationResult.invalid(
          violationType: ViolationType.xss,
          detectedPattern: match.group(0) ?? pattern.pattern,
        );
      }
    }

    return InputValidationResult.valid();
  }

  /// 複数フィールドの一括バリデーション
  ///
  /// [fields] の各値をバリデーションし、最初に検出された違反を返す。
  /// 全フィールドが有効な場合はvalidな結果を返す。
  /// 返却値のMapにはフィールド名ごとのバリデーション結果が格納される。
  static Map<String, InputValidationResult> validateAll(
      Map<String, String> fields) {
    final results = <String, InputValidationResult>{};
    for (final entry in fields.entries) {
      results[entry.key] = validate(entry.value);
    }
    return results;
  }

  /// 複数フィールドのうち、一つでもバリデーション失敗があれば
  /// 最初の失敗結果を返す。全て有効ならvalidを返す。
  static InputValidationResult validateAny(Map<String, String> fields) {
    for (final entry in fields.entries) {
      final result = validate(entry.value);
      if (!result.isValid) {
        return result;
      }
    }
    return InputValidationResult.valid();
  }
}
