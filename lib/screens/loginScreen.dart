import 'package:app_for_traveler/core/core.dart';
import 'package:app_for_traveler/screens/homeScreen.dart';
import 'package:app_for_traveler/services/user_repository.dart';
import 'package:app_for_traveler/utils/validators.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

// 로그인/회원가입 화면 StatefulWidget
// 역할: 사용자 인증 처리 및 화면 전환
class LoginScreen extends StatefulWidget {
  /// 로그인 성공 시 호출되는 콜백(사용자 ID 전달, 로그아웃 시 null).
  final Function(String?) onLogin;

  /// 사용자 저장소. 지정하지 않으면 Firestore 기반 구현을 사용한다.
  final UserRepository? repository;

  /// 로그인 성공 후 이동할 화면 빌더(테스트/주입용).
  /// 지정하지 않으면 [HomeScreen]으로 이동한다.
  final Widget Function(BuildContext context, String userId)? homeBuilder;

  const LoginScreen({
    super.key,
    required this.onLogin,
    this.repository,
    this.homeBuilder,
  });

  @override
  _LoginScreenState createState() => _LoginScreenState();
}

// LoginScreen 상태 관리 클래스
// 역할: 입력 필드, 모드(로그인/회원가입), 에러 메시지, 중복 제출 방지 관리
class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _idController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();
  late final UserRepository _repository;

  String? _errorMessage; // 에러 메시지
  bool _isLoginMode = true; // 로그인(true) 또는 회원가입(false) 모드
  bool _isSubmitting = false; // 중복 제출 방지 플래그

  @override
  void initState() {
    super.initState();
    _repository =
        widget.repository ?? FirestoreUserRepository(FirebaseFirestore.instance);
  }

  @override
  void dispose() {
    _idController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // 검증 실패 사유를 사용자 문구로 변환한다.
  String _authErrorMessage(AppLocalizations l10n, AuthValidationError error) =>
      switch (error) {
        AuthValidationError.emptyCredentials => l10n.idPasswordEmpty,
        AuthValidationError.fieldsRequired => l10n.allFieldsRequired,
        AuthValidationError.passwordConfirmMismatch =>
          l10n.passwordConfirmMismatch,
        AuthValidationError.passwordTooShort => l10n.passwordLengthWarning,
      };

  // _login: 사용자 로그인 처리
  // 역할: 입력 검증 → 자격 증명 조회 → 비밀번호 확인 → 화면 전환
  // 분류: 로직 (인증 및 네비게이션)
  Future<void> _login() async {
    if (_isSubmitting) {
      return;
    }
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) {
      return;
    }

    final String id = Validators.normalizeId(_idController.text);
    final String password = Validators.normalizePassword(_passwordController.text);

    final AuthValidationError? validationError =
        Validators.validateLogin(id: id, password: password);
    if (validationError != null) {
      setState(() {
        _errorMessage = _authErrorMessage(l10n, validationError);
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final Result<UserCredentials?> result =
          await _repository.findCredentials(id);
      if (!mounted) {
        return;
      }

      if (result.isFailure) {
        final AppError error =
            result.errorOrNull ?? const UnknownError(message: 'unknown error');
        setState(() {
          _errorMessage = l10n.loginError(error.userMessage);
        });
        return;
      }

      final UserCredentials? credentials = result.dataOrNull;
      if (credentials == null) {
        setState(() {
          _errorMessage = l10n.idDoesNotExist;
        });
        return;
      }

      if (credentials.password != password) {
        setState(() {
          _errorMessage = l10n.passwordMismatch;
        });
        return;
      }

      _completeAuthentication(id);
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // _signUp: 사용자 회원가입 처리
  // 역할: 입력 검증 → ID 중복 확인 → 사용자 생성 → 화면 전환
  // 분류: 로직 (인증 및 데이터 저장)
  Future<void> _signUp() async {
    if (_isSubmitting) {
      return;
    }
    final AppLocalizations? l10n = AppLocalizations.of(context);
    if (l10n == null) {
      return;
    }

    final String id = Validators.normalizeId(_idController.text);
    final String password = Validators.normalizePassword(_passwordController.text);
    final String confirmPassword =
        Validators.normalizePassword(_confirmPasswordController.text);

    final AuthValidationError? validationError = Validators.validateSignUp(
      id: id,
      password: password,
      confirmPassword: confirmPassword,
    );
    if (validationError != null) {
      setState(() {
        _errorMessage = _authErrorMessage(l10n, validationError);
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      // ID 중복 확인
      final Result<UserCredentials?> existing =
          await _repository.findCredentials(id);
      if (!mounted) {
        return;
      }

      if (existing.isFailure) {
        final AppError error = existing.errorOrNull ??
            const UnknownError(message: 'unknown error');
        setState(() {
          _errorMessage = l10n.signupError(error.userMessage);
        });
        return;
      }

      if (existing.dataOrNull != null) {
        setState(() {
          _errorMessage = l10n.idAlreadyExists;
        });
        return;
      }

      // Firestore에 사용자 정보 저장
      final Result<void> created = await _repository.createUser(
        id: id,
        password: password,
        nickname: id,
      );
      if (!mounted) {
        return;
      }

      if (created.isFailure) {
        final AppError error =
            created.errorOrNull ?? const UnknownError(message: 'unknown error');
        setState(() {
          _errorMessage = l10n.signupError(error.userMessage);
        });
        return;
      }

      _completeAuthentication(id);
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // 인증 성공 공통 처리: 콜백 호출 후 홈 화면으로 교체 이동
  void _completeAuthentication(String id) {
    widget.onLogin(id);
    final Widget destination = widget.homeBuilder?.call(context, id) ??
        HomeScreen(currentUserId: id, onLogout: widget.onLogin);
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(builder: (BuildContext context) => destination),
    );
  }

  // 로그인/회원가입 모드 전환
  void _toggleMode() {
    if (_isSubmitting) {
      return;
    }
    setState(() {
      _isLoginMode = !_isLoginMode;
      _errorMessage = null;
      _idController.clear();
      _passwordController.clear();
      _confirmPasswordController.clear();
    });
  }

  // build: 로그인/회원가입 화면 UI 렌더링
  // 역할: 입력 필드, 버튼, 로딩/에러 메시지 표시
  // 분류: 디자인 (UI 구성)
  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isLoginMode ? l10n.loginTitle : l10n.signUpTitle),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              key: const Key('login_id_field'),
              controller: _idController,
              enabled: !_isSubmitting,
              decoration: InputDecoration(
                labelText: l10n.idLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16.0),
            TextField(
              key: const Key('login_password_field'),
              controller: _passwordController,
              enabled: !_isSubmitting,
              decoration: InputDecoration(
                labelText: l10n.passwordLabel,
                border: const OutlineInputBorder(),
              ),
              obscureText: true,
            ),
            if (!_isLoginMode) ...[
              const SizedBox(height: 16.0),
              TextField(
                key: const Key('login_confirm_password_field'),
                controller: _confirmPasswordController,
                enabled: !_isSubmitting,
                decoration: InputDecoration(
                  labelText: l10n.confirmPasswordLabel,
                  border: const OutlineInputBorder(),
                ),
                obscureText: true,
              ),
            ],
            const SizedBox(height: 16.0),
            if (_errorMessage != null)
              Text(
                _errorMessage!,
                key: const Key('login_error_message'),
                style: const TextStyle(color: Colors.red),
              ),
            const SizedBox(height: 16.0),
            ElevatedButton(
              key: const Key('login_submit_button'),
              onPressed:
                  _isSubmitting ? null : (_isLoginMode ? _login : _signUp),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        key: Key('login_loading_indicator'),
                        strokeWidth: 2,
                      ),
                    )
                  : Text(_isLoginMode ? l10n.loginButton : l10n.signUpButton),
            ),
            const SizedBox(height: 8.0),
            TextButton(
              onPressed: () {
                setState(() {
                  _isLoginMode = !_isLoginMode;
                  _errorMessage = null;
                  _idController.clear();
                  _passwordController.clear();
                  _confirmPasswordController.clear();
                });
              },
              child: Text(_isLoginMode
                  ? AppLocalizations.of(context)!.switchToSignUp
                  : AppLocalizations.of(context)!.switchToLogin), // 다국어 적용
            ),
          ],
        ),
      ),
    );
  }
}