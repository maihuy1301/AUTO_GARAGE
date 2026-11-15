# Nhận diện hãng và dòng xe — EfficientNet-B3 V8

Ứng dụng sử dụng **EfficientNet-B3 V8** chạy trực tiếp trên Android bằng `tflite_flutter`. Tên thư mục `asset/autovision` được giữ để tương thích với các đường dẫn asset có sẵn; model bên trong hiện là checkpoint do dự án AI_CAR huấn luyện, không phải trọng số AutoVision gốc.

- Lượt train: `efficientnet_b3_basic_v8`, đủ 24 epoch; checkpoint được chọn ở epoch 21 theo Macro F1 validation.
- Phạm vi: **920 nhãn hãng và dòng xe cơ bản**. Không suy ra chính xác năm sản xuất, thế hệ hoặc phiên bản từ metadata.
- TFLite float32: `car_classifier.tflite`, 48.352.636 byte, đầu vào `[1,300,300,3]`, đầu ra logits `[1,920]`.
- Tiền xử lý: sửa EXIF orientation, resize cạnh ngắn 320, cắt giữa 300 × 300, nội suy cubic, chuẩn hóa ImageNet mean `[0.485,0.456,0.406]` và std `[0.229,0.224,0.225]`.
- Áp dụng softmax một lần; giữ ngưỡng điểm Top-1 0,50 và margin 0,10. Điểm thấp yêu cầu người dùng xác nhận, không chứng minh đây là xe lạ.
- Gợi ý chưa đạt ngưỡng vẫn được hiển thị. **Kiểm tra và sử dụng** → xem hãng/dòng → **Đúng, áp dụng** mới điền vào form; cho sửa và nhập tay. Xe chỉ được lưu khi bấm nút lưu/thêm xe.
- Hãng/dòng chưa có trong danh mục database được điền vào ô nhập tay sẵn có; không tự tạo danh mục hoặc tự lưu chỉ vì chạy nhận diện.

## Truy vết

- Checkpoint SHA256: `426dda45a6a17298bb4a94fcfa5fe1028ccefc9522145fe08c298c5549ce3afb`.
- TFLite SHA256: `0b3c564e22dff70cea22894067754d569624e4b80b86c2d54aa4a4036411ba0d`.
- 44 ảnh được kiểm tra cả tensor chuẩn và tensor do chính Flutter xuất: 88/88 phép so sánh giữ nguyên Top-1 so với PyTorch; sai lệch logits tuyệt đối tối đa `0.000091552734375`.
- Đây là kiểm tra chuyển đổi và tích hợp, không phải phép đo accuracy mới. Pillow và Dart cubic có thể xử lý pixel khác nhau; parity được kiểm trên cùng tensor đầu vào cho từng phép so sánh.
- Thông số phát hành: `docs/efficientnet_b3/v8_release_summary.json`. Hướng dẫn commit, clone và cập nhật database: `docs/efficientnet_b3/UPGRADE_V5_TO_V8.md`.

Các tệp thông báo bản quyền AutoVision cũ được giữ để truy vết phần tích hợp trước; không dùng tên thư mục hoặc tệp LICENSE đó để mô tả tác giả của trọng số V8. Quá trình train và nguồn dữ liệu V8 được lưu trong dự án AI_CAR.
