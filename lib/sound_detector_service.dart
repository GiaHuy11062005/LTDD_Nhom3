import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:noise_meter/noise_meter.dart';
import 'package:permission_handler/permission_handler.dart';

/// Dịch vụ xử lý cảm biến âm thanh, xin quyền Micro, phát còi và rung cảnh báo
class SoundDetectorService {
  NoiseMeter? _noiseMeter;
  StreamSubscription<NoiseReading>? _noiseSubscription;
  final FlutterRingtonePlayer _ringtonePlayer = FlutterRingtonePlayer();
  Timer? _vibrationTimer;

  bool _isMonitoring = false;
  bool get isMonitoring => _isMonitoring;

  /// Xin quyền Micro và bắt đầu lắng nghe âm thanh môi trường
  Future<bool> startMonitoring({
    required void Function(double meanDecibel) onDecibelData,
    required void Function(Object error) onError,
  }) async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      return false;
    }

    try {
      _noiseMeter ??= NoiseMeter();
      _noiseSubscription = _noiseMeter!.noise.listen(
            (NoiseReading reading) {
          onDecibelData(reading.meanDecibel);
        },
        onError: onError,
      );
      _isMonitoring = true;
      return true;
    } catch (e) {
      debugPrint('Lỗi khởi tạo cảm biến âm thanh: $e');
      _isMonitoring = false;
      return false;
    }
  }

  /// Dừng lắng nghe cảm biến và tắt còi + rung
  Future<void> stopMonitoring() async {
    await _noiseSubscription?.cancel();
    _noiseSubscription = null;
    _isMonitoring = false;
    await stopAlarm();
  }

  /// Kích hoạt âm thanh còi báo động và rung điện thoại liên tục theo nhịp
  Future<void> triggerAlarm() async {
    _startVibrationPattern();
    await _ringtonePlayer.playAlarm(
      looping: true,
      volume: 1.0,
      asAlarm: true,
    );
  }

  /// Rung phản hồi xúc giác liên tục mỗi 800ms khi thông báo cảnh báo kích hoạt
  void _startVibrationPattern() {
    _vibrationTimer?.cancel();
    HapticFeedback.vibrate();
    _vibrationTimer = Timer.periodic(const Duration(milliseconds: 800), (_) {
      HapticFeedback.heavyImpact();
      HapticFeedback.vibrate();
    });
  }

  /// Tắt còi báo động và dừng rung
  Future<void> stopAlarm() async {
    _vibrationTimer?.cancel();
    _vibrationTimer = null;
    await _ringtonePlayer.stop();
  }

  /// Giải phóng tài nguyên khi thoát màn hình
  Future<void> dispose() async {
    await stopMonitoring();
  }
}