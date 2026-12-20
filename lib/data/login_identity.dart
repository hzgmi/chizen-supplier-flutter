/// تحويل هوية دخول المورد (رقم الجوال أو البريد) إلى البريد الداخلي
/// المستخدم في Firebase Auth. نفس المنطق مطبّق في خادم supplier-api (normPhone).
library;

/// نطاق البريد الداخلي المشتق من رقم الجوال.
const String kSupplierLoginDomain = 'supplier.chizen.app';

/// تطبيع رقم الجوال اليمني/الدولي إلى أرقام فقط بنفس منطق الخادم.
String normalizeSupplierPhone(String raw) {
  var s = raw.replaceAll(RegExp(r'\D'), '');
  if (s.startsWith('00967')) {
    s = s.substring(5);
  } else if (s.startsWith('967') && s.length > 9) {
    s = s.substring(3);
  }
  if (s.startsWith('0') && s.length > 9) s = s.substring(1);
  return s;
}

/// هل المدخل بريد إلكتروني؟
bool isSupplierEmailIdentity(String identity) => identity.contains('@');

/// بريد الدخول الفعلي: البريد كما هو، أو رقم الجوال + النطاق الداخلي.
String supplierLoginEmail(String identity) {
  final v = identity.trim();
  if (isSupplierEmailIdentity(v)) return v.toLowerCase();
  final phone = normalizeSupplierPhone(v);
  return '$phone@$kSupplierLoginDomain';
}

/// هل هذا بريد داخلي مشتق من رقم جوال (يُخفى عن المستخدم)؟
bool isSyntheticSupplierEmail(String email) {
  return email.trim().toLowerCase().endsWith('@$kSupplierLoginDomain');
}
