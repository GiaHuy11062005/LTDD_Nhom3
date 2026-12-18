/// Mô hình lưu trữ thông tin một sự cố âm thanh vượt ngưỡng kèm phân loại tác nhân
class SoundEvent {
  final DateTime timestamp;
  final double decibel;
  final double threshold;
  final String suspectedSource;
  final double? baselineDecibel;

  const SoundEvent({
    required this.timestamp,
    required this.decibel,
    required this.threshold,
    required this.suspectedSource,
    this.baselineDecibel,
  });

  /// Độ chênh lệch tăng thêm so với mức nền môi trường (nếu đã đo nền)
  double? get increaseFromBaseline =>
      baselineDecibel == null ? null : decibel - baselineDecibel!;

  /// Phân loại tác nhân gây tiếng ồn dựa trên cường độ âm thanh (dB)
  static String classifySource(double db) {
    if (db < 50) {
      return 'Tiếng thì thầm / Nhiễu nền nhẹ';
    } else if (db < 70) {
      return 'Trò chuyện bình thường / Tiếng bước chân';
    } else if (db < 90) {
      return 'Vỗ tay lớn / Tiếng hét / Gõ cửa mạnh';
    } else {
      return 'Va đập mạnh / Còi báo động / Vỡ kính';
    }
  }

  /// Định dạng giờ:phút:giây (VD: 14:05:09)
  String get formattedTime {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}