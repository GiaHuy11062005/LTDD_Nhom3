import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'sound_event.dart';
import 'sound_detector_service.dart';

class SoundSecurityScreen extends StatefulWidget {
  const SoundSecurityScreen({super.key});

  @override
  State<SoundSecurityScreen> createState() => _SoundSecurityScreenState();
}

class _SoundSecurityScreenState extends State<SoundSecurityScreen> {
  static const int _calibrationDurationSec = 5;

  final SoundDetectorService _detectorService = SoundDetectorService();
  final List<SoundEvent> _eventLogs = [];

  int _selectedTabIndex = 0;
  bool _isMonitoring = false;
  bool _isAlarmTriggered = false;
  double _currentDecibel = 0.0;
  double _thresholdDecibel = 75.0;
  String _currentSuspectedSource = 'Chưa thu tín hiệu';
  DateTime? _lastTriggerTime;

  // Đo môi trường nền trước khi giám sát
  bool _isCalibrating = false;
  int _calibrationRemainingSec = 0;
  double? _baselineDecibel;
  final List<double> _calibrationSamples = [];
  Timer? _calibrationTimer;

  // Xác nhận vượt ngưỡng liên tục vài giây mới cảnh báo (tránh báo động giả)
  int _confirmDurationSec = 3;
  DateTime? _exceedStartTime;
  double _exceedElapsedSec = 0.0;

  Future<void> _startOrCancelCalibration() async {
    if (_isCalibrating) {
      await _cancelCalibration();
      return;
    }

    if (_isMonitoring) {
      await _detectorService.stopMonitoring();
      if (!mounted) return;
      setState(() {
        _isMonitoring = false;
        _isAlarmTriggered = false;
        _exceedStartTime = null;
        _exceedElapsedSec = 0.0;
      });
    }

    _calibrationSamples.clear();
    final started = await _detectorService.startMonitoring(
      onDecibelData: _handleDecibelReading,
      onError: _handleSensorError,
    );

    if (!mounted) return;

    if (!started) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng cấp quyền Micro để đo môi trường nền!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isCalibrating = true;
      _calibrationRemainingSec = _calibrationDurationSec;
      _currentSuspectedSource = 'Đang đo độ ồn nền môi trường...';
    });

    _calibrationTimer?.cancel();
    _calibrationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_calibrationRemainingSec <= 1) {
        timer.cancel();
        _finishCalibration();
      } else {
        setState(() {
          _calibrationRemainingSec--;
        });
      }
    });
  }

  Future<void> _cancelCalibration() async {
    _calibrationTimer?.cancel();
    _calibrationTimer = null;
    await _detectorService.stopMonitoring();
    if (!mounted) return;
    setState(() {
      _isCalibrating = false;
      _calibrationRemainingSec = 0;
      _currentDecibel = 0.0;
      _currentSuspectedSource = 'Đã hủy đo môi trường';
    });
  }

  Future<void> _finishCalibration() async {
    _calibrationTimer?.cancel();
    _calibrationTimer = null;
    await _detectorService.stopMonitoring();
    if (!mounted) return;

    final avgDb = _calibrationSamples.isNotEmpty
        ? _calibrationSamples.reduce((a, b) => a + b) /
            _calibrationSamples.length
        : _currentDecibel;
    final suggestedThreshold = (avgDb + 15.0).clamp(40.0, 110.0).roundToDouble();

    setState(() {
      _isCalibrating = false;
      _calibrationRemainingSec = 0;
      _baselineDecibel = avgDb;
      _thresholdDecibel = suggestedThreshold;
      _currentDecibel = avgDb;
      _currentSuspectedSource =
          'Đã đo nền: ${avgDb.toStringAsFixed(1)} dB • Sẵn sàng giám sát';
    });

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: Colors.teal.shade700,
          content: Text(
            'Đo môi trường xong: trung bình ${avgDb.toStringAsFixed(1)} dB. '
            'Gợi ý ngưỡng cảnh báo: ${suggestedThreshold.toInt()} dB.',
          ),
        ),
      );
  }

  Future<void> _toggleMonitoring() async {
    if (_isCalibrating) {
      await _cancelCalibration();
    }

    if (_isMonitoring) {
      await _detectorService.stopMonitoring();
      if (!mounted) return;
      setState(() {
        _isMonitoring = false;
        _isAlarmTriggered = false;
        _exceedStartTime = null;
        _exceedElapsedSec = 0.0;
        _currentDecibel = 0.0;
        _currentSuspectedSource = 'Hệ thống đang tạm dừng';
      });
      return;
    }

    final started = await _detectorService.startMonitoring(
      onDecibelData: _handleDecibelReading,
      onError: _handleSensorError,
    );

    if (!mounted) return;

    if (!started) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng cấp quyền Micro để cảm biến âm thanh hoạt động!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _isMonitoring = true;
      _isAlarmTriggered = false;
      _exceedStartTime = null;
      _exceedElapsedSec = 0.0;
      _currentSuspectedSource = 'Đang phân tích âm thanh...';
    });
  }

  void _handleDecibelReading(double decibel) {
    if (!mounted || decibel.isNaN || decibel.isInfinite) return;

    final clampedDb = decibel.clamp(0.0, 120.0);

    // Nếu đang ở chế độ đo môi trường nền: chỉ thu thập mẫu, không cảnh báo
    if (_isCalibrating) {
      _calibrationSamples.add(clampedDb);
      setState(() {
        _currentDecibel = clampedDb;
        _currentSuspectedSource =
            'Đang lấy mẫu môi trường (${_calibrationRemainingSec}s)...';
      });
      return;
    }

    final detectedSource = SoundEvent.classifySource(clampedDb);
    final currentTime = DateTime.now();

    if (clampedDb >= _thresholdDecibel) {
      _exceedStartTime ??= currentTime;
      final elapsed =
          currentTime.difference(_exceedStartTime!).inMilliseconds / 1000.0;

      // Chỉ cảnh báo khi duy trì vượt ngưỡng liên tục đủ số giây xác nhận
      if (elapsed >= _confirmDurationSec) {
        final canLogNewEvent = _lastTriggerTime == null ||
            currentTime.difference(_lastTriggerTime!).inSeconds >= 3;

        if (canLogNewEvent) {
          _lastTriggerTime = currentTime;
          final newEvent = SoundEvent(
            timestamp: currentTime,
            decibel: clampedDb,
            threshold: _thresholdDecibel,
            suspectedSource: detectedSource,
            baselineDecibel: _baselineDecibel,
          );

          setState(() {
            _currentDecibel = clampedDb;
            _currentSuspectedSource = detectedSource;
            _exceedElapsedSec = _confirmDurationSec.toDouble();
            _isAlarmTriggered = true;
            _eventLogs.insert(0, newEvent);
          });

          _detectorService.triggerAlarm();

          final increaseText = _baselineDecibel == null
              ? ''
              : ' (tăng +${(clampedDb - _baselineDecibel!).clamp(0.0, 120.0).toStringAsFixed(1)} dB so với nền)';

          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 4),
                backgroundColor: Colors.red.shade800,
                behavior: SnackBarBehavior.floating,
                content: Text(
                  'CẢNH BÁO ${clampedDb.toStringAsFixed(1)} dB$increaseText!\n'
                  'Duy trì ≥ ${_confirmDurationSec}s • Tác nhân: $detectedSource',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                action: SnackBarAction(
                  label: 'TẮT CÒI',
                  textColor: Colors.yellowAccent,
                  onPressed: _acknowledgeAlarm,
                ),
              ),
            );
          return;
        }
      }

      setState(() {
        _currentDecibel = clampedDb;
        _currentSuspectedSource = detectedSource;
        _exceedElapsedSec = elapsed.clamp(0.0, _confirmDurationSec.toDouble());
      });
    } else {
      // Âm thanh giảm dưới ngưỡng -> hủy bộ đếm xác nhận (không báo động giả)
      setState(() {
        _currentDecibel = clampedDb;
        _currentSuspectedSource = detectedSource;
        _exceedStartTime = null;
        _exceedElapsedSec = 0.0;
      });
    }
  }

  void _handleSensorError(Object error) {
    _calibrationTimer?.cancel();
    _calibrationTimer = null;
    _detectorService.stopMonitoring();
    if (!mounted) return;
    setState(() {
      _isMonitoring = false;
      _isCalibrating = false;
      _exceedStartTime = null;
      _exceedElapsedSec = 0.0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Lỗi đọc dữ liệu Micro: $error'),
        backgroundColor: Colors.red,
      ),
    );
  }

  Future<void> _acknowledgeAlarm() async {
    await _detectorService.stopAlarm();
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _isAlarmTriggered = false;
      _exceedStartTime = null;
      _exceedElapsedSec = 0.0;
    });
  }

  @override
  void dispose() {
    _calibrationTimer?.cancel();
    _detectorService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isConfirming = _exceedStartTime != null && !_isAlarmTriggered;
    final statusColor = _isAlarmTriggered
        ? Colors.red
        : (_isCalibrating
            ? Colors.indigo
            : (isConfirming
                ? Colors.orange.shade800
                : (_isMonitoring ? Colors.teal : Colors.blueGrey)));

    final pages = [
      _buildMonitorTab(statusColor, isConfirming),
      _buildLogsTab(),
      _buildInfoTab(statusColor),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nhóm 3 • Cảm Biến Âm Thanh'),
        centerTitle: true,
        backgroundColor: statusColor,
        foregroundColor: Colors.white,
        actions: const [
          _LiveClockBadge(),
        ],
      ),
      body: SafeArea(child: pages[_selectedTabIndex]),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedTabIndex,
        selectedItemColor: statusColor,
        onTap: (index) {
          setState(() {
            _selectedTabIndex = index;
          });
        },
        items: [
          const BottomNavigationBarItem(
            icon: Icon(Icons.graphic_eq),
            label: 'Giám sát',
          ),
          BottomNavigationBarItem(
            icon: Badge(
              isLabelVisible: _eventLogs.isNotEmpty,
              label: Text('${_eventLogs.length}'),
              child: const Icon(Icons.history),
            ),
            label: 'Nhật ký',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.tune),
            label: 'Tham chiếu',
          ),
        ],
      ),
    );
  }

  Widget _buildMonitorTab(Color statusColor, bool isConfirming) {
    final deltaDb = _baselineDecibel == null
        ? null
        : _currentDecibel - _baselineDecibel!;

    return ListView(
      padding: const EdgeInsets.all(14.0),
      children: [
        // 1. Thẻ Đo Môi Trường Nền & Đo Lường Trực Tiếp (đưa lên trên cùng)
        Card(
          elevation: 4,
          color: _isAlarmTriggered ? Colors.red.shade50 : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: statusColor, width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Thanh đo môi trường nền gọn gàng ở đầu thẻ đo lường
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.surround_sound,
                        size: 20,
                        color: _isCalibrating ? Colors.indigo : statusColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _baselineDecibel == null
                                  ? 'Môi trường nền: Chưa đo'
                                  : 'Nền môi trường: ${_baselineDecibel!.toStringAsFixed(1)} dB',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            if (deltaDb != null && _isMonitoring)
                              Text(
                                deltaDb > 0.5
                                    ? 'Ô nhiễm tăng: +${deltaDb.toStringAsFixed(1)} dB so với nền'
                                    : 'Mức ồn ổn định so với nền',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: deltaDb >= 15
                                      ? Colors.red.shade700
                                      : Colors.teal.shade700,
                                ),
                              )
                            else
                              const Text(
                                'Đo nền trước để biết mức ồn tăng thêm',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        onPressed: _startOrCancelCalibration,
                        icon: Icon(
                          _isCalibrating ? Icons.close : Icons.analytics,
                          size: 16,
                        ),
                        label: Text(
                          _isCalibrating
                              ? 'Đo... ${_calibrationRemainingSec}s'
                              : 'Đo nền (${_calibrationDurationSec}s)',
                          style: const TextStyle(fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor:
                              _isCalibrating ? Colors.red : Colors.indigo,
                          side: BorderSide(
                            color: _isCalibrating ? Colors.red : Colors.indigo,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Icon(
                  _isAlarmTriggered
                      ? Icons.warning_amber_rounded
                      : (_isCalibrating
                          ? Icons.radar
                          : (_isMonitoring ? Icons.mic : Icons.mic_off)),
                  size: 46,
                  color: statusColor,
                ),
                const SizedBox(height: 4),
                Text(
                  '${_currentDecibel.toStringAsFixed(1)} dB',
                  style: TextStyle(
                    fontSize: 42,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha(30),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Tác nhân: $_currentSuspectedSource',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: statusColor,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (_currentDecibel / 120.0).clamp(0.0, 1.0),
                    minHeight: 11,
                    color: statusColor,
                    backgroundColor: Colors.grey.shade300,
                  ),
                ),
                if (isConfirming) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.hourglass_top,
                          size: 16, color: Colors.orange.shade800),
                      const SizedBox(width: 6),
                      Text(
                        'Đang xác nhận ồn liên tục: '
                        '${_exceedElapsedSec.toStringAsFixed(1)}s / ${_confirmDurationSec}s',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.orange.shade800,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // 2. Thẻ Cài Đặt Ngưỡng & Thời Gian Xác Nhận
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Ngưỡng kích hoạt báo động:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Chip(
                      label: Text(
                        '${_thresholdDecibel.toInt()} dB',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      backgroundColor: statusColor,
                    ),
                  ],
                ),
                Slider(
                  value: _thresholdDecibel,
                  min: 40,
                  max: 110,
                  divisions: 70,
                  activeColor: statusColor,
                  label: '${_thresholdDecibel.toInt()} dB',
                  onChanged: (value) {
                    setState(() {
                      _thresholdDecibel = value;
                    });
                  },
                ),
                const Text(
                  'Chọn nhanh theo môi trường:',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildPresetChip('Yên tĩnh (55 dB)', 55, statusColor),
                    _buildPresetChip('Trong phòng (75 dB)', 75, statusColor),
                    _buildPresetChip('Ngoài trời (90 dB)', 90, statusColor),
                  ],
                ),
                const Divider(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Duy trì vượt ngưỡng để báo:',
                      style: TextStyle(fontSize: 12, color: Colors.black87),
                    ),
                    Wrap(
                      spacing: 6,
                      children: [2, 3, 5].map((sec) {
                        final selected = _confirmDurationSec == sec;
                        return ChoiceChip(
                          label: Text('${sec}s'),
                          selected: selected,
                          selectedColor: statusColor.withAlpha(45),
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) {
                            setState(() {
                              _confirmDurationSec = sec;
                              _exceedStartTime = null;
                              _exceedElapsedSec = 0.0;
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3. Hàng Nút Điều Khiển Giám Sát & Tắt Còi
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _toggleMonitoring,
                icon: Icon(_isMonitoring ? Icons.stop : Icons.play_arrow),
                label: Text(
                  _isMonitoring ? 'Dừng Giám Sát' : 'Bắt Đầu Giám Sát',
                  style: const TextStyle(fontSize: 16),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor:
                      _isMonitoring ? Colors.orange.shade800 : Colors.teal,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            if (_isAlarmTriggered) ...[
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _acknowledgeAlarm,
                icon: const Icon(Icons.volume_off),
                label: const Text('Tắt Còi'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red,
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 18,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildPresetChip(String label, double value, Color activeColor) {
    final isSelected = _thresholdDecibel.toInt() == value.toInt();
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: activeColor.withAlpha(45),
      onSelected: (_) {
        setState(() {
          _thresholdDecibel = value;
        });
      },
    );
  }

  Widget _buildLogsTab() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Sự cố đã ghi nhận (${_eventLogs.length})',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (_eventLogs.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() => _eventLogs.clear()),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Xóa tất cả'),
                ),
            ],
          ),
          const Divider(),
          Expanded(
            child: _eventLogs.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_outline,
                            size: 48, color: Colors.grey),
                        SizedBox(height: 8),
                        Text(
                          'Chưa có sự cố âm thanh nào vượt ngưỡng.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: _eventLogs.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final event = _eventLogs[index];
                      final increase = event.increaseFromBaseline;
                      final baselineInfo = increase == null
                          ? ''
                          : ' • Tăng +${increase.clamp(0.0, 120.0).toStringAsFixed(1)} dB so với nền';

                      return ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Colors.redAccent,
                          child: Icon(
                            Icons.notifications_active,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          '${event.decibel.toStringAsFixed(1)} dB • ${event.suspectedSource}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'Ngưỡng: ${event.threshold.toInt()} dB$baselineInfo',
                        ),
                        trailing: Text(
                          event.formattedTime,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoTab(Color statusColor) {
    final referenceLevels = [
      ('Dưới 50 dB', 'Tiếng thì thầm / Nhiễu nền nhẹ', Icons.volume_mute),
      (
        '50 – 69 dB',
        'Trò chuyện bình thường / Tiếng bước chân',
        Icons.record_voice_over,
      ),
      (
        '70 – 89 dB',
        'Vỗ tay lớn / Tiếng hét / Gõ cửa mạnh',
        Icons.volume_up,
      ),
      (
        'Từ 90 dB trở lên',
        'Va đập mạnh / Còi báo động / Vỡ kính',
        Icons.campaign,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        Card(
          child: ListTile(
            leading: Icon(Icons.security, color: statusColor, size: 32),
            title: const Text(
              'Dự án: Cảm Biến Âm Thanh An Ninh',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text(
              'Nhóm 3 • Thư viện cảm biến: noise_meter, permission_handler, flutter_ringtone_player',
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'Thang đo phân loại tác nhân theo cường độ (dB)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...referenceLevels.map(
          (item) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(item.$3, color: statusColor),
              title: Text(
                item.$1,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(item.$2),
            ),
          ),
        ),
      ],
    );
  }
}

/// Widget đồng hồ tách riêng để cập nhật mỗi giây mà không rebuild toàn màn hình
class _LiveClockBadge extends StatefulWidget {
  const _LiveClockBadge();

  @override
  State<_LiveClockBadge> createState() => _LiveClockBadgeState();
}

class _LiveClockBadgeState extends State<_LiveClockBadge> {
  late final Timer _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _now = DateTime.now();
        });
      }
    });
  }

  String get _formattedClock {
    final h = _now.hour.toString().padLeft(2, '0');
    final m = _now.minute.toString().padLeft(2, '0');
    final s = _now.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12.0),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.black26,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            _formattedClock,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}
