import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';

/// شاشة الحساب غير المرتبط: يرسل المورد طلب ربط للمورد المسجل ليعتمده المدير.
class UnlinkedScreen extends StatefulWidget {
  const UnlinkedScreen({super.key});

  @override
  State<UnlinkedScreen> createState() => _UnlinkedScreenState();
}

class _UnlinkedScreenState extends State<UnlinkedScreen> {
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _note = TextEditingController();
  String? _supplierId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final c = SupplierScope.read(context);
    final sid = _supplierId ?? '';
    final phone = _phone.text.trim();
    if (sid.isEmpty) {
      setState(() => _error = 'اختر اسم المورد المطابق لنشاطك.');
      return;
    }
    if (phone.isEmpty) {
      setState(() => _error = 'أدخل رقم الجوال المسجل لدى الإدارة.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await c.requestAccess(
      supplierId: sid,
      phone: phone,
      note: _note.text.trim(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = err);
    } else {
      showChzSnack(context, '✅ تم إرسال طلب الربط. انتظر اعتماد مدير النظام.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);
    final opts = c.supplierOptions;
    final validChoice = opts.any((s) => (s['id'] ?? '').toString() == _supplierId)
        ? _supplierId
        : null;
    return Scaffold(
      backgroundColor: ChzColors.bg,
      body: Container(
        decoration: const BoxDecoration(gradient: ChzColors.scaffoldGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const ChzLogo(size: 64, radius: 18, withShadow: true),
                    const SizedBox(height: 12),
                    const Text(
                      'حسابك غير مرتبط بمورد بعد',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.phone.isEmpty && c.email.isEmpty
                          ? 'أرسل طلب ربط ليتمكن مدير النظام من ربط حسابك بالمورد المناسب.'
                          : 'الحساب: ${c.loginIdentityLabel}\nأرسل طلب ربط ليتمكن مدير النظام من ربط حسابك بالمورد المناسب.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 12.5,
                        color: ChzColors.violetSoft,
                        height: 1.7,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (c.accessRequested)
                      ChzCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            const Text('⏳', style: TextStyle(fontSize: 44)),
                            const SizedBox(height: 8),
                            const Text(
                              'تم إرسال طلب الربط',
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'سيظهر الطلب في لوحة إدارة تطبيق الموردين لحساب مدير النظام. بعد الاعتماد اضغط «تحديث الحالة» للدخول مباشرة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Tajawal',
                                fontSize: 12.5,
                                color: ChzColors.violetSoft,
                                height: 1.7,
                              ),
                            ),
                            const SizedBox(height: 16),
                            GradientButton(
                              label: '🔄 تحديث الحالة',
                              expand: true,
                              busy: c.status == SupplierStatus.loading,
                              onPressed: c.retry,
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: c.signOut,
                              child: const Text(
                                'تسجيل الخروج',
                                style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontWeight: FontWeight.w700,
                                  color: ChzColors.violet,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ChzCard(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_error != null) InlineError(text: _error!),
                            if (opts.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 12),
                                child: Text(
                                  'تعذر تحميل قائمة الموردين. تحقق من الاتصال ثم أعد المحاولة.',
                                  style: TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 12,
                                    color: ChzColors.amberLight,
                                  ),
                                ),
                              )
                            else
                              DropdownButtonFormField<String>(
                                value: validChoice,
                                isExpanded: true,
                                dropdownColor: ChzColors.layer,
                                style: chzInputStyle,
                                decoration: chzInput(
                                  label: 'المورد / النشاط التجاري',
                                  prefixIcon: const Padding(
                                    padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                                    child: Icon(Icons.storefront_rounded,
                                        color: ChzColors.violet, size: 19),
                                  ),
                                ),
                                items: opts
                                    .map((s) => DropdownMenuItem<String>(
                                          value: (s['id'] ?? '').toString(),
                                          child: Text(
                                            (s['name'] ?? '').toString(),
                                            overflow: TextOverflow.ellipsis,
                                            style: chzInputStyle,
                                          ),
                                        ))
                                    .toList(),
                                onChanged: _busy
                                    ? null
                                    : (v) => setState(() => _supplierId = v),
                              ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _phone,
                              enabled: !_busy,
                              keyboardType: TextInputType.phone,
                              textDirection: TextDirection.ltr,
                              style: chzInputStyle,
                              decoration: chzInput(
                                hint: '7xxxxxxxx',
                                label: 'رقم الجوال المسجل لدى الإدارة',
                                prefixIcon: const Padding(
                                  padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                                  child: Icon(Icons.phone_android_rounded,
                                      color: ChzColors.violet, size: 19),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _note,
                              enabled: !_busy,
                              maxLines: 2,
                              style: chzInputStyle,
                              decoration: chzInput(
                                hint: 'اسم المسؤول أو أي ملاحظة تساعد في التحقق (اختياري)',
                                label: 'ملاحظة',
                              ),
                            ),
                            const SizedBox(height: 16),
                            GradientButton(
                              label: 'إرسال طلب الربط',
                              icon: Icons.verified_user_rounded,
                              expand: true,
                              busy: _busy,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              onPressed: _busy ? null : _submit,
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _busy ? null : c.signOut,
                              child: const Text(
                                'تسجيل الخروج',
                                style: TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontWeight: FontWeight.w700,
                                  color: ChzColors.violet,
                                ),
                              ),
                            ),
                          ],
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
