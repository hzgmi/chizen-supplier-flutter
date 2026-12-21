import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/build_info.dart';
import '../../core/format.dart';
import '../../data/login_identity.dart';
import '../../data/models.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';

class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SupplierScope.of(context);
    final supplier = c.supplier ?? const <String, dynamic>{};
    final categories = asStringList(supplier['categories']);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        const Text(
          'الإعدادات',
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 3),
        const Text(
          'بيانات حساب المورد، أسعار الصرف المستخدمة في التحويل، ومعلومات التطبيق.',
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 12,
            color: ChzColors.violetSoft,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 820;
            final account = ChzCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle('🏪 حساب المورد'),
                  const SizedBox(height: 12),
                  _InfoRow(label: 'اسم المورد', value: c.supplierName),
                  _InfoRow(label: 'معرّف المورد', value: c.supplierId.isEmpty ? '—' : c.supplierId),
                  _InfoRow(
                    label: 'رقم الجوال (للدخول)',
                    value: (c.phone.isNotEmpty
                            ? c.phone
                            : asString(supplier['phone']).trim())
                        .isEmpty
                        ? '—'
                        : (c.phone.isNotEmpty
                            ? c.phone
                            : asString(supplier['phone']).trim()),
                    ltr: true,
                  ),
                  if (c.email.isNotEmpty && !isSyntheticSupplierEmail(c.email))
                    _InfoRow(label: 'البريد الإلكتروني', value: c.email, ltr: true),
                  if (categories.isNotEmpty)
                    _InfoRow(label: 'الأنشطة', value: categories.join('، ')),
                  _InfoRow(label: 'الدور', value: c.role == 'supplier' ? 'مورد' : (c.isAdmin ? 'مدير النظام' : c.role)),
                  _InfoRow(label: 'معرّف المستخدم', value: c.uid, ltr: true),
                ],
              ),
            );

            final rates = ChzCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionTitle('💱 أسعار الصرف'),
                  const SizedBox(height: 12),
                  _InfoRow(label: '1 ريال سعودي', value: '${formatInt(c.rates.sar)} ر.ي'),
                  _InfoRow(label: '1 دولار أمريكي', value: '${formatInt(c.rates.usd)} ر.ي'),
                  const SizedBox(height: 6),
                  Text(
                    c.canEditPricing
                        ? 'تُقرأ أسعار الصرف من إعدادات CHIZEN ويُستخدمت في تحويل السعر والكلفة إلى الريال اليمني والريال السعودي والدولار.'
                        : 'تُقرأ أسعار الصرف من إعدادات CHIZEN وتُستخدم في عرض أسعار المنتجات بالعملات المختلفة.',
                    style: const TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: ChzColors.violet,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            );

            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: account),
                  const SizedBox(width: 12),
                  Expanded(child: rates),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                account,
                const SizedBox(height: 12),
                rates,
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        ChzCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('📱 عن التطبيق'),
              const SizedBox(height: 12),
              const _InfoRow(label: 'التطبيق', value: 'CHIZEN Supplier — تطبيق الموردين'),
              const _InfoRow(label: 'الإصدار', value: kBuildTag),
              const _InfoRow(label: 'قاعدة البيانات', value: 'cheezan-app (Firestore)'),
              const SizedBox(height: 6),
              Text(
                c.canEditPricing
                    ? 'تطبيق مستقل للموردين يتيح تعديل الأسعار والكلفة والمخزون حسب المقاس واللون ومعاينة المنتج كما يظهر للعميل، مع تنبيهات فورية عند انخفاض المخزون عن حد التنبيه.'
                    : 'تطبيق مستقل للموردين لمتابعة المخزون وتعديل الكميات وحد التنبيه حسب المقاس واللون ومعاينة المنتج كما يظهر للعميل، مع تنبيهات فورية عند انخفاض المخزون عن حد التنبيه.',
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: ChzColors.violetSoft,
                  height: 1.7,
                ),
              ),
              const SizedBox(height: 14),
              if (c.isAdmin)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InlineError(
                    text: 'حسابك يمتلك صلاحية مدير النظام: يمكنك إدارة حسابات الموردين وطلبات الربط من تبويب «إدارة الموردين».',
                  ),
                ),
              GradientButton(
                label: 'تسجيل الخروج',
                icon: Icons.logout_rounded,
                gradient: ChzColors.redGradient,
                expand: true,
                padding: const EdgeInsets.symmetric(vertical: 13),
                onPressed: () async {
                  final ok = await showConfirmDialog(
                    context,
                    title: 'تسجيل الخروج',
                    message: 'هل تريد تسجيل الخروج من حساب ${c.loginIdentityLabel}؟',
                    confirmLabel: 'تسجيل الخروج',
                    danger: true,
                  );
                  if (ok == true && context.mounted) {
                    await c.signOut();
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  static List<String> asStringList(dynamic v) {
    if (v is List) {
      return v.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }
    return const <String>[];
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.ltr = false});

  final String label;
  final String value;
  final bool ltr;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: ChzColors.violet,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
              textAlign: ltr ? TextAlign.left : TextAlign.right,
              style: const TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
