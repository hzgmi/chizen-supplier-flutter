import 'package:flutter/material.dart';

import 'app/app.dart';
import 'core/build_info.dart';
import 'core/diag.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Diag.init('CHIZEN Supplier — $kBuildTag');
  runApp(const ChizenSupplierApp());
}
