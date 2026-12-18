import 'package:flutter_test/flutter_test.dart';

import 'package:nhom3_soundsecuritydemo/main.dart';
import 'package:nhom3_soundsecuritydemo/sound_event.dart';

void main() {
  group('SoundEvent unit tests', () {
    test('Phân loại tác nhân đúng theo cường độ dB', () {
      expect(SoundEvent.classifySource(35), 'Tiếng thì thầm / Nhiễu nền nhẹ');
      expect(
        SoundEvent.classifySource(60),
        'Trò chuyện bình thường / Tiếng bước chân',
      );
      expect(
        SoundEvent.classifySource(80),
        'Vỗ tay lớn / Tiếng hét / Gõ cửa mạnh',
      );
      expect(
        SoundEvent.classifySource(95),
        'Va đập mạnh / Còi báo động / Vỡ kính',
      );
    });

    test('Tính độ tăng so với nền và định dạng thời gian', () {
      final event = SoundEvent(
        timestamp: DateTime(2026, 12, 18, 9, 5, 7),
        decibel: 82.5,
        threshold: 75.0,
        suspectedSource: SoundEvent.classifySource(82.5),
        baselineDecibel: 52.5,
      );

      expect(event.formattedTime, '09:05:07');
      expect(event.increaseFromBaseline, 30.0);
    });
  });

  group('SoundSecurityApp widget tests', () {
    testWidgets('Hiển thị đầy đủ phần đo nền, cài đặt ngưỡng và chuyển tab', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const SoundSecurityApp());

      // Kiểm tra giao diện chính tab Giám sát
      expect(find.text('Nhóm 3 • Cảm Biến Âm Thanh'), findsOneWidget);
      expect(find.text('Môi trường nền: Chưa đo'), findsOneWidget);
      expect(find.text('Đo nền (5s)'), findsOneWidget);
      expect(find.text('0.0 dB'), findsOneWidget);

      // Kiểm tra chọn nhanh ngưỡng môi trường
      await tester.scrollUntilVisible(find.text('Yên tĩnh (55 dB)'), 200);
      await tester.tap(find.text('Yên tĩnh (55 dB)'));
      await tester.pump();
      expect(find.text('55 dB'), findsOneWidget);

      // Kiểm tra chọn thời gian xác nhận ồn liên tục và nút Giám sát
      await tester.scrollUntilVisible(find.text('Bắt Đầu Giám Sát'), 200);
      expect(find.text('2s'), findsOneWidget);
      expect(find.text('3s'), findsOneWidget);
      expect(find.text('5s'), findsOneWidget);
      expect(find.text('Bắt Đầu Giám Sát'), findsOneWidget);

      // Chuyển sang tab Nhật ký
      await tester.tap(find.text('Nhật ký'));
      await tester.pump();
      expect(
        find.text('Chưa có sự cố âm thanh nào vượt ngưỡng.'),
        findsOneWidget,
      );

      // Chuyển sang tab Tham chiếu
      await tester.tap(find.text('Tham chiếu'));
      await tester.pump();
      expect(
        find.text('Thang đo phân loại tác nhân theo cường độ (dB)'),
        findsOneWidget,
      );
    });
  });
}
