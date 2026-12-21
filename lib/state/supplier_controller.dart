import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../data/firebase_bootstrap.dart';
import '../data/models.dart';
import '../data/supplier_api.dart';

enum SupplierStatus { boot, signedOut, loading, ready, unlinked, error }

/// حالة التطبيق: المصادقة، هوية المورد، المنتجات، المعدلات، والإشعارات الفورية.
class SupplierController extends ChangeNotifier {
  SupplierController({SupplierApi? api}) : _injectedApi = api;

  final SupplierApi? _injectedApi;
  SupplierApi? _api;

  /// يُنشأ عميل Firebase بعد نجاح `FirebaseBootstrap.init()` فقط؛ لأن الوصول
  /// إلى FirebaseAuth/Firestore قبل التهيئة يرمي استثناءً يمنع أول إطار (شاشة بيضاء).
  SupplierApi get api => _api ??= (_injectedApi ?? SupplierApi());

  SupplierStatus status = SupplierStatus.boot;
  String? dataError;
  bool signingIn = false;
  String? authError;

  User? user;
  String uid = '';
  String email = '';
  /// رقم الجوال المستخدم لتسجيل الدخول (من حساب المورد في الخادم).
  String phone = '';
  String role = '';
  bool isAdmin = false;
  bool linked = false;

  Map<String, dynamic>? supplier;
  List<Map<String, dynamic>> supplierOptions = <Map<String, dynamic>>[];

  List<Map<String, dynamic>> products = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> notifications = <Map<String, dynamic>>[];
  ExchangeRates rates = const ExchangeRates(sar: 413, usd: 1600);

  bool accessRequested = false;
  bool refreshing = false;

  /// أحدث تنبيه مخزون وصل من الخادم أثناء فتح التطبيق (للعرض الفوري).
  final ValueNotifier<Map<String, dynamic>?> liveAlert =
      ValueNotifier<Map<String, dynamic>?>(null);

  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _notifSub;
  int _sessionSeq = 0;
  bool _notifInitialized = false;
  final Set<String> _seenNotificationIds = <String>{};

  String get supplierName =>
      (supplier?['name'] ?? '').toString().trim().isEmpty
          ? 'المورد'
          : (supplier!['name'] ?? '').toString().trim();

  String get supplierId => (supplier?['id'] ?? '').toString().trim();

  /// هوية مورد «توريد شيزن» — الحساب الوحيد المسموح له بتعديل السعر والكلفة.
  static const String chizenSupplierId = 'sup_1797707685937';
  static const String chizenSupplierPhone = '780692117';

  bool get isChizenSupplier {
    final s = supplier;
    if (s == null) return false;
    final name = (s['name'] ?? '').toString().trim().toLowerCase();
    if (name.contains('شيزن') || name.contains('chizen')) return true;
    if (supplierId == chizenSupplierId) return true;
    var phone = (s['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    if (phone.startsWith('00967')) phone = phone.substring(5);
    if (phone.startsWith('967') && phone.length > 9) phone = phone.substring(3);
    if (phone.startsWith('0') && phone.length > 9) phone = phone.substring(1);
    return phone == chizenSupplierPhone;
  }

  /// تعديل سعر البيع/السعر قبل الخصم/الكلفة متاح فقط لـ«توريد شيزن».
  bool get canEditPricing => linked && isChizenSupplier;

  /// مفاتيح الأسعار والكلفة المحظورة على بقية الموردين.
  static const List<String> restrictedPricingKeys = <String>[
    'price',
    'oldPrice',
    'cost',
    'costPrice',
    'priceYER',
    'priceSAR',
    'priceUSD',
    'oldPriceYER',
    'basePrice',
    'purchasePrice',
  ];

  /// الهوية المعروضة للحساب: رقم الجوال إن وُجد، وإلا البريد الحقيقي (نخفي البريد الداخلي).
  String get loginIdentityLabel {
    if (phone.isNotEmpty) return phone;
    if (email.isEmpty) return 'المورد';
    return email;
  }

  int get unreadNotifications => notifications
      .where((n) => (n['type'] ?? '') != 'supplier_rpc' && n['read'] != true)
      .length;

  int get lowStockCount {
    var c = 0;
    for (final p in products) {
      final stock = asDouble(p['stock']);
      final threshold = _thresholdOf(p);
      if (stock <= 0 || stock <= threshold) c++;
    }
    return c;
  }

  double get inventoryValueYer {
    var total = 0.0;
    for (final p in products) {
      final cost = asDouble(p['cost'] ?? p['costPrice']);
      final stock = asDouble(p['stock']);
      final cur = productCurrencyOf(p);
      final costYer = cur == 'SAR'
          ? cost * rates.sar
          : (cur == 'USD' ? cost * rates.usd : cost);
      if (costYer > 0 && stock > 0) total += costYer * stock;
    }
    return total;
  }

  static double _thresholdOf(Map<String, dynamic> p) {
    final raw = p['threshold'] ?? p['lowStockThreshold'];
    if (raw == null) return 5;
    final n = asDouble(raw);
    return n < 0 ? 5 : n;
  }

  static String productCurrencyOf(Map<String, dynamic> p) {
    final c = asString(p['currency'] ?? p['baseCurrency']).toUpperCase();
    if (c.contains('USD')) return 'USD';
    if (c.contains('SAR')) return 'SAR';
    if (c.contains('YER')) return 'YER';
    return p['priceYER'] != null ? 'YER' : 'SAR';
  }

  Future<void> start() async {
    final ok = await FirebaseBootstrap.init();
    if (!ok) {
      status = SupplierStatus.error;
      dataError = 'تعذر تهيئة Firebase. تحقق من الاتصال بالإنترنت وحاول مجدداً.';
      notifyListeners();
      return;
    }
    _api ??= _injectedApi ?? SupplierApi();
    _authSub?.cancel();
    _authSub = api.auth.authStateChanges().listen(_onAuthChanged);
  }

  void _onAuthChanged(User? u) {
    _sessionSeq++;
    final seq = _sessionSeq;
    _cancelSession();
    if (u == null) {
      _clearUser();
      status = SupplierStatus.signedOut;
      authError = null;
      notifyListeners();
      return;
    }
    user = u;
    uid = u.uid;
    email = (u.email ?? '').trim();
    status = SupplierStatus.loading;
    dataError = null;
    notifyListeners();
    _loadSession(seq);
  }

  Future<void> _loadSession(int seq) async {
    try {
      final res = await api.call('bootstrap');
      if (seq != _sessionSeq) return;
      _applyBootstrap(res, seq);
    } on SupplierApiException catch (e) {
      if (seq != _sessionSeq) return;
      status = SupplierStatus.error;
      dataError = e.message;
      notifyListeners();
    } catch (_) {
      if (seq != _sessionSeq) return;
      status = SupplierStatus.error;
      dataError = 'تعذر تحميل بيانات الحساب. حاول مرة أخرى.';
      notifyListeners();
    }
  }

  void _applyBootstrap(Map<String, dynamic> res, int seq) {
    linked = res['linked'] == true;
    role = (res['role'] ?? '').toString();
    isAdmin = res['isAdmin'] == true;
    phone = (res['phone'] ?? '').toString().trim();
    final sup = res['supplier'];
    supplier = sup is Map ? Map<String, dynamic>.from(sup) : null;
    final opts = res['supplierOptions'];
    supplierOptions = opts is List
        ? opts
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(growable: false)
        : <Map<String, dynamic>>[];
    final rawRates = res['rates'];
    var gotRates = false;
    if (rawRates is Map) {
      final sar = asDouble(rawRates['sar']);
      final usd = asDouble(rawRates['usd']);
      if (sar > 0 && usd > 0) {
        rates = ExchangeRates(sar: sar, usd: usd);
        gotRates = true;
      }
    }
    if (linked) {
      accessRequested = false;
      _startNotifications();
      if (!gotRates) _fetchRates();
      status = SupplierStatus.ready;
      notifyListeners();
      refreshProducts().then((err) {
        if (seq != _sessionSeq) return;
        if (err != null) {
          status = SupplierStatus.error;
          dataError = err;
          notifyListeners();
        }
      });
      return;
    } else if (isAdmin) {
      status = SupplierStatus.ready;
    } else {
      status = SupplierStatus.unlinked;
    }
    notifyListeners();
  }

  Future<String?> refreshProducts() async {
    if (refreshing) return null;
    final seq = _sessionSeq;
    refreshing = true;
    notifyListeners();
    try {
      final res = await api.call('list_products');
      if (seq != _sessionSeq) return null;
      final raw = res['products'];
      final list = raw is List
          ? raw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      list.sort((a, b) {
        final ta = asDate(a['updatedAt'] ?? a['createdAt']);
        final tb = asDate(b['updatedAt'] ?? b['createdAt']);
        if (ta == null && tb == null) return 0;
        if (ta == null) return 1;
        if (tb == null) return -1;
        return tb.compareTo(ta);
      });
      products = list;
      refreshing = false;
      notifyListeners();
      return null;
    } on SupplierApiException catch (e) {
      if (seq != _sessionSeq) return null;
      refreshing = false;
      notifyListeners();
      return e.message;
    } catch (_) {
      if (seq != _sessionSeq) return null;
      refreshing = false;
      notifyListeners();
      return 'تعذر تحديث المنتجات. حاول مرة أخرى.';
    }
  }

  Future<void> _fetchRates() async {
    try {
      final snap = await api.db.collection('config').doc('settings').get();
      final d = snap.data() ?? const <String, dynamic>{};
      final r = asMap(d['rates']);
      final sar = firstNonZero([d['sarRate'], r['sarSouth'], r['sar'], 413]);
      final usd = firstNonZero([d['usdRate'], r['usdSouth'], r['usd'], 1600]);
      rates = ExchangeRates(
        sar: sar > 0 ? sar : 413,
        usd: usd > 0 ? usd : 1600,
      );
      notifyListeners();
    } catch (_) {
      // نُبقي المعدلات الافتراضية عند فشل القراءة.
    }
  }

  void _startNotifications() {
    _notifSub?.cancel();
    _notifSub = null;
    _notifInitialized = false;
    _notificationsQuery();
  }

  void _notificationsQuery() {
    // الاستعلام بقيد userId مطلوب ليسمح به قواعد Firestore للمستخدم نفسه.
    _notifSub = api.db
        .collection('notifications')
        .where('userId', isEqualTo: uid)
        .limit(200)
        .snapshots()
        .listen(
      (snap) {
        final list = <Map<String, dynamic>>[];
        for (final doc in snap.docs) {
          final d = doc.data();
          if ((d['type'] ?? '') == 'supplier_rpc') continue;
          list.add(<String, dynamic>{...d, 'id': doc.id});
        }
        list.sort((a, b) {
          final ta = asDate(a['createdAt']);
          final tb = asDate(b['createdAt']);
          if (ta == null && tb == null) return 0;
          if (ta == null) return 1;
          if (tb == null) return -1;
          return tb.compareTo(ta);
        });

        final firstSnapshot = !_notifInitialized;
        if (firstSnapshot) {
          for (final n in list) {
            _seenNotificationIds.add((n['id'] ?? '').toString());
          }
          _notifInitialized = true;
        } else {
          for (final n in list) {
            final id = (n['id'] ?? '').toString();
            if (id.isEmpty || _seenNotificationIds.contains(id)) continue;
            _seenNotificationIds.add(id);
            if ((n['type'] ?? '') == 'supplier_stock' && n['read'] != true) {
              liveAlert.value = n;
            }
          }
        }
        notifications = list;
        notifyListeners();
      },
      onError: (_) {
        // نتجاهل أخطاء الاستماع؛ تبقى المنتجات قابلة للتحديث.
      },
    );
  }

  Future<void> markNotificationRead(String id) async {
    if (id.isEmpty) return;
    notifications = notifications.map((n) {
      if ((n['id'] ?? '').toString() != id) return n;
      return <String, dynamic>{...n, 'read': true};
    }).toList(growable: false);
    notifyListeners();
    try {
      await api.db.collection('notifications').doc(id).update(
        <String, dynamic>{'read': true, 'readAt': FieldValue.serverTimestamp()},
      );
    } catch (_) {
      // لا نعكس القراءة المحلية إذا فشل التحديث.
    }
  }

  Future<void> markAllNotificationsRead() async {
    final unread = notifications
        .where((n) => n['read'] != true && (n['id'] ?? '').toString().isNotEmpty)
        .toList(growable: false);
    for (final n in unread) {
      await markNotificationRead((n['id'] ?? '').toString());
    }
  }

  Future<String?> saveProduct(String productId, Map<String, dynamic> patch) async {
    try {
      final safePatch = Map<String, dynamic>.from(patch);
      if (!canEditPricing) {
        for (final key in restrictedPricingKeys) {
          safePatch.remove(key);
        }
      }
      if (safePatch.isEmpty) {
        return 'لا توجد تعديلات مسموح بها لهذا الحساب.';
      }
      final res = await api.call('update_product', <String, dynamic>{
        'productId': productId,
        'patch': safePatch,
      });
      final p = res['product'];
      if (p is Map) {
        final updated = Map<String, dynamic>.from(p);
        updated['id'] = productId;
        final idx = products.indexWhere((x) => (x['id'] ?? '').toString() == productId);
        final next = List<Map<String, dynamic>>.from(products);
        if (idx >= 0) {
          next[idx] = updated;
        } else {
          next.insert(0, updated);
        }
        products = next;
        notifyListeners();
      }
      return null;
    } on SupplierApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'تعذر حفظ التعديلات. حاول مرة أخرى.';
    }
  }

  Future<String?> requestAccess({
    required String supplierId,
    required String phone,
    required String note,
  }) async {
    try {
      await api.call('request_access', <String, dynamic>{
        'supplierId': supplierId,
        'phone': phone,
        'note': note,
      });
      accessRequested = true;
      notifyListeners();
      return null;
    } on SupplierApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'تعذر إرسال طلب الربط. حاول مرة أخرى.';
    }
  }

  Future<Map<String, dynamic>> adminList() {
    return api.call('admin_list');
  }

  Future<String?> adminCreateAccount({
    required String supplierId,
    required String password,
    String phone = '',
    String email = '',
  }) async {
    try {
      final res = await api.call('admin_create_account', <String, dynamic>{
        'supplierId': supplierId,
        'phone': phone.trim(),
        'email': email.trim(),
        'password': password,
      });
      return null;
    } on SupplierApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'تعذر إنشاء الحساب. حاول مرة أخرى.';
    }
  }

  Future<String?> adminResetPassword({
    required String uid,
    required String password,
  }) async {
    try {
      await api.call('admin_reset_password', <String, dynamic>{
        'uid': uid,
        'password': password,
      });
      return null;
    } on SupplierApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'تعذر تغيير كلمة المرور. حاول مرة أخرى.';
    }
  }

  Future<String?> adminApprove({
    required String uid,
    required String supplierId,
  }) async {
    try {
      await api.call('admin_approve', <String, dynamic>{
        'uid': uid,
        'supplierId': supplierId,
      });
      return null;
    } on SupplierApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'تعذر اعتماد الطلب. حاول مرة أخرى.';
    }
  }

  Future<String?> adminRevoke(String uid) async {
    try {
      await api.call('admin_revoke', <String, dynamic>{'uid': uid});
      return null;
    } on SupplierApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'تعذر إلغاء الربط. حاول مرة أخرى.';
    }
  }

  Future<void> retry() async {
    if (!FirebaseBootstrap.ready || _api == null) {
      status = SupplierStatus.boot;
      dataError = null;
      notifyListeners();
      await start();
      return;
    }
    final u = api.auth.currentUser;
    if (u == null) {
      status = SupplierStatus.signedOut;
      notifyListeners();
      return;
    }
    _sessionSeq++;
    final seq = _sessionSeq;
    _cancelSession();
    user = u;
    uid = u.uid;
    email = (u.email ?? '').trim();
    status = SupplierStatus.loading;
    dataError = null;
    notifyListeners();
    await _loadSession(seq);
  }

  Future<String?> signIn(String email, String password) async {
    if (signingIn) return null;
    signingIn = true;
    authError = null;
    notifyListeners();
    try {
      await api.signIn(email, password);
      return null;
    } on FirebaseAuthException catch (e) {
      final msg = _authMessage(e.code);
      authError = msg;
      return msg;
    } catch (_) {
      const msg = 'تعذر تسجيل الدخول. تحقق من الاتصال بالإنترنت.';
      authError = msg;
      return msg;
    } finally {
      signingIn = false;
      notifyListeners();
    }
  }

  Future<String?> sendPasswordReset(String email) async {
    try {
      await api.sendPasswordReset(email);
      return null;
    } on FirebaseAuthException catch (e) {
      return _authMessage(e.code);
    } catch (_) {
      return 'تعذر إرسال رابط الاستعادة. حاول مرة أخرى.';
    }
  }

  static String _authMessage(String code) {
    switch (code) {
      case 'invalid-email':
        return 'صيغة البريد الإلكتروني غير صحيحة.';
      case 'user-disabled':
        return 'هذا الحساب موقوف. تواصل مع إدارة CHIZEN.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
      case 'too-many-requests':
        return 'محاولات كثيرة. انتظر قليلاً ثم حاول مجدداً.';
      case 'network-request-failed':
        return 'تعذر الاتصال بالإنترنت. تحقق من الشبكة.';
      default:
        return 'تعذر تسجيل الدخول. تحقق من البيانات وحاول مجدداً.';
    }
  }

  Future<void> signOut() async {
    try {
      await api.signOut();
    } catch (_) {}
  }

  void _cancelSession() {
    _notifSub?.cancel();
    _notifSub = null;
    _notifInitialized = false;
    _seenNotificationIds.clear();
    liveAlert.value = null;
    refreshing = false;
  }

  void _clearUser() {
    user = null;
    uid = '';
    email = '';
    phone = '';
    role = '';
    isAdmin = false;
    linked = false;
    supplier = null;
    supplierOptions = <Map<String, dynamic>>[];
    products = <Map<String, dynamic>>[];
    notifications = <Map<String, dynamic>>[];
    accessRequested = false;
    refreshing = false;
  }

  @override
  void dispose() {
    _sessionSeq++;
    _authSub?.cancel();
    _cancelSession();
    liveAlert.dispose();
    super.dispose();
  }
}

/// نطاق الوصول لحالة التطبيق داخل شجرة الواجهات.
class SupplierScope extends InheritedNotifier<SupplierController> {
  const SupplierScope({
    super.key,
    required SupplierController controller,
    required super.child,
  }) : super(notifier: controller);

  static SupplierController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SupplierScope>();
    return scope!.notifier!;
  }

  static SupplierController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<SupplierScope>();
    return scope!.notifier!;
  }
}
