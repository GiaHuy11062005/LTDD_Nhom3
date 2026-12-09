TÀI LIỆU HƯỚNG DẪN CÀI ĐẶT VÀ SỬ DỤNG ỨNG DỤNG
Đề tài: Cảm Biến Âm Thanh An Ninh & Phát Hiện Sự Cố
Nhóm thực hiện: Nhóm 3
Tên gói dự án (Package): nhom3_soundsecuritydemo

I. YÊU CẦU HỆ THỐNG VÀ CẤU HÌNH MÔI TRƯỜNG

1. Yêu cầu thiết bị & Phần mềm
- Hệ điều hành máy tính: Windows 10/11 (đã bật chế độ Developer Mode để hỗ trợ liên kết plugin).
- Công cụ phát triển: Flutter SDK (hỗ trợ Dart), Android Studio hoặc Visual Studio Code.
- Thiết bị kiểm thử: Điện thoại Android thật (phiên bản Android 8.0 trở lên, đã bật Gỡ lỗi USB / USB Debugging trong Tùy chọn nhà phát triển) có tích hợp cảm biến Micro và mô-tơ rung.

2. Khai báo quyền hệ thống (AndroidManifest.xml)
   Để ứng dụng truy cập được cảm biến Micro và điều khiển bộ rung phần cứng trên Android, tệp android/app/src/main/AndroidManifest.xml bắt buộc phải khai báo 2 quyền sau ngay phía trên thẻ <application>:
   <uses-permission android:name="android.permission.RECORD_AUDIO" />
   <uses-permission android:name="android.permission.VIBRATE" />

3. Các thư viện phụ thuộc (pubspec.yaml)
   Dự án sử dụng 3 thư viện chuyên dụng từ kho pub.dev kết hợp với thư viện lõi flutter/services.dart:
- noise_meter: Thu tín hiệu sóng âm qua Micro và quy đổi sang cường độ Decibel (dB) theo thời gian thực.
- permission_handler: Kiểm tra và gửi hộp thoại xin cấp quyền Micro trực tiếp lúc chạy ứng dụng (Runtime Permission).
- flutter_ringtone_player: Kích hoạt chuông báo thức mặc định của hệ thống Android ở mức âm lượng tối đa khi phát hiện sự cố.

II. CẤU TRÚC MÃ NGUỒN DỰ ÁN

Toàn bộ mã nguồn nghiệp vụ và giao diện được tổ chức gọn gàng thành 4 tệp độc lập trong thư mục lib/:
- lib/main.dart: Điểm khởi chạy ứng dụng (main()), cấu hình giao diện Material 3, bảng màu chủ đạo và điều hướng vào màn hình chính.
- lib/sound_event.dart: Định nghĩa mô hình dữ liệu sự cố (SoundEvent), định dạng dấu thời gian và hàm phân loại tác nhân gây tiếng ồn (classifySource) dựa trên thang đo dB.
- lib/sound_detector_service.dart: Lớp dịch vụ xử lý phần cứng: xin quyền Micro, đọc luồng dữ liệu dB liên tục, kích hoạt còi báo động và điều khiển nhịp rung cảnh báo (800ms/nhịp).
- lib/sound_security_screen.dart: Màn hình giao diện chính gồm 3 tab điều hướng (BottomNavigationBar), đồng hồ thời gian thực, thẻ đo cường độ dB, thanh điều chỉnh ngưỡng và danh sách nhật ký.

III. HƯỚNG DẪN CÀI ĐẶT VÀ CHẠY ỨNG DỤNG

Bước 1: Tải thư viện và đồng bộ dự án
Kết nối điện thoại Android với máy tính qua cáp USB (chọn Cho phép gỡ lỗi USB trên màn hình điện thoại). Mở cửa sổ Terminal tại thư mục gốc dự án nhom3_soundsecuritydemo và chạy lần lượt các lệnh:
flutter clean
flutter pub get

Bước 2: Biên dịch và cài đặt lên điện thoại thật
Chạy lệnh đóng gói bản độc lập (Release) để cài trực tiếp ứng dụng lên điện thoại:
flutter run --release
(Sau khi quá trình biên dịch hoàn tất và ứng dụng tự động mở trên điện thoại, người dùng có thể rút cáp USB để sử dụng độc lập).

IV. HƯỚNG DẪN SỬ DỤNG CÁC CHỨC NĂNG CHÍNH

Giao diện ứng dụng gồm thanh tiêu đề hiển thị đồng hồ thời gian thực ở góc phải và thanh điều hướng dưới cùng gồm 3 tab chức năng:

1. Tab Giám sát (Màn hình chính)
- Cấp quyền & Bắt đầu giám sát:
    + Nhấn nút Bắt Đầu Giám Sát màu xanh ở phía dưới.
    + Trong lần chạy đầu tiên, hệ thống hiển thị hộp thoại xin quyền ghi âm — chọn Trong khi dùng ứng dụng (While using the app).
    + Ứng dụng chuyển sang trạng thái hoạt động: màn hình hiển thị chỉ số cường độ âm thanh (dB) nhảy liên tục theo môi trường, thanh tiến trình và nhãn Tác nhân dự đoán.
- Thiết lập ngưỡng kích hoạt báo động (40 – 110 dB):
    + Kéo thanh trượt để điều chỉnh mức ngưỡng mong muốn, hoặc bấm vào 3 nút chọn nhanh theo từng không gian:
        * Yên tĩnh (55 dB): Dùng cho thư viện, phòng ngủ, khu vực cần giữ im lặng tuyệt đối.
        * Trong phòng (75 dB): Dùng cho lớp học, văn phòng, phòng làm việc thông thường.
        * Ngoài trời (90 dB): Dùng cho khu vực có nhiều tạp âm giao thông, công trường.
- Xử lý khi có cảnh báo sự cố:
    + Khi âm thanh môi trường vượt mức ngưỡng đã cài đặt, ứng dụng lập tức chuyển sang trạng thái Cảnh báo (màu đỏ), hú còi báo động, rung điện thoại theo nhịp và hiện thông báo nổi kèm tên tác nhân nghi ngờ.
    + Nhấn nút Tắt Còi (hoặc nút TẮT CÒI trên thanh thông báo) để ngắt âm thanh báo động và dừng rung.
    + Nhấn Dừng Giám Sát để tạm ngưng thu tín hiệu từ Micro.

2. Tab Nhật ký (Lịch sử sự cố)
- Tự động ghi lại toàn bộ các lần âm thanh vượt ngưỡng kèm thông tin: mức dB đo được, tác nhân gây tiếng ồn, ngưỡng cài đặt lúc xảy ra và thời gian chính xác (Giờ:Phút:Giây).
- Tích hợp cơ chế khóa lặp thông minh trong 3 giây để tránh ghi trùng nhiều dòng cho cùng một tiếng động kéo dài.
- Nhấn nút Xóa tất cả ở góc trên bên phải để làm sạch danh sách nhật ký khi bắt đầu phiên giám sát mới.

3. Tab Tham chiếu (Thang đo & Thông tin kỹ thuật)
- Cung cấp bảng quy đổi trực quan giữa cường độ âm thanh (dB) và các tác nhân thực tế giúp người dùng dễ dàng chọn mức ngưỡng phù hợp:
    + Dưới 50 dB: Tiếng thì thầm / Nhiễu nền nhẹ.
    + 50 – 69 dB: Trò chuyện bình thường / Tiếng bước chân.
    + 70 – 89 dB: Vỗ tay lớn / Tiếng hét / Gõ cửa mạnh.
    + Từ 90 dB trở lên: Va đập mạnh / Còi báo động / Vỡ kính.