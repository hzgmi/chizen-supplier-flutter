import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/login_identity.dart';
import '../../data/models.dart';
import '../../data/supplier_api.dart';
import '../../state/supplier_controller.dart';
import '../../widgets/common.dart';

/// لوحة مدير النظام داخل تطبيق الموردين:
/// إنشاء حسابات الموردين وربطها، اعتماد طلبات الربط، تغيير كلمات المرور، وإلغاء الربط.
/// جميع العمليات تتم عبر خادم supplier-api الآمن (Admin SDK) ولا تحتاج أي صلاحيات مباشرة على Firestore.
class AdminConsoleScreen extends StatefulWidget {
  const AdminConsoleScreen({super.key, this.standalone = false, this.embedded = false});

  final bool standalone;
  final bool embedded;

  @override
  State<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends State<AdminConsoleScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _data;

  final TextEditingController _newPhone = TextEditingController();
  final TextEditingController _newPassword = TextEditingController();
  String? _newSupplierId;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _newPhone.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final c = SupplierScope.read(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await c.adminList();
      if (!mounted) return;
      setState(() {
        _data = res;
        _loading = false;
      });
    } on SupplierApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل بيانات الموردين. حاول مرة أخرى.';
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _suppliers => _mapList(_data?['suppliers']);
  List<Map<String, dynamic>> get _accounts => _mapList(_data?['accounts']);
  List<Map<String, dynamic>> get _requests => _mapList(_data?['requests']);

  static List<Map<String, dynamic>> _mapList(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  String _supplierName(String id, List<Map<String, dynamic>> list) {
    for (final s in list) {
      if (asString(s['id']) == id) return asString(s['name']);
    }
    return '—';
  }

  String _supplierPhone(String id) {
    for (final s in _suppliers) {
      if (asString(s['id']) == id) return asString(s['phone']).trim();
    }
    return '';
  }

  String _accountIdentity(Map<String, dynamic> m) {
    final phone = asString(m['phone']).trim();
    final email = asString(m['email']).trim();
    if (email.isNotEmpty && !isSyntheticSupplierEmail(email)) return email;
    if (phone.isNotEmpty) return '📱 $phone';
    return 'مستخدم';
  }

  Future<void> _run(Future<String?> Function() action, String successMessage) async {
    if (_busy) return;
    setState(() => _busy = true);
    final err = await action();
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      showChzSnack(context, '❌ $err', error: true);
      return;
    }
    showChzSnack(context, successMessage);
    await _load();
  }

  Future<String?> _pickSupplier({String? initialId}) async {
    final suppliers = _suppliers;
    if (suppliers.isEmpty) return null;
    return showChzDialog<String>(
      context,
      title: 'اختر المورد',
      maxWidth: 420,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in suppliers)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Material(
                color: asString(s['id']) == initialId
                    ? const Color(0x339B4DFF)
                    : const Color(0x149B4DFF),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.of(context).pop(asString(s['id'])),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: asString(s['id']) == initialId
                            ? ChzColors.violet
                            : ChzColors.borderSoft,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.storefront_rounded,
                            color: ChzColors.violet, size: 18),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                asString(s['name']),
                                style: const TextStyle(
                                  fontFamily: 'Tajawal',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              if (asString(s['phone']).trim().isNotEmpty)
                                Text(
                                  asString(s['phone']),
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                    fontFamily: 'Tajawal',
                                    fontSize: 10.5,
                                    color: ChzColors.violet,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (asString(s['id']) == initialId)
                          const Icon(Icons.check_circle_rounded,
                              color: ChzColors.greenLight, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _createAccount() async {
    FocusScope.of(context).unfocus();
    final sid = _newSupplierId ?? '';
    final phone = _newPhone.text.trim();
    final pass = _newPassword.text;
    if (sid.isEmpty) {
      showChzSnack(context, 'اختر المورد أولاً.', error: true);
      return;
    }
    if (normalizeSupplierPhone(phone).length < 6) {
      showChzSnack(context, 'أدخل رقم جوال صحيحاً للمورد (6 أرقام على الأقل).', error: true);
      return;
    }
    if (pass.length < 6) {
      showChzSnack(context, 'كلمة المرور يجب أن تكون 6 أحرف على الأقل.', error: true);
      return;
    }
    final c = SupplierScope.read(context);
    await _run(
      () => c.adminCreateAccount(supplierId: sid, phone: phone, password: pass),
      '✅ تم حفظ دخول المورد: رقم الجوال $phone وكلمة المرور.',
    );
    if (!mounted) return;
    _newPhone.clear();
    _newPassword.clear();
    setState(() {
      _newSupplierId = null;
      _obscure = true;
    });
  }

  Future<void> _approveRequest(Map<String, dynamic> req) async {
    final uid = asString(req['uid']);
    final current = asString(req['supplierId']);
    final picked = await _pickSupplier(initialId: current);
    if (picked == null || !mounted) return;
    final c = SupplierScope.read(context);
    await _run(
      () => c.adminApprove(uid: uid, supplierId: picked),
      '✅ تم اعتماد الطلب وربط الحساب بالمورد.',
    );
  }

  Future<void> _rejectRequest(Map<String, dynamic> req) async {
    final ok = await showConfirmDialog(
      context,
      title: 'رفض طلب الربط',
      message: 'سيتم رفض طلب الربط الخاص بـ ${_accountIdentity(req)}.',
      confirmLabel: 'رفض الطلب',
      danger: true,
    );
    if (ok != true || !mounted) return;
    final c = SupplierScope.read(context);
    await _run(
      () => c.adminRevoke(asString(req['uid'])),
      'تم رفض طلب الربط.',
    );
  }

  Future<void> _resetPassword(Map<String, dynamic> acct) async {
    final phone = asString(acct['phone']).trim();
    final ident = phone.isNotEmpty ? phone : asString(acct['email']).trim();
    final pass = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.74),
      builder: (_) => _PasswordDialog(identity: ident),
    );
    if (pass == null || pass.length < 6 || !mounted) {
      if (pass != null && pass.isNotEmpty && pass.length < 6 && mounted) {
        showChzSnack(context, 'كلمة المرور يجب أن تكون 6 أحرف على الأقل.', error: true);
      }
      return;
    }
    final c = SupplierScope.read(context);
    await _run(
      () => c.adminResetPassword(uid: asString(acct['uid']), password: pass),
      '✅ تم تغيير كلمة مرور الحساب.',
    );
  }

  Future<void> _revoke(Map<String, dynamic> acct) async {
    final ok = await showConfirmDialog(
      context,
      title: 'إلغاء ربط الحساب',
      message: 'سيتم فصل الحساب ${_accountIdentity(acct)} عن المورد ${asString(acct['supplierName'])} ولن يستطيع الدخول لبيانات المورد بعد الآن.',
      confirmLabel: 'إلغاء الربط',
      danger: true,
    );
    if (ok != true || !mounted) return;
    final c = SupplierScope.read(context);
    await _run(
      () => c.adminRevoke(asString(acct['uid'])),
      'تم إلغاء ربط الحساب.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = RefreshIndicator(
      color: ChzColors.violet,
      backgroundColor: ChzColors.layer,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'إدارة الموردين',
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'إنشاء حسابات الموردين وربطها، اعتماد طلبات الربط، وإدارة كلمات المرور.',
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 12,
                      color: ChzColors.violetSoft,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GradientButton(
                    label: _loading ? 'جارٍ التحديث...' : 'تحديث',
                    icon: Icons.refresh_rounded,
                    busy: _loading,
                    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                    onPressed: _loading ? null : _load,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_error != null) InlineError(text: _error!),
          if (_loading && _data == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(
                child: CircularProgressIndicator(color: ChzColors.violet),
              ),
            )
          else ...[
            ResponsiveGrid(
              minItemWidth: 150,
              maxColumns: 3,
              children: [
                KpiCard(
                  icon: '🏪',
                  value: formatInt(_suppliers.length),
                  label: 'الموردون المسجلون',
                  trend: 'من إعدادات CHIZEN',
                  accent: ChzColors.purple,
                  accent2: ChzColors.pink,
                ),
                KpiCard(
                  icon: '👤',
                  value: formatInt(_accounts.length),
                  label: 'حسابات الموردين المرتبطة',
                  trend: 'حسابات نشطة في Firebase Auth',
                  accent: ChzColors.blue,
                  accent2: ChzColors.cyan,
                ),
                KpiCard(
                  icon: '⏳',
                  value: formatInt(_requests.length),
                  label: 'طلبات ربط معلقة',
                  trend: _requests.isEmpty ? 'لا توجد طلبات جديدة' : 'بانتظار المراجعة',
                  accent: ChzColors.amber,
                  accent2: ChzColors.red,
                  valueColor: _requests.isEmpty ? ChzColors.greenLight : ChzColors.amberLight,
                ),
              ],
            ),
            const SizedBox(height: 20),
            _sectionTitle('⏳ طلبات الربط المعلقة', '${_requests.length}'),
            const SizedBox(height: 8),
            if (_requests.isEmpty)
              const ChzCard(
                padding: EdgeInsets.all(14),
                child: Text(
                  'لا توجد طلبات ربط معلقة حالياً. تظهر هنا طلبات الموردين الذين سجّلوا الدخول بحسابات غير مرتبطة.',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ChzColors.violetSoft,
                    height: 1.6,
                  ),
                ),
              )
            else
              for (final req in _requests) ...[
                _requestCard(req),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 16),
            _sectionTitle('➕ إنشاء حساب مورد جديد', 'ربط مباشر'),
            const SizedBox(height: 8),
            ChzCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _busy
                        ? null
                        : () async {
                            final picked = await _pickSupplier(initialId: _newSupplierId);
                            if (picked != null && mounted) {
                              setState(() {
                                _newSupplierId = picked;
                                final supPhone = _supplierPhone(picked);
                                if (supPhone.isNotEmpty && _newPhone.text.trim().isEmpty) {
                                  _newPhone.text = supPhone;
                                }
                              });
                            }
                          },
                    child: InputDecorator(
                      decoration: chzInput(
                        label: 'المورد *',
                        prefixIcon: const Padding(
                          padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                          child: Icon(Icons.storefront_rounded,
                              color: ChzColors.violet, size: 19),
                        ),
                        suffixIcon: const Padding(
                          padding: EdgeInsetsDirectional.only(end: 10),
                          child: Icon(Icons.expand_more_rounded,
                              color: ChzColors.violet, size: 20),
                        ),
                      ),
                      child: Text(
                        _newSupplierId == null
                            ? 'اضغط لاختيار المورد'
                            : _supplierName(_newSupplierId!, _suppliers),
                        style: chzInputStyle,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ResponsiveGrid(
                    minItemWidth: 220,
                    maxColumns: 2,
                    children: [
                      TextField(
                        controller: _newPhone,
                        enabled: !_busy,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        autocorrect: false,
                        style: chzInputStyle,
                        decoration: chzInput(
                          label: 'رقم الجوال للدخول *',
                          hint: '7xxxxxxxx',
                          prefixIcon: const Padding(
                            padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                            child: Icon(Icons.phone_iphone_rounded,
                                color: ChzColors.violet, size: 19),
                          ),
                        ),
                      ),
                      TextField(
                        controller: _newPassword,
                        enabled: !_busy,
                        obscureText: _obscure,
                        textDirection: TextDirection.ltr,
                        style: chzInputStyle,
                        decoration: chzInput(
                          label: 'كلمة المرور * (6 أحرف على الأقل)',
                          hint: '••••••••',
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
                    ],
                  ),
                  const SizedBox(height: 12),
                  GradientButton(
                    label: 'إنشاء الحساب وربطه بالمورد',
                    icon: Icons.person_add_alt_1_rounded,
                    expand: true,
                    busy: _busy,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    onPressed: _busy ? null : _createAccount,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'سيدخل المورد إلى تطبيق CHIZEN Supplier برقم جواله وكلمة المرور هذه. إن كان للمورد حساب سابق فسيتم تحديث كلمة مروره بدل إنشاء حساب مكرر.',
                    style: TextStyle(
                      fontFamily: 'Tajawal',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: ChzColors.violet,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _sectionTitle('👥 حسابات الموردين', '${_accounts.length}'),
            const SizedBox(height: 8),
            if (_accounts.isEmpty)
              const ChzCard(
                padding: EdgeInsets.all(14),
                child: Text(
                  'لا توجد حسابات موردين مرتبطة بعد. أنشئ أول حساب من النموذج أعلاه.',
                  style: TextStyle(
                    fontFamily: 'Tajawal',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ChzColors.violetSoft,
                    height: 1.6,
                  ),
                ),
              )
            else
              for (final acct in _accounts) ...[
                _accountCard(acct),
                const SizedBox(height: 10),
              ],
          ],
        ],
      ),
    );

    if (!widget.standalone) return content;

    final c = SupplierScope.of(context);
    return Scaffold(
      backgroundColor: ChzColors.bg,
      appBar: AppBar(
        backgroundColor: ChzColors.layer,
        elevation: 0,
        title: const Text(
          'لوحة إدارة الموردين — CHIZEN',
          style: TextStyle(
            fontFamily: 'Tajawal',
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: () async {
              final ok = await showConfirmDialog(
                context,
                title: 'تسجيل الخروج',
                message: 'هل تريد تسجيل الخروج من حساب ${c.loginIdentityLabel}؟',
                confirmLabel: 'تسجيل الخروج',
                danger: true,
              );
              if (ok == true) await c.signOut();
            },
            icon: const Icon(Icons.logout_rounded, color: ChzColors.violet),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: ChzColors.scaffoldGradient),
        child: SafeArea(child: content),
      ),
    );
  }

  Widget _sectionTitle(String title, String trailing) {
    return Row(
      children: [
        Expanded(child: SectionTitle(title)),
        const SizedBox(width: 8),
        ToneBadge(label: trailing, tone: 'violet'),
      ],
    );
  }

  Widget _requestCard(Map<String, dynamic> req) {
    final supplierName = asString(req['supplierName']).trim();
    final phone = asString(req['phone']).trim();
    final note = asString(req['note']).trim();
    final created = asDate(req['createdAt']);
    return ChzCard(
      padding: const EdgeInsets.all(14),
      borderColor: const Color(0x55F59E0B),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _accountIdentity(req),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const ToneBadge(label: 'طلب ربط جديد', tone: 'amber'),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 5,
            children: [
              ToneBadge(label: 'المورد المطلوب: $supplierName', tone: 'violet'),
              if (phone.isNotEmpty) ToneBadge(label: 'الجوال: $phone', tone: 'blue'),
              if (created != null) ToneBadge(label: formatDateTime(created), tone: 'violet'),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'ملاحظة: $note',
              style: const TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: ChzColors.violetSoft,
                height: 1.6,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GradientButton(
                label: 'اعتماد وربط',
                icon: Icons.verified_user_rounded,
                gradient: ChzColors.greenGradient,
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                fontSize: 12,
                onPressed: _busy ? null : () => _approveRequest(req),
              ),
              GradientButton(
                label: 'رفض',
                icon: Icons.close_rounded,
                gradient: ChzColors.redGradient,
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                fontSize: 12,
                onPressed: _busy ? null : () => _rejectRequest(req),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _accountCard(Map<String, dynamic> acct) {
    final email = asString(acct['email']).trim();
    final phone = asString(acct['phone']).trim();
    final supplierName = asString(acct['supplierName']).trim();
    final uid = asString(acct['uid']).trim();
    final active = acct['active'] != false;
    final disabled = acct['disabled'] == true;
    final created = asDate(acct['createdAt']);
    return ChzCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                supplierName.isEmpty ? 'مورد غير معروف' : supplierName,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              ToneBadge(
                label: !active ? 'الربط ملغى' : (disabled ? 'الحساب موقوف' : 'نشط'),
                tone: !active || disabled ? 'red' : 'green',
              ),
            ],
          ),
          const SizedBox(height: 5),
          if (phone.isNotEmpty)
            Text(
              '📱 $phone',
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          if (email.isNotEmpty && !isSyntheticSupplierEmail(email))
            Padding(
              padding: EdgeInsets.only(top: phone.isNotEmpty ? 3 : 0),
              child: Text(
                email,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: ChzColors.violetSoft,
                ),
              ),
            ),
          if (phone.isEmpty && (email.isEmpty || isSyntheticSupplierEmail(email)))
            const Text(
              '—',
              style: TextStyle(
                fontFamily: 'Tajawal',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: ChzColors.violetSoft,
              ),
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 5,
            children: [
              ToneBadge(label: 'UID: $uid', tone: 'violet', fontSize: 9.5),
              if (created != null)
                ToneBadge(label: 'أُنشئ: ${formatDateTime(created)}', tone: 'violet', fontSize: 9.5),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GradientButton(
                label: 'تغيير كلمة المرور',
                icon: Icons.key_rounded,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                fontSize: 11.5,
                onPressed: _busy ? null : () => _resetPassword(acct),
              ),
              GradientButton(
                label: 'إلغاء الربط',
                icon: Icons.link_off_rounded,
                gradient: ChzColors.redGradient,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                fontSize: 11.5,
                onPressed: _busy ? null : () => _revoke(acct),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.identity});

  final String identity;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final TextEditingController _ctrl = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          decoration: BoxDecoration(
            gradient: ChzColors.cardGradient,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ChzColors.border),
          ),
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'تغيير كلمة المرور',
                style: TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.identity,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontFamily: 'Tajawal',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: ChzColors.violet,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _ctrl,
                autofocus: true,
                obscureText: _obscure,
                textDirection: TextDirection.ltr,
                style: chzInputStyle,
                decoration: chzInput(
                  label: 'كلمة المرور الجديدة (6 أحرف على الأقل)',
                  hint: '••••••••',
                  prefixIcon: const Padding(
                    padding: EdgeInsetsDirectional.only(start: 12, end: 6),
                    child: Icon(Icons.lock_outline_rounded, color: ChzColors.violet, size: 19),
                  ),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      color: ChzColors.violet,
                      size: 19,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'إلغاء',
                      style: TextStyle(
                        fontFamily: 'Tajawal',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: ChzColors.violet,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GradientButton(
                    label: 'حفظ كلمة المرور',
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                    onPressed: () => Navigator.of(context).pop(_ctrl.text),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
