import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/aws/auth_service.dart';
import '../../data/providers/aws_service_providers.dart';

/// ログイン/新規登録画面
///
/// メールアドレスとパスワードによるCognito認証を行う。
/// 認証成功時は [onAuthenticated] コールバックで親ウィジェットに通知する。
class AuthScreen extends ConsumerStatefulWidget {
  /// 認証成功時に呼ばれるコールバック
  final VoidCallback onAuthenticated;

  const AuthScreen({super.key, required this.onAuthenticated});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isLoginMode = true;
  bool _isLoading = false;
  String? _errorMessage;
  bool _registrationSuccess = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _registrationSuccess = false;
    });

    final authService = ref.read(authServiceProvider);
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    AuthResult result;

    if (_isLoginMode) {
      result = await authService.login(email: email, password: password);
    } else {
      result = await authService.register(email: email, password: password);
    }

    if (!mounted) return;

    setState(() {
      _isLoading = false;
    });

    if (result.success) {
      if (_isLoginMode) {
        widget.onAuthenticated();
      } else {
        // 登録成功 → ログインモードに切り替えてメッセージ表示
        setState(() {
          _registrationSuccess = true;
          _isLoginMode = true;
          _passwordController.clear();
        });
        widget.onAuthenticated();
      }
    } else {
      setState(() {
        _errorMessage = result.errorMessage ?? '認証に失敗しました';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDE8FF), Color(0xFFFFF0F5), Color(0xFFF8F6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.4, 1.0],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 32),
                    // 家族アイコン（グラデーション）
                    Center(
                      child: ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          colors: [Color(0xFF7B61FF), Color(0xFFFF7B6B)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ).createShader(bounds),
                        child: const Icon(
                          Icons.family_restroom,
                          size: 72,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'えひめファミリーナビ',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1A1A2E),
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // モード切り替えタブ
                    _buildModeToggle(),
                    const SizedBox(height: 24),

                    // 登録成功メッセージ
                    if (_registrationSuccess)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          '確認メールを送信しました。メールを確認してからログインしてください',
                          style: TextStyle(color: Colors.green, fontSize: 13),
                        ),
                      ),

                    // エラーメッセージ
                    if (_errorMessage != null)
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: Colors.red.shade700,
                            fontSize: 13,
                          ),
                        ),
                      ),

                    // 表示名（新規登録モードのみ）
                    if (!_isLoginMode) ...[
                      _buildInputField(
                        controller: _displayNameController,
                        icon: Icons.person,
                        hint: '表示名',
                        helperText: '表示名を入力してください',
                        validator: (value) {
                          if (!_isLoginMode &&
                              (value == null || value.trim().isEmpty)) {
                            return '表示名を入力してください';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    // メールアドレス
                    _buildInputField(
                      controller: _emailController,
                      icon: Icons.mail_outline,
                      hint: 'メールアドレス',
                      helperText: 'メールアドレスを入力してください',
                      keyboardType: TextInputType.emailAddress,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'メールアドレスを入力してください';
                        }
                        if (!value.contains('@')) {
                          return '有効なメールアドレスを入力してください';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // パスワード
                    _buildInputField(
                      controller: _passwordController,
                      icon: Icons.lock_outline,
                      hint: 'パスワード',
                      helperText: 'パスワードを入力してください',
                      obscureText: true,
                      onFieldSubmitted: (_) => _submit(),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'パスワードを入力してください';
                        }
                        if (!_isLoginMode) {
                          final errors = AuthService.validatePassword(value);
                          if (errors.isNotEmpty) {
                            return errors.first;
                          }
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 28),

                    // ログインボタン（グラデーション）
                    SizedBox(
                      height: 52,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF8B6FFF),
                              Color(0xFFE878A8),
                              Color(0xFFFF9B7B),
                            ],
                            stops: [0.0, 0.5, 1.0],
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                          ),
                        ),
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                          child: _isLoading
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _isLoginMode ? 'ログイン' : '新規登録',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // 「または」区切り
                    Row(
                      children: [
                        Expanded(child: Divider(color: Colors.grey.shade300)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            'または',
                            style: TextStyle(
                              color: Colors.grey.shade500,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: Colors.grey.shade300)),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // デモモードボタン
                    OutlinedButton.icon(
                      onPressed: () {
                        widget.onAuthenticated();
                      },
                      icon: const Icon(
                        Icons.play_circle_fill,
                        color: Color(0xFF7B61FF),
                      ),
                      label: const Text('デモモードで入る（テストユーザー）'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF7B61FF),
                        side: const BorderSide(
                          color: Color(0xFFF0ECF8),
                          width: 1.5,
                        ),
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModeToggle() {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => setState(() {
              _isLoginMode = true;
              _errorMessage = null;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: _isLoginMode
                        ? const Color(0xFF7B61FF)
                        : Colors.grey.shade300,
                    width: _isLoginMode ? 2.5 : 1,
                  ),
                ),
              ),
              child: Text(
                'ログイン',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: _isLoginMode
                      ? FontWeight.w700
                      : FontWeight.normal,
                  color: _isLoginMode
                      ? const Color(0xFF7B61FF)
                      : Colors.grey.shade500,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: GestureDetector(
            onTap: () => setState(() {
              _isLoginMode = false;
              _errorMessage = null;
              _registrationSuccess = false;
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: !_isLoginMode
                        ? const Color(0xFF7B61FF)
                        : Colors.grey.shade300,
                    width: !_isLoginMode ? 2.5 : 1,
                  ),
                ),
              ),
              child: Text(
                '新規登録',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: !_isLoginMode
                      ? FontWeight.w700
                      : FontWeight.normal,
                  color: !_isLoginMode
                      ? const Color(0xFF7B61FF)
                      : Colors.grey.shade500,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 画像通りの入力フィールド（角丸カード + グラデーションアイコン）
  Widget _buildInputField({
    required TextEditingController controller,
    required IconData icon,
    required String hint,
    String? helperText,
    bool obscureText = false,
    TextInputType? keyboardType,
    void Function(String)? onFieldSubmitted,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF0ECF8)),
          ),
          child: TextFormField(
            controller: controller,
            obscureText: obscureText,
            keyboardType: keyboardType,
            textInputAction: obscureText
                ? TextInputAction.done
                : TextInputAction.next,
            onFieldSubmitted: onFieldSubmitted,
            validator: validator,
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: Colors.grey.shade400),
              prefixIcon: Container(
                margin: const EdgeInsets.all(10),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: const Color(0xFFFFF0F5),
                ),
                child: Icon(icon, color: const Color(0xFFFF7B6B), size: 18),
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
        ),
        if (helperText != null)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 4),
            child: Text(
              helperText,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
          ),
      ],
    );
  }
}
