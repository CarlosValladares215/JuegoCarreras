import 'package:flutter/material.dart';

import 'data/lap_store.dart';
import 'logic/race_controller.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    FormulaUnoApp(
      controller: RaceController(store: SqliteLapStore()),
    ),
  );
}

class FormulaUnoApp extends StatelessWidget {
  const FormulaUnoApp({
    super.key,
    required this.controller,
    this.carViewer,
  });

  final RaceController controller;
  final Widget? carViewer;

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF0E1118);
    const surface = Color(0xFF171C26);
    const primary = Color(0xFFE10600);

    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: primary,
      onPrimary: Colors.white,
      surface: bg,
      surfaceContainerLow: const Color(0xFF131822),
      surfaceContainer: surface,
      surfaceContainerHighest: const Color(0xFF212836),
    );

    return MaterialApp(
      title: 'Formula Uno',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: bg,
        appBarTheme: const AppBarTheme(
          backgroundColor: bg,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardTheme(
          color: surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFF262E3E)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF2A3346)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFF2A3346)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: primary, width: 1.5),
          ),
        ),
      ),
      home: HomeScreen(controller: controller, carViewer: carViewer),
    );
  }
}
