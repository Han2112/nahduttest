import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/detection_model.dart';

// ─── Konstanta Firestore ──────────────────────────────────────────────────────

const String _collectionDetections = 'detections';
const String _collectionStatus = 'helmet_status';
const String _defaultDeviceId = 'helmet_001';

// ─── FirebaseService ──────────────────────────────────────────────────────────

/// Service untuk membaca data dari Firebase Firestore.
///
/// Data sudah ditulis otomatis oleh [MqttService] setiap kali
/// ESP32 mengirim deteksi atau status via MQTT.
///
/// FirebaseService hanya bertugas MEMBACA data untuk ditampilkan
/// di dashboard.
///
/// Cara pakai:
/// ```dart
/// final firebaseService = FirebaseService();
///
/// // Stream riwayat deteksi (realtime, otomatis update)
/// firebaseService.detectionsStream().listen((list) {
///   // list berisi List<DetectionModel>
/// });
///
/// // Stream status helm terkini
/// firebaseService.helmetStatusStream().listen((status) {
///   // status berisi HelmetStatusModel atau null
/// });
/// ```
class FirebaseService {
  FirebaseService({
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  // ─── Deteksi ────────────────────────────────────────────────────────────────

  /// Stream riwayat deteksi terbaru, otomatis update real-time.
  ///
  /// [limit] jumlah maksimal data yang ditampilkan (default 50).
  Stream<List<DetectionModel>> detectionsStream({int limit = 50}) {
    return _firestore
        .collection(_collectionDetections)
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return DetectionModel.fromFirestore(
          doc.data(),
        );
      }).toList();
    });
  }

  /// Stream deteksi yang difilter berdasarkan jenis suara.
  ///
  /// [type] bisa: `'horn'` atau `'siren'`.
  Stream<List<DetectionModel>> detectionsByTypeStream({
    required String type,
    int limit = 50,
  }) {
    return _firestore
        .collection(_collectionDetections)
        .where('type', isEqualTo: type)
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        return DetectionModel.fromFirestore(doc.data());
      }).toList();
    });
  }

  /// Ambil total jumlah deteksi per jenis (untuk statistik dashboard).
  ///
  /// Return contoh: `{'horn': 12, 'siren': 5}`
  Future<Map<String, int>> detectionCountByType() async {
    try {
      final snapshot = await _firestore.collection(_collectionDetections).get();

      final counts = <String, int>{'horn': 0, 'siren': 0};

      for (final doc in snapshot.docs) {
        final type = doc.data()['type'] as String?;
        if (type == 'horn') counts['horn'] = (counts['horn'] ?? 0) + 1;
        if (type == 'siren') counts['siren'] = (counts['siren'] ?? 0) + 1;
      }

      return counts;
    } catch (e) {
      return {'horn': 0, 'siren': 0};
    }
  }

  /// Ambil deteksi dalam rentang waktu tertentu.
  Future<List<DetectionModel>> detectionsByDateRange({
    required DateTime from,
    required DateTime to,
  }) async {
    try {
      final snapshot = await _firestore
          .collection(_collectionDetections)
          .where('timestamp', isGreaterThanOrEqualTo: from.toIso8601String())
          .where('timestamp', isLessThanOrEqualTo: to.toIso8601String())
          .orderBy('timestamp', descending: true)
          .get();

      return snapshot.docs.map((doc) {
        return DetectionModel.fromFirestore(doc.data());
      }).toList();
    } catch (e) {
      return [];
    }
  }

  /// Hapus semua riwayat deteksi (untuk tombol "Reset Riwayat").
  Future<void> clearAllDetections() async {
    try {
      final snapshot = await _firestore.collection(_collectionDetections).get();

      final batch = _firestore.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (e) {
      // Gagal hapus — tidak perlu crash app.
    }
  }

  // ─── Status Helm ─────────────────────────────────────────────────────────────

  /// Stream status helm terkini, otomatis update real-time.
  ///
  /// Mengembalikan `null` jika helm belum pernah mengirim status.
  Stream<HelmetStatusModel?> helmetStatusStream({
    String deviceId = _defaultDeviceId,
  }) {
    return _firestore
        .collection(_collectionStatus)
        .doc(deviceId)
        .snapshots()
        .map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return HelmetStatusModel.fromMqttJson(doc.data()!);
    });
  }

  /// Cek apakah helm sedang online.
  ///
  /// Dianggap online jika `lastSeen` kurang dari [thresholdSeconds] detik lalu.
  Future<bool> isHelmetOnline({
    String deviceId = _defaultDeviceId,
    int thresholdSeconds = 15,
  }) async {
    try {
      final doc =
          await _firestore.collection(_collectionStatus).doc(deviceId).get();

      if (!doc.exists || doc.data() == null) return false;

      final lastSeenStr = doc.data()!['lastSeen'] as String?;
      if (lastSeenStr == null) return false;

      final lastSeen = DateTime.parse(lastSeenStr);
      final diff = DateTime.now().difference(lastSeen).inSeconds;

      return diff <= thresholdSeconds;
    } catch (e) {
      return false;
    }
  }
}
