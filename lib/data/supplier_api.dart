import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'login_identity.dart';

/// خطأ صادر من خادم الموردين (Supplier API) مع رمز ورسالة عربية جاهزة للعرض.
class SupplierApiException implements Exception {
  SupplierApiException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

/// عميل RPC آمن لتطبيق الموردين.
///
/// لا يكتب هذا العميل أي منتج مباشرة إلى Firestore (لأن القواعد تمنع ذلك).
/// بدلاً من ذلك ينشئ طلباً في مجموعة `notifications` (المسموح للمستخدم
/// المسجّل بالإنشاء فيها) ويستمع إلى نتيجة الطلب التي يكتبها خادم
/// `supplier-api` العامل بـ Admin SDK بعد التحقق من رمز Firebase ID Token.
class SupplierApi {
  SupplierApi({FirebaseAuth? auth, FirebaseFirestore? db})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  FirebaseAuth get auth => _auth;
  FirebaseFirestore get db => _db;
  User? get currentUser => _auth.currentUser;

  static const Duration _timeout = Duration(seconds: 25);

  /// تنفيذ عملية على الخادم وإرجاع نتيجة JSON.
  Future<Map<String, dynamic>> call(
    String op, [
    Map<String, dynamic> payload = const <String, dynamic>{},
  ]) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw SupplierApiException(
        'unauthenticated',
        'يجب تسجيل الدخول أولاً.',
      );
    }

    final String token;
    try {
      token = (await user.getIdToken()) ?? '';
    } catch (_) {
      throw SupplierApiException(
        'unauthenticated',
        'تعذر تحديث جلسة الدخول. أعد تسجيل الدخول.',
      );
    }
    if (token.isEmpty) {
      throw SupplierApiException(
        'unauthenticated',
        'جلسة الدخول غير صالحة. أعد تسجيل الدخول.',
      );
    }

    final ref = _db.collection('notifications').doc();
    try {
      await ref.set(<String, dynamic>{
        'type': 'supplier_rpc',
        'userId': user.uid,
        'op': op,
        'payload': payload,
        'idToken': token,
        'status': 'pending',
        'ok': null,
        'result': null,
        'error': null,
        'read': false,
        'client': 'supplier-flutter',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw SupplierApiException(
        'network',
        'تعذر إرسال الطلب إلى الخادم. تحقق من الاتصال بالإنترنت وحاول مجدداً.',
      );
    }

    final completer = Completer<Map<String, dynamic>>();
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? sub;
    Timer? timer;

    void finishError(SupplierApiException err) {
      if (!completer.isCompleted) completer.completeError(err);
    }

    sub = ref.snapshots().listen(
      (snap) {
        if (completer.isCompleted) return;
        final data = snap.data();
        if (data == null) return;
        final status = (data['status'] ?? '').toString();
        if (status == 'done') {
          final ok = data['ok'] == true;
          final rawResult = data['result'];
          if (ok) {
            if (!completer.isCompleted) {
              completer.complete(
                rawResult is Map
                    ? Map<String, dynamic>.from(rawResult)
                    : <String, dynamic>{},
              );
            }
          } else {
            final err = data['error'];
            final code = err is Map ? (err['code'] ?? 'failed').toString() : 'failed';
            final msg = err is Map
                ? (err['message'] ?? 'تعذر تنفيذ العملية.').toString()
                : 'تعذر تنفيذ العملية.';
            finishError(SupplierApiException(code, msg));
          }
        } else if (status == 'expired') {
          finishError(SupplierApiException(
            'timeout',
            'انتهت مهلة الطلب قبل المعالجة. حاول مرة أخرى.',
          ));
        }
      },
      onError: (Object e) {
        finishError(SupplierApiException(
          'network',
          'انقطع الاتصال بالخادم أثناء انتظار النتيجة. حاول مرة أخرى.',
        ));
      },
    );

    timer = Timer(_timeout, () {
      finishError(SupplierApiException(
        'timeout',
        'لم يستجب خادم الموردين خلال الوقت المتوقع. تأكد من تشغيل الخدمة ثم أعد المحاولة.',
      ));
    });

    try {
      return await completer.future;
    } finally {
      timer.cancel();
      await sub.cancel();
    }
  }

  /// تسجيل الدخول برقم الجوال (يُحوَّل لبريد داخلي) أو بالبريد الإلكتروني.
  Future<UserCredential> signIn(String identity, String password) {
    return _auth.signInWithEmailAndPassword(
      email: supplierLoginEmail(identity),
      password: password,
    );
  }

  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> signOut() => _auth.signOut();
}
