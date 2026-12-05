import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/auth/auth_widgets.dart';

/// Parol o'rnatish (parolsiz user) yoki o'zgartirish (paroli bor user).
/// Route argument: `bool hasPassword` (berilmasa serverdan olinadi).
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _auth = AuthService();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool? _hasPassword;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [_currentCtrl, _newCtrl, _confirmCtrl]) {
      c.addListener(() => setState(() => _error = null));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasPassword != null) return;
    final arg = ModalRoute.of(context)?.settings.arguments;
    if (arg is bool) {
      _hasPassword = arg;
    } else {
      _hasPassword = true;
      ApiService().getCurrentUser().then((u) {
        if (mounted && u != null) setState(() => _hasPassword = u.hasPassword);
      });
    }
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  bool get _canSave =>
      _newCtrl.text.isNotEmpty &&
      _confirmCtrl.text.isNotEmpty &&
      (_hasPassword == false || _currentCtrl.text.isNotEmpty);

  Future<void> _save() async {
    if (_newCtrl.text.length < 8) {
      setState(() => _error = "Parol kamida 8 ta belgidan iborat bo'lsin");
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _error = 'Parollar bir xil emas');
      return;
    }

    setState(() => _loading = true);
    try {
      await _auth.setPassword(
        currentPassword: _hasPassword == true ? _currentCtrl.text : null,
        password: _newCtrl.text,
        confirmation: _confirmCtrl.text,
      );
      if (!mounted) return;
      showSnackBar(context, _hasPassword == true ? "Parol o'zgartirildi" : "Parol o'rnatildi");
      Navigator.pop(context, true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPassword = _hasPassword ?? true;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        iconTheme: IconThemeData(color: scheme.onSurface),
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AuthTitle(
                  title: hasPassword ? "Parolni o'zgartirish" : "Parol o'rnatish",
                  subtitle: hasPassword
                      ? 'Joriy va yangi parolingizni kiriting'
                      : "Parol o'rnatsangiz, keyingi safar SMS kutmasdan tez kirasiz",
                ),
                const SizedBox(height: 32),
                if (hasPassword) ...[
                  AuthInput(
                    controller: _currentCtrl,
                    hint: 'Joriy parol',
                    icon: PhosphorIconsRegular.lockSimpleOpen,
                    isPassword: true,
                    autofocus: true,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.password],
                  ),
                  const SizedBox(height: 14),
                ],
                AuthInput(
                  controller: _newCtrl,
                  hint: 'Yangi parol (kamida 8 belgi)',
                  icon: PhosphorIconsRegular.lockSimple,
                  isPassword: true,
                  autofocus: !hasPassword,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                ),
                const SizedBox(height: 14),
                AuthInput(
                  controller: _confirmCtrl,
                  hint: 'Yangi parolni takrorlang',
                  icon: PhosphorIconsRegular.lockSimple,
                  isPassword: true,
                  errorText: _error,
                  autofillHints: const [AutofillHints.newPassword],
                  onSubmitted: (_) => _canSave ? _save() : null,
                ),
                const SizedBox(height: 28),
                AuthPrimaryButton(
                  text: 'Saqlash',
                  isLoading: _loading,
                  onPressed: _canSave ? _save : null,
                ),
                if (hasPassword) ...[
                  const SizedBox(height: 20),
                  AuthNotice(
                    icon: PhosphorIconsRegular.info,
                    text: "Joriy parolni unutgan bo'lsangiz: profildan chiqing va kirish oynasida "
                        '"Parolni unutdingizmi?" ni bosing — SMS kod orqali yangilaysiz.',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
