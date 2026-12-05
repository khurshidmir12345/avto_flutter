import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/env.dart';
import '../../config/routes.dart';
import '../../services/auth_service.dart';
import '../../utils/constants.dart';
import '../../utils/helpers.dart';
import '../../widgets/auth/auth_widgets.dart';
import '../../widgets/auth/otp_code_input.dart';

enum _Step { phone, password, otp, setPassword }

/// Yagona kirish ekrani:
///   telefon -> (paroli bor bo'lsa) parol
///           -> (yangi / parolsiz bo'lsa) SMS kod -> ixtiyoriy parol o'rnatish
///   "Parolni unutdim" -> SMS kod -> yangi parol
class PhoneAuthScreen extends StatefulWidget {
  const PhoneAuthScreen({super.key});

  @override
  State<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  final _auth = AuthService();

  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  _Step _step = _Step.phone;
  bool _loading = false;
  String? _error;

  // OTP holati
  bool _resetMode = false;
  bool _isNewUser = false;
  String? _debugCode;
  int _resendIn = 0;
  Timer? _timer;

  String get _phoneDigits => _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
  String get _fullPhone => '998$_phoneDigits';
  String get _prettyPhone => '+998 ${_phoneCtrl.text}';

  @override
  void initState() {
    super.initState();
    for (final c in [_phoneCtrl, _passwordCtrl, _newPasswordCtrl, _confirmPasswordCtrl]) {
      c.addListener(_onInputChanged);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_phoneCtrl, _passwordCtrl, _codeCtrl, _newPasswordCtrl, _confirmPasswordCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onInputChanged() {
    if (_error != null) _error = null;
    setState(() {});
  }

  void _goTo(_Step step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _error = null;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ─── Qadamlar ────────────────────────────────────────────────────────────

  Future<void> _submitPhone() => _run(() async {
        final result = await _auth.checkPhone(_fullPhone);
        if (!mounted) return;
        _resetMode = false;
        _passwordCtrl.clear();
        if (result.nextStep == AuthStep.password) {
          _goTo(_Step.password);
        } else {
          _startOtp(result.otp);
        }
      });

  Future<void> _submitPassword() => _run(() async {
        try {
          await _auth.loginWithPassword(_fullPhone, _passwordCtrl.text);
          _finish();
        } on AuthException catch (e) {
          if (e.statusCode == 401) throw const AuthException("Parol noto'g'ri. Qayta urinib ko'ring");
          rethrow;
        }
      });

  Future<void> _forgotPassword() => _run(() async {
        _resetMode = true;
        try {
          _startOtp(await _auth.sendOtp(_fullPhone));
        } on AuthException catch (e) {
          // Kod yaqinda yuborilgan — o'sha kod bilan davom etamiz
          if (e.resendIn == null) rethrow;
          _startOtp(OtpInfo(expiresIn: 300, resendIn: e.resendIn!));
        }
      });

  Future<void> _resendOtp() => _run(() async {
        _codeCtrl.clear();
        _startOtp(await _auth.sendOtp(_fullPhone));
        if (mounted) showSnackBar(context, 'Yangi kod yuborildi');
      });

  Future<void> _submitCode(String code) => _run(() async {
        try {
          final session = await _auth.verifyOtp(_fullPhone, code);
          _isNewUser = session.isNewUser;
          if (session.isNewUser || (_resetMode && session.canResetPassword)) {
            _newPasswordCtrl.clear();
            _confirmPasswordCtrl.clear();
            _goTo(_Step.setPassword);
          } else {
            _finish();
          }
        } on AuthException {
          _codeCtrl.clear();
          HapticFeedback.mediumImpact();
          rethrow;
        }
      });

  Future<void> _submitNewPassword() => _run(() async {
        final p = _newPasswordCtrl.text;
        if (p.length < 8) throw const AuthException("Parol kamida 8 ta belgidan iborat bo'lsin");
        if (p != _confirmPasswordCtrl.text) throw const AuthException('Parollar bir xil emas');

        await _auth.setPassword(password: p, confirmation: _confirmPasswordCtrl.text);
        if (!mounted) return;
        showSnackBar(context, _resetMode ? 'Parol yangilandi' : "Parol o'rnatildi");
        _finish();
      });

  void _startOtp(OtpInfo? info) {
    _codeCtrl.clear();
    _debugCode = info?.debugCode;
    _startTimer(info?.resendIn ?? 60);
    _goTo(_Step.otp);
  }

  void _startTimer(int seconds) {
    _timer?.cancel();
    setState(() => _resendIn = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn = (_resendIn - 1).clamp(0, 9999));
      if (_resendIn == 0) t.cancel();
    });
  }

  void _finish() {
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.home, (_) => false);
  }

  bool _onBack() {
    switch (_step) {
      case _Step.phone:
        return true;
      case _Step.setPassword:
        _finish();
        return false;
      case _Step.password:
      case _Step.otp:
        _timer?.cancel();
        _goTo(_Step.phone);
        return false;
    }
  }

  // ─── UI ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final canPopRoute = Navigator.of(context).canPop();
    final showBack = _step != _Step.phone || canPopRoute;

    return PopScope(
      canPop: _step == _Step.phone,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).colorScheme.surface,
        body: SafeArea(
          child: Column(
            children: [
              _buildTopBar(showBack),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(anim),
                        child: child,
                      ),
                    ),
                    child: KeyedSubtree(key: ValueKey(_step), child: _buildStep()),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(bool showBack) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          const SizedBox(width: 8),
          if (showBack)
            IconButton(
              onPressed: () {
                if (_onBack()) Navigator.of(context).maybePop();
              },
              icon: PhosphorIcon(PhosphorIconsRegular.arrowLeft, color: scheme.onSurface),
            ),
          const Spacer(),
          if (_step == _Step.setPassword)
            TextButton(
              onPressed: _loading ? null : _finish,
              child: const Text('Keyinroq', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          if (AppEnv.isDev)
            Container(
              margin: const EdgeInsets.only(right: 16, left: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'DEV',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.orange),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStep() {
    switch (_step) {
      case _Step.phone:
        return _buildPhoneStep();
      case _Step.password:
        return _buildPasswordStep();
      case _Step.otp:
        return _buildOtpStep();
      case _Step.setPassword:
        return _buildSetPasswordStep();
    }
  }

  Widget _buildPhoneStep() {
    final scheme = Theme.of(context).colorScheme;
    final valid = _phoneDigits.length == 9;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const AuthLogo(),
        const SizedBox(height: 40),
        const AuthTitle(
          title: 'Xush kelibsiz!',
          subtitle: 'Davom etish uchun telefon raqamingizni kiriting',
        ),
        const SizedBox(height: 32),
        AuthInput(
          controller: _phoneCtrl,
          hint: '90 123 45 67',
          icon: PhosphorIconsRegular.phone,
          autofocus: true,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          inputFormatters: [UzPhoneFormatter()],
          errorText: _error,
          onSubmitted: (_) => valid ? _submitPhone() : null,
          textStyle: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: scheme.onSurface,
          ),
          prefix: Padding(
            padding: const EdgeInsets.only(left: 18, right: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🇺🇿', style: TextStyle(fontSize: 20)),
                const SizedBox(width: 8),
                Text(
                  '+998',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: scheme.onSurface),
                ),
                Container(
                  width: 1,
                  height: 24,
                  margin: const EdgeInsets.only(left: 12),
                  color: scheme.outlineVariant,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        AuthPrimaryButton(
          text: 'Davom etish',
          isLoading: _loading,
          onPressed: valid ? _submitPhone : null,
        ),
        const SizedBox(height: 20),
        _buildPolicyText(),
      ],
    );
  }

  Widget _buildPasswordStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        AuthTitle(
          title: 'Parolni kiriting',
          subtitle: _prettyPhone,
          subtitleTrailing: _changePhoneLink(),
        ),
        const SizedBox(height: 32),
        AutofillGroup(
          child: AuthInput(
            controller: _passwordCtrl,
            hint: 'Parol',
            icon: PhosphorIconsRegular.lockSimple,
            isPassword: true,
            autofocus: true,
            autofillHints: const [AutofillHints.password],
            errorText: _error,
            onSubmitted: (_) => _passwordCtrl.text.isNotEmpty ? _submitPassword() : null,
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _loading ? null : _forgotPassword,
            child: const Text('Parolni unutdingizmi?', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 12),
        AuthPrimaryButton(
          text: 'Kirish',
          isLoading: _loading,
          onPressed: _passwordCtrl.text.isNotEmpty ? _submitPassword : null,
        ),
      ],
    );
  }

  Widget _buildOtpStep() {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        AuthTitle(
          title: 'SMS kodni kiriting',
          subtitle: '$_prettyPhone raqamiga 4 xonali kod yuborildi',
          subtitleTrailing: _changePhoneLink(),
        ),
        const SizedBox(height: 36),
        OtpCodeInput(
          controller: _codeCtrl,
          hasError: _error != null,
          enabled: !_loading,
          onCompleted: _submitCode,
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 24,
          child: Center(
            child: _loading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : _error != null
                    ? Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: scheme.error))
                    : null,
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: _resendIn > 0
              ? Text(
                  'Kodni qayta yuborish: 0:${_resendIn.toString().padLeft(2, '0')}',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500),
                )
              : TextButton.icon(
                  onPressed: _loading ? null : _resendOtp,
                  icon: const PhosphorIcon(PhosphorIconsRegular.arrowClockwise, size: 18),
                  label: const Text('Kodni qayta yuborish', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
        ),
        if (_debugCode != null) ...[
          const SizedBox(height: 24),
          AuthNotice(
            icon: PhosphorIconsRegular.bug,
            color: Colors.orange,
            text: 'DEV rejim: SMS yuborilmaydi. Kod: $_debugCode',
          ),
        ],
      ],
    );
  }

  Widget _buildSetPasswordStep() {
    final canSave = _newPasswordCtrl.text.isNotEmpty && _confirmPasswordCtrl.text.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        AuthTitle(
          title: _resetMode ? 'Yangi parol' : 'Parol o\'rnating',
          subtitle: _resetMode
              ? 'Yangi parolingizni kiriting'
              : 'Ixtiyoriy — keyingi safar parol bilan tezroq kirasiz. '
                  'Buni keyinroq profil sozlamalaridan ham qilish mumkin.',
        ),
        if (_isNewUser) ...[
          const SizedBox(height: 20),
          const AuthNotice(
            icon: PhosphorIconsRegular.confetti,
            text: "Ro'yxatdan muvaffaqiyatli o'tdingiz!",
          ),
        ],
        const SizedBox(height: 28),
        AutofillGroup(
          child: Column(
            children: [
              AuthInput(
                controller: _newPasswordCtrl,
                hint: 'Yangi parol (kamida 8 belgi)',
                icon: PhosphorIconsRegular.lockSimple,
                isPassword: true,
                autofocus: true,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
              ),
              const SizedBox(height: 14),
              AuthInput(
                controller: _confirmPasswordCtrl,
                hint: 'Parolni takrorlang',
                icon: PhosphorIconsRegular.lockSimple,
                isPassword: true,
                autofillHints: const [AutofillHints.newPassword],
                errorText: _error,
                onSubmitted: (_) => canSave ? _submitNewPassword() : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        AuthPrimaryButton(
          text: 'Saqlash',
          isLoading: _loading,
          onPressed: canSave ? _submitNewPassword : null,
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: _loading ? null : _finish,
            child: const Text('Hozircha o\'tkazib yuborish'),
          ),
        ),
      ],
    );
  }

  Widget _changePhoneLink() {
    return GestureDetector(
      onTap: _loading ? null : _onBack,
      child: Text(
        "O'zgartirish",
        style: TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).primaryColor,
        ),
      ),
    );
  }

  Widget _buildPolicyText() {
    final scheme = Theme.of(context).colorScheme;
    final linkStyle = TextStyle(color: Theme.of(context).primaryColor, fontWeight: FontWeight.w600);

    Widget link(String text, String url) => GestureDetector(
          onTap: () async {
            final uri = Uri.tryParse(url);
            if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
          },
          child: Text(text, style: linkStyle.copyWith(fontSize: 13)),
        );

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Davom etish orqali ', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
        link('Foydalanish shartlari', ApiConstants.termsUrl),
        Text(' va ', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
        link('Maxfiylik siyosati', ApiConstants.privacyPolicyUrl),
        Text('ni qabul qilasiz', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
      ],
    );
  }
}
