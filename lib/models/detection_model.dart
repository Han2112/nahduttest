/// Model data untuk setiap event deteksi suara dari helm ESP32.
/// Struktur ini merepresentasikan JSON yang dikirim ESP32 via MQTT.
///
/// Contoh JSON dari ESP32:
/// ```json
/// {
///   "type": "horn",
///   "direction": "left",
///   "confidence": 0.85
/// }
/// ```
class DetectionModel {
  final String type;
  final String direction;
  final double confidence;
  final DateTime timestamp;

  const DetectionModel({
    required this.type,
    required this.direction,
    required this.confidence,
    required this.timestamp,
  });

  // ─── Factory Constructors ───────────────────────────────────────────────────

  /// Buat dari JSON yang diterima MQTT (dari ESP32).
  factory DetectionModel.fromMqttJson(Map<String, dynamic> json) {
    return DetectionModel(
      type: json['type'] as String? ?? 'unknown',
      direction: json['direction'] as String? ?? 'both',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      timestamp: DateTime.now(),
    );
  }

  /// Buat dari dokumen Firestore.
  factory DetectionModel.fromFirestore(Map<String, dynamic> data) {
    return DetectionModel(
      type: data['type'] as String? ?? 'unknown',
      direction: data['direction'] as String? ?? 'both',
      confidence: (data['confidence'] as num?)?.toDouble() ?? 0.0,
      timestamp: data['timestamp'] != null
          ? DateTime.parse(data['timestamp'] as String)
          : DateTime.now(),
    );
  }

  // ─── Serialization ──────────────────────────────────────────────────────────

  /// Konversi ke Map untuk disimpan ke Firestore.
  Map<String, dynamic> toFirestore() {
    return {
      'type': type,
      'direction': direction,
      'confidence': confidence,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  // ─── Helper Getters ─────────────────────────────────────────────────────────

  /// Apakah deteksi ini adalah klakson.
  bool get isHorn => type == 'horn';

  /// Apakah deteksi ini adalah sirine.
  bool get isSiren => type == 'siren';

  /// Apakah suara dari kiri.
  bool get isLeft => direction == 'left';

  /// Apakah suara dari kanan.
  bool get isRight => direction == 'right';

  /// Confidence dalam persen (0–100).
  int get confidencePercent => (confidence * 100).round();

  @override
  String toString() {
    return 'DetectionModel(type: $type, direction: $direction, '
        'confidence: $confidence, timestamp: $timestamp)';
  }
}

/// Model data untuk status helm yang dikirim secara berkala dari ESP32.
///
/// Contoh JSON dari ESP32:
/// ```json
/// {
///   "deviceId": "helmet_001",
///   "uptime": 12345,
///   "freeHeap": 45000,
///   "rssi": -65,
///   "detectionEnabled": true,
///   "motorDuty": 80
/// }
/// ```
class HelmetStatusModel {
  final String deviceId;
  final int uptimeSeconds;
  final int freeHeapBytes;
  final int rssi;
  final bool detectionEnabled;
  final int motorDuty;
  final DateTime receivedAt;

  const HelmetStatusModel({
    required this.deviceId,
    required this.uptimeSeconds,
    required this.freeHeapBytes,
    required this.rssi,
    required this.detectionEnabled,
    required this.motorDuty,
    required this.receivedAt,
  });

  factory HelmetStatusModel.fromMqttJson(Map<String, dynamic> json) {
    return HelmetStatusModel(
      deviceId: json['deviceId'] as String? ?? 'unknown',
      uptimeSeconds: json['uptime'] as int? ?? 0,
      freeHeapBytes: json['freeHeap'] as int? ?? 0,
      rssi: json['rssi'] as int? ?? 0,
      detectionEnabled: json['detectionEnabled'] as bool? ?? true,
      motorDuty: json['motorDuty'] as int? ?? 80,
      receivedAt: DateTime.now(),
    );
  }

  /// Kekuatan sinyal WiFi dalam kategori teks.
  String get signalStrength {
    if (rssi >= -50) return 'Sangat Kuat';
    if (rssi >= -65) return 'Kuat';
    if (rssi >= -75) return 'Sedang';
    return 'Lemah';
  }

  /// Uptime dalam format jam:menit:detik.
  String get uptimeFormatted {
    final hours = uptimeSeconds ~/ 3600;
    final minutes = (uptimeSeconds % 3600) ~/ 60;
    final seconds = uptimeSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  @override
  String toString() {
    return 'HelmetStatusModel(deviceId: $deviceId, rssi: $rssi, '
        'detectionEnabled: $detectionEnabled)';
  }
}
