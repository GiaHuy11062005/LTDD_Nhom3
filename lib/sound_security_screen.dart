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
  final SoundDetectorService _detectorService = SoundDetectorService();
  final List<SoundEvent> _eventLogs = [];

  int _selectedTabIndex = 0;
  bool _isMonitoring = false;
  bool _isAlarmTriggered = false;
  double _currentDecibel = 0.0;
  double _thresholdDecibel = 75.0;
  String _currentSuspectedSource = 'Chưa thu tín hiệu';
  DateTime? _lastTriggerTime;

  late Timer _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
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

  Future<void> _toggleMonitoring() async {
    if (_isMonitoring) {
      await _detectorService.stopMonitoring();
      if (!mounted) return;
      setState(() {
        _isMonitoring = false;
        _isAlarmTriggered = false;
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
      _currentSuspectedSource = 'Đang phân tích âm thanh...';
    });
  }

  void _handleDecibelReading(double decibel) {
    if (!mounted || decibel.isNaN || decibel.isInfinite) return;

    final clampedDb = decibel.clamp(0.0, 120.0);
    final detectedSource = SoundEvent.classifySource(clampedDb);

    setState(() {
      _currentDecibel = clampedDb;
      _currentSuspectedSource = detectedSource;
    });

    if (clampedDb >= _thresholdDecibel) {
      final currentTime = DateTime.now();
      final canLogNewEvent = _lastTriggerTime == null ||
          currentTime.difference(_lastTriggerTime!).inSeconds >= 3;

      if (canLogNewEvent) {
        _lastTriggerTime = currentTime;
        final newEvent = SoundEvent(
          timestamp: currentTime,
          decibel: clampedDb,
          threshold: _thresholdDecibel,
          suspectedSource: detectedSource,
        );

        setState(() {
          _isAlarmTriggered = true;
          _eventLogs.insert(0, newEvent);
        });

        _detectorService.triggerAlarm();

        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 4),
              backgroundColor: Colors.red.shade800,
              behavior: SnackBarBehavior.floating,
              content: Text(
                'CẢNH BÁO ${clampedDb.toStringAsFixed(1)} dB!\nTác nhân: $detectedSource',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              action: SnackBarAction(
                label: 'TẮT CÒI',
                textColor: Colors.yellowAccent,
                onPressed: _acknowledgeAlarm,
              ),
            ),
          );
      }
    }
  }

  void _handleSensorError(Object error) {
    if (!mounted) return;
    setState(() {
      _isMonitoring = false;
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
    });
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _detectorService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _isAlarmTriggered
        ? Colors.red
        : (_isMonitoring ? Colors.teal : Colors.blueGrey);

    final pages = [
      _buildMonitorTab(statusColor),
      _buildLogsTab(),
      _buildInfoTab(statusColor),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nhóm 3 • Cảm Biến Âm Thanh'),
        centerTitle: true,
        backgroundColor: statusColor,
        foregroundColor: Colors.white,
        actions: [
          Padding(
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
          ),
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

  Widget _buildMonitorTab(Color statusColor) {
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        Card(
          elevation: 4,
          color: _isAlarmTriggered ? Colors.red.shade50 : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: statusColor, width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isAlarmTriggered
                      ? Icons.warning_amber_rounded
                      : (_isMonitoring ? Icons.mic : Icons.mic_off),
                  size: 52,
                  color: statusColor,
                ),
                const SizedBox(height: 6),
                Text(
                  '${_currentDecibel.toStringAsFixed(1)} dB',
                  style: TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (_currentDecibel / 120.0).clamp(0.0, 1.0),
                    minHeight: 12,
                    color: statusColor,
                    backgroundColor: Colors.grey.shade300,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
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
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildPresetChip('Yên tĩnh (55 dB)', 55, statusColor),
                    _buildPresetChip('Trong phòng (75 dB)', 75, statusColor),
                    _buildPresetChip('Ngoài trời (90 dB)', 90, statusColor),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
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
                  padding: const EdgeInsets.symmetric(vertical: 15),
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
                    vertical: 15,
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
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final event = _eventLogs[index];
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
                  subtitle:
                  Text('Ngưỡng cài đặt: ${event.threshold.toInt()} dB'),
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
      ('50 – 69 dB', 'Trò chuyện bình thường / Tiếng bước chân', Icons.record_voice_over),
      ('70 – 89 dB', 'Vỗ tay lớn / Tiếng hét / Gõ cửa mạnh', Icons.volume_up),
      ('Từ 90 dB trở lên', 'Va đập mạnh / Còi báo động / Vỡ kính', Icons.campaign),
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