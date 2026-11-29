import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/auth/auth_gate.dart';
import 'widgets/app_nav.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Firebase chỉ dùng cho "Đăng nhập bằng Google". Dữ liệu lưu ở SQL Server qua API.
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    debugPrint('Firebase init lỗi (chỉ ảnh hưởng đăng nhập Google): $e');
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()..init()),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()..init()),
      ],
      child: const QLChiTieuNhomApp(),
    ),
  );
}

class QLChiTieuNhomApp extends StatelessWidget {
  const QLChiTieuNhomApp({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>(); // đổi sáng / tối thì dựng lại theme
    return MaterialApp(
      title: 'QL Chi Tiêu Nhóm',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.current,
      navigatorKey: appNavigatorKey,
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AuthGate(),
    );
  }
}
