# AutoCare Garage Mobile

Flutter app dùng chung cho khách hàng và kỹ thuật viên của hệ thống Garage Management.

## Foundation hiện tại

- Splash screen toàn màn hình dùng ảnh nhận diện `asset/screen.png`, hiển thị trong lúc khôi phục session và tối thiểu 1,6 giây.
- Guest home theo AutoCare design direction, không bắt đăng nhập khi mở app.
- Đăng nhập qua backend, lưu JWT bằng `flutter_secure_storage`.
- Điều hướng theo role `ROLE_CUSTOMER` / `ROLE_TECHNICIAN`.
- Các màn cá nhân được bảo vệ và quay lại đúng màn ban đầu sau login bằng `returnTo`.
- Customer bottom navigation: Trang chủ, Đặt lịch, Theo dõi, Thông báo, Tài khoản.
- Customer có quản lý xe, đặt/hủy lịch và theo dõi trạng thái lịch hẹn.
- Technician có danh sách công việc được phân công, bộ lọc trạng thái, màn chi tiết phiếu sửa chữa, lịch sử tiến độ và cập nhật tiến độ/hạng mục dịch vụ.
- Quyền sở hữu, chi nhánh và phân công luôn do backend xác thực từ JWT; mobile không gửi mã khách hàng, kỹ thuật viên hoặc chi nhánh để tự xác lập quyền.

## Chạy ứng dụng

Chạy backend trước, sau đó mở terminal tại thư mục `mobile` và chạy `flutter pub get`.

### Android thật qua USB

Cắm cáp, bật USB debugging và chấp nhận kết nối ADB trên điện thoại. Chạy lệnh sau trong một terminal và giữ terminal mở trong lúc thử app.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\connect-usb.ps1 -Watch
```

Chạy app trong terminal thứ hai.

```powershell
flutter run
```

App mặc định gọi `http://127.0.0.1:8080/api`. Script kiểm tra backend và chuyển tiếp cổng 8080 từ điện thoại về máy tính bằng `adb reverse`. Khi rút cáp, Android có thể mất chuyển tiếp. Với `-Watch`, script tự khôi phục chuyển tiếp khi ADB nhận lại cùng thiết bị. Nếu màn hình app đang hiển thị lỗi, bấm **Thử lại** sau khi script báo đã khôi phục. Nhấn `Ctrl+C` để dừng theo dõi. Bỏ `-Watch` để chỉ thiết lập một lần.

Khi có nhiều thiết bị, dùng `-DeviceId <id-tu-adb-devices>` cho script và `flutter run -d <id-tu-adb-devices>` để chọn cùng một máy.

### Android Emulator

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080/api
```

### Điện thoại qua Wi-Fi hoặc backend từ xa

Để dùng backend local qua Wi-Fi, thay `IP_MAY_TINH` bằng IPv4 của máy chạy backend. Từ trình duyệt trên điện thoại, kiểm tra URL `http://IP_MAY_TINH:8080/api/brands` trả về dữ liệu trước khi chạy app.

```powershell
flutter run --dart-define=API_BASE_URL=http://IP_MAY_TINH:8080/api
```

Với backend đã triển khai, đặt `API_BASE_URL` thành URL HTTPS của API. Flutter dùng giá trị này lúc chạy/build cho cả REST và WebSocket. Sau khi đổi URL, dừng và chạy lại app.

### Xử lý màn hình đen trên Android emulator

Với image Android 17/API 37 16 KB, emulator có thể mở app nhưng không render frame nào khi Flutter dùng Impeller/OpenGLES. Cấu hình debug của dự án đã tắt Impeller để `flutter run` tự dùng Skia; bản release vẫn giữ renderer mặc định của Flutter.

Nếu AVD vẫn đen sau khi cập nhật source:

1. Dừng phiên `flutter run` hiện tại.
2. Trong Device Manager, đặt `Emulated Performance > Graphics` thành `Software`.
3. Chọn `Cold Boot Now` cho AVD rồi chạy lại `flutter run`.

Có thể kiểm tra nhanh mà không đổi source bằng `flutter run --no-enable-impeller`.

## Ảnh hồ sơ xe

Trong màn `Xe của tôi`, khách hàng có thể chụp ảnh hoặc chọn ảnh từ thư viện khi thêm xe. Camera được xin quyền tại thời điểm sử dụng; ảnh được xem trước, giới hạn 8 MB và upload sau khi hồ sơ xe được tạo. Backend phải có migration `HinhAnhXe` và thư mục lưu ảnh có quyền ghi; xem lệnh `database/apply-vehicle-image-migration.ps1` ở thư mục gốc dự án.

Trên Android, biểu tượng máy ảnh bên dưới góc phải của **Biển số xe**, **Số ODO hiện tại** và **Số khung / VIN** cho chụp hoặc chọn ảnh riêng của đúng trường đó. Đã bỏ nút quét chung và menu chọn thông tin cần quét; năm sản xuất nhập thủ công. OCR chạy tại thiết bị, hiện kết quả để xác nhận trước khi điền form và không upload ảnh quét. Biển số xe đã lưu vẫn chỉ đọc và không cho quét để thay đổi. AutoVision vẫn dùng ảnh toàn xe để gợi ý hãng/dòng. Xem [tài liệu tích hợp](../docs/AUTOVISION_MOBILE_INTEGRATION.md) để biết giới hạn nhận diện.

## Thông báo khách hàng

Tab `/notifications` dùng `GET /notifications`, `GET /notifications/unread-count`, `PATCH /notifications/{id}/read` và `PATCH /notifications/read-all` qua API client có JWT. Số chưa đọc được lấy từ backend; sau thao tác đọc, app tải lại dữ liệu và không tự suy diễn quyền sở hữu.

Màn hình có loading, lỗi kèm thử lại, trạng thái rỗng và kéo để làm mới. Khi refresh thất bại, dữ liệu cũ vẫn được giữ và có thông báo rõ. STOMP nhận sự kiện `DAT_LICH`/`THONG_BAO` từ private queue; URL WebSocket suy ra từ `API_BASE_URL` bằng cách thay hậu tố `/api` thành `/ws`, dùng `wss` với HTTPS. Có tải lại khi reconnect/resume và polling dự phòng mỗi 30 giây; rời màn hình hoặc đưa app xuống nền sẽ dừng cập nhật.

## Kiểm tra thông báo và hồi quy

```powershell
flutter analyze
flutter test
```
