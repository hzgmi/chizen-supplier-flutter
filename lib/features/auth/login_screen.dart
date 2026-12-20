import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/build_info.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _obscure = true;
  bool _sendingReset = false;
  String? _localError;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final c = SupplierScope.read(context);
    final email = _email.text.trim();
    final pass = _password.text;
    setState(() => _localError = null);
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _localError = 'أدخل بريداً إلكترونياً صحيحاً.');
      return;
    }
    if (pass.isEmpty) {
      setState(() => _localError = 'أدخل كلمة المرور.');
      return;
    }
    await c.signIn(email, pass);
  }

  Future<void> _reset() async {
    FocusScope.of(context).unfocus();
    final c = SupplierScope.read(context);
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      showChzSnack(context, 'أدخل البريد الإلكتروني أولاً لإرسال رابط الاستعادة.', error: true);
      return;
    }
    setState(() => _sendingReset = true);
    final err = await c.sendPasswordReset(email);
    if (!mounted) return;
    setState(() => _sendingReset = false);
    if (err == null) {
      showChzSnack(context, '✅ تم إرسال رابط استعادة كلمة المرور إلى $email');
    } else {
      showChzSnack(context, '❌ $err', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);
    final busy = c.signingIn;
    final err = _localError ?? c.authError;
    return Scaffold(
      backgroundColor: ChzColors.bg,
      body: Container(
        decoration: const BoxDecoration(gradient: ChzColors.scaffoldGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ChzLogo(size: 88, radius: 24, withShadow: true),
                    const SizedBox(height: 14),
                    ChzGradientText(
                      'CHIZEN',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'SUPPLIER APP',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11,
                        letterSpacing: 4,
                        color: ChzColors.violet,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'تطبيق الموردين — الأسعار، الكلفة، والمخزون',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        color: ChzColors.violetSoft,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ChzCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'تسجيل دخول المورد',
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'استخدم البريد وكلمة المرور الصادرين من إدارة CHIZEN.',
                            style: TextStyle(
                              fontFamily: 'Tajawal',
                              fontSize: 12,
                              color: ChzColors.violet,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 18),
                          if (err != null) InlineError(text: err),
                          TextField(
                            controller: _email,
                            enabled: !busy,
                            keyboardType: TextInputType.emailAddress,
                            textDirection: TextDirection.ltr,
                            textInputAction: TextInputAction.next,
                            style: chzInputStyle,
                            autocorrect: false,
                            decoration: chzInput(
                              hint: 'supplier@example.com',
                              label: 'البريد الإلكتروني',
                              prefixIcon: const Padding(
                                padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                                child: Icon(Icons.alternate_email_rounded,
                                    color: ChzColors.violet, size: 19),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _password,
                            enabled: !busy,
                            obscureText: _obscure,
                            textDirection: TextDirection.ltr,
                            style: chzInputStyle,
                            onSubmitted: (_) => _submit(),
                            decoration: chzInput(
                              hint: '••••••••',
                              label: 'كلمة المرور',
                              prefixIcon: const Padding(
                                padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                                child: Icon(Icons.lock_outline_rounded,
                                    color: ChzColors.violet, size: 19),
                              ),
                              suffixIcon: IconButton(
                                onPressed: () => setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: ChzColors.violet,
                                  size: 19,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          GradientButton(
                            label: busy ? 'جارٍ تسجيل الدخول...' : 'دخول',
                            icon: Icons.login_rounded,
                            expand: true,
                            busy: busy,
                            fontSize: 14,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            onPressed: busy ? null : _submit,
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: busy || _sendingReset ? null : _reset,
                            child: Text(
                              _sendingReset
                                  ? 'جارٍ إرسال رابط الاستعادة...'
                                  : 'نسيت كلمة المرور؟',
                              style: const TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: ChzColors.violet,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'الحسابات تُنشأ وتُربط بالمورد من لوحة إدارة CHIZEN.\nإذا لم يكن لديك حساب تواصل مع الإدارة.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 11.5,
                        height: 1.7,
                        color: ChzColors.violet,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'الإصدار $kBuildTag',
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 10.5,
                        color: Color(0x809B4DFF),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
