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

      if (storedPassword != password) {
        setState(() {
          _errorMessage = AppLocalizations.of(context)!.passwordMismatch; // 다국어 적용
        });
        return;
      }

      // 로그인 성공 시 ID 저장
      widget.onLogin(id);

      // HomeScreen으로 이동
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => HomeScreen(
            currentUserId: id,
            onLogout: widget.onLogin,
          ),
        ),
      );
    } catch (e) {
      setState(() {
        _errorMessage = AppLocalizations.of(context)!.loginError(e.toString()); // 다국어 적용
      });
    }
  }

  // _signUp: 사용자 회원가입 처리
  // 역할: 입력 검증 후 Firestore에 사용자 저장, HomeScreen으로 이동
  // 분류: 로직 (인증 및 데이터 저장)
  Future<void> _signUp() async {
    String id = _idController.text.trim();
    String password = _passwordController.text.trim();
    String confirmPassword = _confirmPasswordController.text.trim();

    // 입력값 검증
    if (id.isEmpty || password.isEmpty || confirmPassword.isEmpty) {
      setState(() {
        _errorMessage = AppLocalizations.of(context)!.allFieldsRequired; // 다국어 적용
      });
      return;
    }

    if (password != confirmPassword) {
      setState(() {
        _errorMessage = AppLocalizations.of(context)!.passwordConfirmMismatch; // 다국어 적용
      });
      return;
    }

    if (password.length < 6) {
      setState(() {
        _errorMessage = AppLocalizations.of(context)!.passwordLengthWarning; // 다국어 적용
      });
      return;
    }

    try {
      // ID 중복 확인
      QuerySnapshot query = await _firestore
          .collection('users')
          .where('id', isEqualTo: id)
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        setState(() {
          _errorMessage = AppLocalizations.of(context)!.idAlreadyExists; // 다국어 적용
        });
        return;
      }

      // Firestore에 사용자 정보 저장
      await _firestore.collection('users').doc(id).set({
        'id': id,
        'password': password,
        'nickname': id, // 초기 닉네임은 ID로 설정
        'favorites': [],
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 회원가입 성공 시 ID 저장
      widget.onLogin(id);

      // HomeScreen으로 이동
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => HomeScreen(
            currentUserId: id,
            onLogout: widget.onLogin,
          ),
        ),
      );
    } catch (e) {
      setState(() {
        _errorMessage = AppLocalizations.of(context)!.signupError(e.toString()); // 다국어 적용
      });
    }
  }

  // build: 로그인/회원가입 화면 UI 렌더링
  // 역할: 입력 필드, 버튼, 에러 메시지 표시
  // 분류: 디자인 (UI 구성)
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isLoginMode
            ? AppLocalizations.of(context)!.loginTitle
            : AppLocalizations.of(context)!.signUpTitle), // 다국어 적용
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              controller: _idController,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.idLabel, // 다국어 적용
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16.0),
            TextField(
              controller: _passwordController,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.passwordLabel, // 다국어 적용
                border: const OutlineInputBorder(),
              ),
              obscureText: true,
            ),
            if (!_isLoginMode) ...[
              const SizedBox(height: 16.0),
              TextField(
                controller: _confirmPasswordController,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.confirmPasswordLabel, // 다국어 적용
                  border: const OutlineInputBorder(),
                ),
                obscureText: true,
              ),
            ],
            const SizedBox(height: 16.0),
            if (_errorMessage != null)
              Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.red),
              ),
            const SizedBox(height: 16.0),
            ElevatedButton(
              onPressed: _isLoginMode ? _login : _signUp,
              child: Text(_isLoginMode
                  ? AppLocalizations.of(context)!.loginButton
                  : AppLocalizations.of(context)!.signUpButton), // 다국어 적용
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