import 'package:flutter/material.dart';

import 'models/city_mode.dart';
import 'screens/map_home_screen.dart';

void main() {
  runApp(const DeslotaApp());
}

class DeslotaApp extends StatelessWidget {
  const DeslotaApp({super.key});

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xff162f52);
    const orange = Color(0xfff58a1f);
    const cream = Color(0xfff5ecdf);

    return MaterialApp(
      title: 'Deslota',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: orange,
          brightness: Brightness.light,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: cream,
        appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: Colors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: cream,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xffeadfce)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: orange, width: 2),
          ),
        ),
      ),
      home: const MapHomeScreen(initialCity: TransitCity.rioCopacabana),
    );
  }
}
