import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'core/navigation/app_routes.dart';
import 'core/navigation/route_generator.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CurioCortexApp());
}

class CurioCortexApp extends StatelessWidget {
  const CurioCortexApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CurioCortex',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      initialRoute: AppRoutes.splash,
      onGenerateRoute: RouteGenerator.generateRoute,
    );
  }
}
