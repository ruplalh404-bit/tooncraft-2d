import 'package:flutter/material.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ToonCraftApp());
}

class ToonCraftApp extends StatelessWidget {
  const ToonCraftApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ToonCraft 2D',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF12121A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFFB703),
          secondary: Color(0xFF00E5FF),
          surface: Color(0xFF1C1C28),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF161622),
          elevation: 0,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
