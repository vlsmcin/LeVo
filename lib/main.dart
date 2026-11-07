import 'package:flutter/material.dart';

import 'screens/home_screen.dart';

void main() {
  runApp(const DeslotaApp());
}

class DeslotaApp extends StatelessWidget {
  const DeslotaApp({super.key});

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xff0f172a);
    const sky = Color(0xff0ea5e9);

    return MaterialApp(
      title: 'Deslota',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: sky,
          brightness: Brightness.light,
          surface: const Color(0xfff8fafc),
        ),
        scaffoldBackgroundColor: const Color(0xffeef2f7),
        appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: Colors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xffeef2f7),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xffdde4ee)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: sky, width: 2),
          ),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
