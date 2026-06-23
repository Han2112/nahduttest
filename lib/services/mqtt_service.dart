import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import '../models/detection_model.dart';

// ─── Konstanta MQTT ───────────────────────────────────────────────────────────

const String _mqttHost = '11c79f361dc44060ac6ded52ea12108f.s1.eu.hivemq.cloud';
const int _mqttPort = 8883;
const String _mqttUsername = 'esp32';
const String _mqttPassword = 'Esp32';
const String _mqttClientId = 'flutter_driving_aid';

const String _topicDetection = 'drivingaid/helm/detection';
const String _topicStatus = 'drivingaid/helm/status';
const String _topicConfig = 'drivingaid/app/config';

// ─── Konstanta Firestore ──────────────────────────────────────────────────────
// Sesuai dengan collection yang dipakai di dashboard_screen.dart

const String _collectionEvents = 'events';
const String _collectionStatus = 'helmet_status';

// ─── Enum Status Koneksi ──────────────────────────────────────────────────────

enum MqttConnectionStatus {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

// ─── MqttService ─────────────────────────────────────────────────────────────

/// Service yang menghubungkan HiveMQ Cloud dengan Firebase Firestore.
///
/// Alur kerja:
/// ```
/// ESP32 → HiveMQ → [MqttService] → Firebase Firestore (collection: events)
///                                          ↓
///                                   DashboardScreen membaca realtime
/// ```
class MqttService {
  MqttService({
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  // ─── Internal State ─────────────────────────────────────────────────────────

  MqttServerClient? _client;
  Timer? _reconnectTimer;
  bool _isDisposed = false;

  // ─── Stream Controllers ─────────────────────────────────────────────────────

  final _connectionStatusController =
      StreamController<MqttConnectionStatus>.broadcast();

  final _detectionController = StreamController<DetectionModel>.broadcast();

  final _helmetStatusController =
      StreamController<HelmetStatusModel>.broadcast();

  // ─── Public Streams ─────────────────────────────────────────────────────────

  /// Stream status koneksi MQTT.
  Stream<MqttConnectionStatus> get connectionStatusStream =>
      _connectionStatusController.stream;

  /// Stream setiap deteksi baru yang diterima dari helm.
  Stream<DetectionModel> get detectionStream => _detectionController.stream;

  /// Stream status helm terbaru.
  Stream<HelmetStatusModel> get helmetStatusStream =>
      _helmetStatusController.stream;

  /// Status koneksi saat ini.
  MqttConnectionStatus get currentStatus => _currentStatus;
  MqttConnectionStatus _currentStatus = MqttConnectionStatus.disconnected;

  /// Apakah sedang terhubung ke broker.
  bool get isConnected =>
      _client?.connectionStatus?.state == MqttConnectionState.connected;

  // ─── Connect ────────────────────────────────────────────────────────────────

  /// Memulai koneksi ke HiveMQ Cloud.
  Future<void> connect() async {
    if (_isDisposed) return;

    _updateStatus(MqttConnectionStatus.connecting);

    _client = MqttServerClient.withPort(
      _mqttHost,
      _mqttClientId,
      _mqttPort,
    );

    _configureClient(_client!);

    try {
      final result = await _client!.connect(_mqttUsername, _mqttPassword);

      if (result?.state == MqttConnectionState.connected) {
        _updateStatus(MqttConnectionStatus.connected);
        _subscribeToTopics();
        _listenToMessages();
      } else {
        _handleConnectionFailure('State tidak connected: ${result?.state}');
      }
    } catch (e) {
      _handleConnectionFailure('Exception saat connect: $e');
    }
  }

  // ─── Disconnect ─────────────────────────────────────────────────────────────

  /// Memutus koneksi dan membersihkan semua resource.
  void disconnect() {
    _isDisposed = true;
    _reconnectTimer?.cancel();
    _client?.disconnect();
    _updateStatus(MqttConnectionStatus.disconnected);
  }

  // ─── Publish ke ESP32 ───────────────────────────────────────────────────────

  /// Kirim konfigurasi motor PWM ke helm ESP32.
  /// [duty] harus antara 40–180 (sesuai batas di firmware).
  void sendMotorDuty(int duty) {
    final clampedDuty = duty.clamp(40, 180);
    _publish(
      topic: _topicConfig,
      payload: {'motorPwmDuty': clampedDuty},
    );
  }

  /// Aktifkan atau nonaktifkan deteksi suara di helm.
  void sendDetectionEnabled({required bool enabled}) {
    _publish(
      topic: _topicConfig,
      payload: {'detectionEnabled': enabled},
    );
  }

  /// Tes motor getar helm.
  /// [side] bisa: 'left', 'right', atau 'both'.
  void sendMotorTest(String side) {
    assert(
      ['left', 'right', 'both'].contains(side),
      'side harus salah satu dari: left, right, both',
    );
    _publish(
      topic: _topicConfig,
      payload: {'testMotor': side},
    );
  }

  // ─── Private: Konfigurasi Client ────────────────────────────────────────────

  void _configureClient(MqttServerClient client) {
    client
      ..secure = true
      ..keepAlivePeriod = 60
      ..connectTimeoutPeriod = 12000
      ..autoReconnect = false
      ..logging(on: false);

    client.connectionMessage = MqttConnectMessage()
        .withClientIdentifier(_mqttClientId)
        .withWillQos(MqttQos.atLeastOnce)
        .startClean();

    client.onDisconnected = _onDisconnected;
    client.onConnected = _onConnected;
    client.onSubscribed = _onSubscribed;
  }

  // ─── Private: Subscribe Topics ──────────────────────────────────────────────

  void _subscribeToTopics() {
    _client?.subscribe(_topicDetection, MqttQos.atLeastOnce);
    _client?.subscribe(_topicStatus, MqttQos.atLeastOnce);
  }

  // ─── Private: Listen Messages ───────────────────────────────────────────────

  void _listenToMessages() {
    _client?.updates?.listen((messages) {
      for (final message in messages) {
        final topic = message.topic;
        final payload = message.payload as MqttPublishMessage;
        final rawJson = MqttPublishPayload.bytesToStringAsString(
          payload.payload.message,
        );
        _handleIncomingMessage(topic: topic, rawJson: rawJson);
      }
    });
  }

  void _handleIncomingMessage({
    required String topic,
    required String rawJson,
  }) {
    try {
      final json = jsonDecode(rawJson) as Map<String, dynamic>;

      if (topic == _topicDetection) {
        _handleDetectionMessage(json);
      } else if (topic == _topicStatus) {
        _handleStatusMessage(json);
      }
    } catch (e) {
      _log('Gagal parse pesan dari topic $topic: $e');
    }
  }

  // ─── Private: Handle Detection ───────────────────────────────────────────────

  void _handleDetectionMessage(Map<String, dynamic> json) {
    final detection = DetectionModel.fromMqttJson(json);

    // Emit ke stream untuk kebutuhan lain.
    if (!_detectionController.isClosed) {
      _detectionController.add(detection);
    }

    // Simpan ke Firestore collection 'events' dengan format
    // yang sesuai dengan dashboard_screen.dart.
    _saveEventToFirestore(detection);
  }

  Future<void> _saveEventToFirestore(DetectionModel detection) async {
    try {
      await _firestore.collection(_collectionEvents).add({
        // Field sesuai yang dibaca dashboard_screen.dart
        'direction':
            detection.direction.toUpperCase(), // "LEFT", "RIGHT", "CENTER"
        'type': detection.type.toUpperCase(), // "HORN", "SIREN"
        'confidence': detection.confidence,
        'created_at':
            FieldValue.serverTimestamp(), // untuk orderBy di dashboard
      });
    } catch (e) {
      _log('Gagal simpan event ke Firestore: $e');
    }
  }

  // ─── Private: Handle Status ──────────────────────────────────────────────────

  void _handleStatusMessage(Map<String, dynamic> json) {
    final status = HelmetStatusModel.fromMqttJson(json);

    if (!_helmetStatusController.isClosed) {
      _helmetStatusController.add(status);
    }

    _saveStatusToFirestore(status);
  }

  Future<void> _saveStatusToFirestore(HelmetStatusModel status) async {
    try {
      await _firestore.collection(_collectionStatus).doc(status.deviceId).set({
        'deviceId': status.deviceId,
        'uptimeSeconds': status.uptimeSeconds,
        'freeHeapBytes': status.freeHeapBytes,
        'rssi': status.rssi,
        'detectionEnabled': status.detectionEnabled,
        'motorDuty': status.motorDuty,
        // Field tambahan untuk dashboard
        'is_connected': true,
        'is_on': status.detectionEnabled,
        'battery_level': 100, // ESP32 tidak punya baterai, default 100
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      _log('Gagal simpan status ke Firestore: $e');
    }
  }

  // ─── Private: Publish ────────────────────────────────────────────────────────

  void _publish({
    required String topic,
    required Map<String, dynamic> payload,
  }) {
    if (!isConnected) {
      _log('Tidak bisa publish: belum terhubung ke broker.');
      return;
    }

    try {
      final builder = MqttClientPayloadBuilder()
        ..addString(jsonEncode(payload));

      _client?.publishMessage(
        topic,
        MqttQos.atLeastOnce,
        builder.payload!,
      );
    } catch (e) {
      _log('Gagal publish ke $topic: $e');
    }
  }

  // ─── Private: Callbacks ──────────────────────────────────────────────────────

  void _onConnected() {
    _log('Terhubung ke HiveMQ Cloud.');
  }

  void _onDisconnected() {
    _log('Koneksi terputus dari HiveMQ Cloud.');
    if (!_isDisposed) {
      _updateStatus(MqttConnectionStatus.disconnected);
      _scheduleReconnect();
    }
  }

  void _onSubscribed(String topic) {
    _log('Subscribe berhasil: $topic');
  }

  // ─── Private: Reconnect ─────────────────────────────────────────────────────

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () async {
      if (!_isDisposed && !isConnected) {
        _log('Mencoba reconnect...');
        _updateStatus(MqttConnectionStatus.reconnecting);
        await connect();
      }
    });
  }

  void _handleConnectionFailure(String reason) {
    _log('Koneksi gagal: $reason');
    _updateStatus(MqttConnectionStatus.error);
    if (!_isDisposed) _scheduleReconnect();
  }

  // ─── Private: Helpers ────────────────────────────────────────────────────────

  void _updateStatus(MqttConnectionStatus status) {
    _currentStatus = status;
    if (!_connectionStatusController.isClosed) {
      _connectionStatusController.add(status);
    }
  }

  void _log(String message) {
    // ignore: avoid_print
    print('[MqttService] $message');
  }

  // ─── Dispose ────────────────────────────────────────────────────────────────

  /// Bersihkan semua resource. Panggil saat app di-dispose.
  void dispose() {
    disconnect();
    _connectionStatusController.close();
    _detectionController.close();
    _helmetStatusController.close();
  }
}
