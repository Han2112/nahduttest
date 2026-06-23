import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'services/firebase_service.dart';
import 'services/mqtt_service.dart';
import 'splash_screen.dart';

// ─── Objek Global ─────────────────────────────────────────────────────────────
// Bisa diakses dari halaman manapun dengan cara:
// import 'package:driving_aid_deaf/main.dart';

final mqttService = MqttService();
final firebaseService = FirebaseService();

// ─── Entry Point ──────────────────────────────────────────────────────────────

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Init Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // 2. Konek MQTT → otomatis simpan ke Firestore setiap ada deteksi
  await mqttService.connect();

  // 3. Jalankan app
  runApp(const MyApp());
}

// ─── Root App ─────────────────────────────────────────────────────────────────

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Driving Aid',
      debugShowCheckedModeBanner: false,
      home: const SplashScreen(),
    );
  }
}
