import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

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
  static const Duration _tokenTimeout = Duration(seconds: 12);
  static const Duration _nativeWriteTimeout = Duration(seconds: 5);

  /// مشروع Firebase وقاعدة Firestore (نفس مشروع تطبيق CHIZEN).
  static const String _projectId = 'cheezan-app';
  static const String _restDocumentsBase =
      'https://firestore.googleapis.com/v1/projects/$_projectId/databases/(default)/documents';

  /// إذا فشلت الكتابة عبر Firestore SDK الأصلي (تعليق/انقطاع) ننتقل تلقائياً
  /// إلى REST المباشر عبر HTTPS، ونبقى عليه لبقية الجلسة.
  bool _preferRest = false;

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
      token = (await user.getIdToken().timeout(_tokenTimeout)) ?? '';
    } on TimeoutException {
      throw SupplierApiException(
        'timeout',
        'تأخر تجهيز جلسة الدخول. تحقق من الاتصال ثم أعد المحاولة.',
      );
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

    if (_preferRest) {
      return _callViaRest(op, payload, token, user.uid);
    }
    try {
      return await _callViaFirestoreSdk(op, payload, token, user.uid);
    } on _NativeTransportException {
      // Firestore SDK لم يؤكد الكتابة (شبكة/تعليق) — نكمل عبر REST مباشرة.
      _preferRest = true;
      return _callViaRest(op, payload, token, user.uid);
    }
  }

  Map<String, dynamic> _rpcDocFields(
    String op,
    Map<String, dynamic> payload,
    String token,
    String uid,
    String client,
    DateTime now,
  ) {
    final ts = now.toUtc().toIso8601String();
    return <String, dynamic>{
      'type': <String, dynamic>{'stringValue': 'supplier_rpc'},
      'userId': <String, dynamic>{'stringValue': uid},
      'op': <String, dynamic>{'stringValue': op},
      'payload': _encodeValue(payload),
      'idToken': <String, dynamic>{'stringValue': token},
      'status': <String, dynamic>{'stringValue': 'pending'},
      'ok': <String, dynamic>{'nullValue': null},
      'result': <String, dynamic>{'nullValue': null},
      'error': <String, dynamic>{'nullValue': null},
      'read': <String, dynamic>{'booleanValue': false},
      'client': <String, dynamic>{'stringValue': client},
      'createdAt': <String, dynamic>{'timestampValue': ts},
      'updatedAt': <String, dynamic>{'timestampValue': ts},
    };
  }

  Future<Map<String, dynamic>> _callViaFirestoreSdk(
    String op,
    Map<String, dynamic> payload,
    String token,
    String uid,
  ) async {
    final ref = _db.collection('notifications').doc();
    try {
      await ref
          .set(<String, dynamic>{
            'type': 'supplier_rpc',
            'userId': uid,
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
          })
          .timeout(_nativeWriteTimeout);
    } on TimeoutException {
      throw const _NativeTransportException();
    } catch (_) {
      throw const _NativeTransportException();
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
      _preferRest = true;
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

  /// مسار REST مباشر لنفس آلية RPC (نفس مجموعة notifications ونفس قواعد Firestore).
  Future<Map<String, dynamic>> _callViaRest(
    String op,
    Map<String, dynamic> payload,
    String token,
    String uid,
  ) async {
    final client = http.Client();
    try {
      final body = jsonEncode(<String, dynamic>{
        'fields': _rpcDocFields(
          op,
          payload,
          token,
          uid,
          'supplier-flutter-rest',
          DateTime.now(),
        ),
      });
      http.Response createRes;
      try {
        createRes = await client
            .post(
              Uri.parse('$_restDocumentsBase/notifications'),
              headers: <String, String>{
                'Authorization': 'Bearer $token',
                'Content-Type': 'application/json',
              },
              body: body,
            )
            .timeout(const Duration(seconds: 12));
      } catch (_) {
        throw SupplierApiException(
          'network',
          'تعذر إرسال الطلب إلى الخادم. تحقق من الاتصال بالإنترنت وحاول مجدداً.',
        );
      }
      if (createRes.statusCode != 200) {
        if (createRes.statusCode == 401 || createRes.statusCode == 403) {
          throw SupplierApiException(
            'permission-denied',
            'انتهت صلاحية جلسة الدخول. أعد تسجيل الدخول وحاول مجدداً.',
          );
        }
        throw SupplierApiException(
          'network',
          'تعذر إرسال الطلب إلى الخادم. تحقق من الاتصال بالإنترنت وحاول مجدداً.',
        );
      }
      String docName = '';
      try {
        final created = jsonDecode(createRes.body);
        if (created is Map && created['name'] is String) {
          docName = (created['name'] as String).trim();
        }
      } catch (_) {
        docName = '';
      }
      if (docName.isEmpty) {
        throw SupplierApiException(
          'network',
          'تعذر قراءة رد الخادم. حاول مجدداً.',
        );
      }

      final deadline = DateTime.now().add(_timeout);
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 900));
        if (DateTime.now().isAfter(deadline)) break;
        http.Response getRes;
        try {
          getRes = await client.get(
            Uri.parse('https://firestore.googleapis.com/v1/$docName'),
            headers: <String, String>{'Authorization': 'Bearer $token'},
          ).timeout(const Duration(seconds: 8));
        } catch (_) {
          continue;
        }
        if (getRes.statusCode == 404) continue;
        if (getRes.statusCode != 200) continue;
        dynamic decoded;
        try {
          decoded = jsonDecode(getRes.body);
        } catch (_) {
          continue;
        }
        if (decoded is! Map) continue;
        final rawFields = decoded['fields'];
        if (rawFields is! Map) continue;
        final fields = Map<String, dynamic>.from(rawFields);
        final status = _decodeValue(fields['status']);
        if (status == 'done') {
          final ok = _decodeValue(fields['ok']) == true;
          if (ok) {
            final result = _decodeValue(fields['result']);
            return result is Map
                ? Map<String, dynamic>.from(result)
                : <String, dynamic>{};
          }
          final err = _decodeValue(fields['error']);
          var code = 'failed';
          var message = 'تعذر تنفيذ العملية.';
          if (err is Map) {
            code = (err['code'] ?? 'failed').toString();
            message = (err['message'] ?? message).toString();
          }
          throw SupplierApiException(code, message);
        }
        if (status == 'expired') {
          throw SupplierApiException(
            'timeout',
            'انتهت مهلة الطلب قبل المعالجة. حاول مرة أخرى.',
          );
        }
      }
      throw SupplierApiException(
        'timeout',
        'لم يستجب خادم الموردين خلال الوقت المتوقع. تأكد من تشغيل الخدمة ثم أعد المحاولة.',
      );
    } finally {
      client.close();
    }
  }

  static Map<String, dynamic> _encodeValue(dynamic value) {
    if (value == null) return <String, dynamic>{'nullValue': null};
    if (value is bool) return <String, dynamic>{'booleanValue': value};
    if (value is int) return <String, dynamic>{'integerValue': value.toString()};
    if (value is double) {
      if (value.isNaN || value.isInfinite) {
        return <String, dynamic>{'nullValue': null};
      }
      return <String, dynamic>{'doubleValue': value};
    }
    if (value is String) return <String, dynamic>{'stringValue': value};
    if (value is List) {
      return <String, dynamic>{
        'arrayValue': <String, dynamic>{
          'values': value.map(_encodeValue).toList(growable: false),
        },
      };
    }
    if (value is Map) {
      final fields = <String, dynamic>{};
      value.forEach((k, v) {
        fields[k.toString()] = _encodeValue(v);
      });
      return <String, dynamic>{
        'mapValue': <String, dynamic>{'fields': fields},
      };
    }
    return <String, dynamic>{'stringValue': value.toString()};
  }

  static dynamic _decodeValue(dynamic raw) {
    if (raw is! Map) return raw;
    if (raw.containsKey('nullValue')) return null;
    if (raw.containsKey('booleanValue')) return raw['booleanValue'];
    if (raw.containsKey('integerValue')) {
      return int.tryParse(raw['integerValue'].toString()) ?? 0;
    }
    if (raw.containsKey('doubleValue')) {
      return double.tryParse(raw['doubleValue'].toString()) ?? 0;
    }
    if (raw.containsKey('stringValue')) return raw['stringValue'];
    if (raw.containsKey('timestampValue')) return raw['timestampValue'];
    if (raw.containsKey('mapValue')) {
      final mv = raw['mapValue'];
      final fields = mv is Map ? mv['fields'] : null;
      final out = <String, dynamic>{};
      if (fields is Map) {
        fields.forEach((k, v) {
          out[k.toString()] = _decodeValue(v);
        });
      }
      return out;
    }
    if (raw.containsKey('arrayValue')) {
      final av = raw['arrayValue'];
      final values = av is Map ? av['values'] : null;
      if (values is List) {
        return values.map(_decodeValue).toList(growable: false);
      }
      return <dynamic>[];
    }
    return null;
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

/// فشل نقل عبر Firestore SDK الأصلي (وليس خطأ منطقياً من الخادم) → ننتقل لـ REST.
class _NativeTransportException implements Exception {
  const _NativeTransportException();
}
