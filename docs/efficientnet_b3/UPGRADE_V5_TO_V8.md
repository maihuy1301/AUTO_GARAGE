# Đưa EfficientNet-B3 V8 lên GitHub AUTO_GARAGE

Bản cập nhật dùng checkpoint `efficientnet_b3_basic_v8`, epoch 21 trong lượt train đủ 24 epoch, với 920 nhãn hãng và dòng xe cơ bản. TFLite và mapping được đóng gói trong mobile, nên người clone repo không cần thư mục AI_CAR để chạy nhận diện. Thư mục `asset/autovision` được giữ tên để tương thích; model bên trong là B3 V8.

## Nội dung của bản cập nhật

- Thay đồng thời trọng số TFLite, `class_mapping.json` và `model_manifest.json`; không chỉ sửa tên V5 thành V8 trong JSON.
- Kiểm tra model/mapping/manifest khớp trước khi chạy. Giữ input 300 × 300, resize cạnh ngắn 320, chuẩn hóa ImageNet và softmax một lần trên logits.
- Giữ ngưỡng Top-1 0,5 và margin 0,1. Kết quả điểm thấp vẫn có gợi ý để người dùng kiểm tra. **Kiểm tra và sử dụng → Đúng, áp dụng** điền thông tin vào form, vẫn cho sửa; chỉ ghi xe khi người dùng bấm lưu.
- Hãng/dòng chưa có trong database được nhập tay. Vì vậy commit phải gồm cả DTO, service, entity, migration và phần hiển thị tên xe nhập tay trên web/mobile. Nếu chỉ commit model hoặc form, máy clone mới sẽ thiếu một phần của chức năng.
- Các test liên quan và bản tóm tắt kiểm chứng được đưa vào cùng thay đổi. Bộ OCR biển số/ODO/VIN vẫn là thành phần riêng.

`scripts/prepare-v8-commit.ps1` chứa danh sách file cụ thể cho cả tính năng này. Mặc định chọn `WithConfirmedManualEntry`, gồm đủ 32 file của model và chức năng xác nhận/nhập tay. File Word `.docx` không có trong danh sách; nếu `.docx` đã bị stage riêng thì script dừng và báo tên file. Script không dùng `git add .`, không tự đổi nhánh, không commit/push và không tự bỏ file người dùng đã stage. Mặc định chỉ kiểm tra; truyền `-Stage` mới thêm các file trong danh sách vào index. Các sửa đổi cài đặt Docker hoặc tài liệu khác không nằm trong danh sách này.

## Commit và push bằng PowerShell

Chạy ở root AUTO_GARAGE. Nhánh đề nghị dành riêng cho bản cập nhật này:

```powershell
Set-Location C:\Khoa_Luan_Cu_Nhan\AUTO_GARAGE
git status --short
git switch -c feat/efficientnet-b3-v8

# Kiểm tra model và xem bộ file sẽ commit
.\scripts\prepare-v8-commit.ps1

# Đưa đúng bộ file vào index
.\scripts\prepare-v8-commit.ps1 -Scope WithConfirmedManualEntry -Stage
git diff --cached --stat

git commit -m "feat(vehicles): upgrade to EfficientNet-B3 V8 with confirmed suggestions"
git push -u origin feat/efficientnet-b3-v8
```

Nếu nhánh cùng tên đã tồn tại, xem `git branch` rồi dùng nhánh đang làm hoặc đặt tên nhánh mới; không xóa/ghi đè nhánh cũ chỉ để chạy lại câu lệnh.

Sau khi push, mở https://github.com/maihuy1301/AUTO_GARAGE và tạo Pull Request: **base `main`**, **compare `feat/efficientnet-b3-v8`**. Kiểm tra danh sách file và merge PR để nhánh `main` chuyển sang V8. Push nhánh feature xong chưa đồng nghĩa `main` đã được cập nhật.

Máy đã được đối chiếu với `origin/main` trước lúc chuẩn bị hướng dẫn; khi đó HEAD và origin/main cùng commit `8e42092`. Nếu có thành viên khác push trong lúc bạn làm, GitHub có thể yêu cầu xử lý xung đột. Không dùng `git push --force` để bỏ qua thay đổi của nhóm.

Model TFLite là file binary khoảng 46,11 MiB và đã được Git theo dõi sẵn. Không cần `git add -f`, không đưa dataset, `best.pt`, APK, `.env`, build/cache hoặc toàn bộ thư mục AI_CAR vào commit.

## Sau khi merge: máy khác pull/clone và chạy

Trong một checkout sạch, lấy nhánh main mới:

```powershell
git switch main
git pull --ff-only origin main
.\mobile\scripts\stage_autovision.ps1
```

Script phải báo **V8, 920 lớp**, hash khớp manifest. Thông số phát hành tại `docs/efficientnet_b3/v8_release_summary.json`.

Nếu dùng database đã tồn tại từ bản cũ, áp dụng migration thêm hai cột nullable; sửa file SQL tạo database không tự cập nhật database cũ:

```powershell
# SQL Server local phải đang chạy; script dùng mật khẩu cấu hình trong container
.\database\apply-vehicle-manual-migration.ps1
```

Migration chỉ thêm `HangXeNhapTay`, `DongXeNhapTay` nếu chưa có, giữ dữ liệu xe hiện tại. Không chạy lại SQL tạo database hoặc xóa volume chỉ để cập nhật model. Với database mới tạo từ schema đi cùng commit, hai cột đã có sẵn.

Khởi động backend ở cổng 8080 như cấu hình dự án. Khi dùng Android thật qua USB:

```powershell
adb devices
adb -s <DEVICE_ID> reverse tcp:8080 tcp:8080
Set-Location mobile
flutter pub get
flutter test test/features/vehicles
flutter run -d <DEVICE_ID> --dart-define=API_BASE_URL=http://127.0.0.1:8080/api
```

Thay `<DEVICE_ID>` bằng ID do `adb devices` in ra; không nhập dấu `< >` vào lệnh thực tế. Nếu `adb` chưa có trong PATH, dùng đường dẫn `platform-tools\adb.exe` của Android SDK trên máy đó. Cần build/cài lại app khi thay asset model; hot reload không đảm bảo nạp trọng số mới.

## Kiểm chứng và giới hạn

V8 đã qua 88 phép đối chiếu tensor trên 44 ảnh, giữ nguyên Top-1 giữa PyTorch và TFLite khi dùng cùng tensor; sai lệch logits tối đa khoảng `0.000092`. Probe Android cũng khớp desktop TFLite trên 8 ảnh khi dùng cùng tiền xử lý Flutter. Đây là kiểm tra chuyển đổi/tích hợp, không phải accuracy 100%.

Pillow và Dart cubic có thể cho pixel khác nhau. Trong 44 ảnh thăm dò có 3 ảnh đổi ứng viên Top-1 giữa hai cách xử lý, đều dưới ngưỡng. Các gợi ý sai vẫn có thể xảy ra; việc người dùng xác nhận chỉ quyết định điền form, không biến điểm model thành xác suất đúng đã được kiểm chứng. Các số liệu test nội bộ V8 cũng không so trực tiếp với số liệu AutoVision trên taxonomy khác.

## File Word và các tài liệu khác

Theo phạm vi được yêu cầu, giữ đầy đủ code V8 cùng form xác nhận gợi ý và các phần backend/database/frontend phụ thuộc. Không loại các file code cần thiết chỉ vì chúng nằm ngoài thư mục model.

Không commit `.docx`. Repo đã có `*.docx` trong `.gitignore`; script cũng kiểm tra index để chặn Word đã bị stage riêng. Chỉ đưa hai tài liệu kỹ thuật `.md`/`.json` được liệt kê trong script vào commit. Không tự gom báo cáo Word, ảnh báo cáo, log, APK, dữ liệu train hoặc toàn bộ thư mục docs.

Đã kiểm tra 51 test mobile phần xe, 19 unit test backend về VehicleService/validation và build TypeScript/Vite. Các thay đổi đang ở local; script không tự commit hoặc push.
