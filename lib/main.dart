import 'package:material_ui/material_ui.dart';
import 'sound_security_screen.dart';

void main() {
  runApp(const SoundSecurityApp());
}

class SoundSecurityApp extends StatelessWidget {
  const SoundSecurityApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Cảm Biến Âm Thanh An Ninh',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const SoundSecurityScreen(),
    );
  }
}