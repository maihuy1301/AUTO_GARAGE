import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

/// Interface cho bộ nhận diện xe bằng mô hình EfficientNet-B3.
abstract class EfficientNetB3VehicleRecognizer {
  Future<VehicleRecognitionResult> recognize(String imagePath);
}

/// Gợi ý Hãng xe và Dòng xe sau khi nhận diện.
class VehicleRecognitionSuggestion {
  const VehicleRecognitionSuggestion({
    required this.make,
    required this.model,
    required this.confidence,
  });

  final String make;
  final String model;
  final double confidence;
}

/// Kết quả nhận diện, tách gợi ý được chấp nhận và ứng viên chưa xác nhận.
class VehicleRecognitionResult {
  const VehicleRecognitionResult({
    required this.suggestion,
    required this.reason,
    this.topCandidate,
    this.topProbability,
    this.topMargin,
  });

  final VehicleRecognitionSuggestion? suggestion;
  final String? reason;
  // A candidate remains unconfirmed when the reject policy does not accept it.
  final VehicleRecognitionSuggestion? topCandidate;
  final double? topProbability;
  final double? topMargin;

  bool get accepted =>
      suggestion != null && reason == null && suggestion!.make != 'Khác';
  bool get isOther =>
      suggestion == null || suggestion!.make == 'Khác' || reason != null;
}

/// Nhận diện trên thiết bị bằng TensorFlow Lite EfficientNet-B3; nhãn theo manifest.
class OnDeviceEfficientNetB3Recognizer
    implements EfficientNetB3VehicleRecognizer {
  // Đường dẫn asset đăng ký trong pubspec.yaml được giữ nguyên để bảo đảm tính tương thích.
  static const _assetRoot = 'asset/autovision';

  @override
  Future<VehicleRecognitionResult> recognize(String imagePath) async {
    final manifest =
        jsonDecode(
              await rootBundle.loadString('$_assetRoot/model_manifest.json'),
            )
            as Map<String, dynamic>;
    final classes =
        (jsonDecode(
                  await rootBundle.loadString('$_assetRoot/class_mapping.json'),
                )
                as List)
            .cast<Map<String, dynamic>>();
    validateEfficientNetB3Assets(manifest, classes);
    final pairs =
        (jsonDecode(
                  await rootBundle.loadString(
                    '$_assetRoot/confusion_pairs.json',
                  ),
                )
                as List)
            .cast<Map<String, dynamic>>();
    final bytes = await File(imagePath).readAsBytes();
    final pixels = await compute(preprocessEfficientNetB3, bytes);
    final interpreter = await Interpreter.fromAsset(
      '$_assetRoot/car_classifier.tflite',
    );
    try {
      final shape = interpreter.getInputTensor(0).shape;
      final outputShape = interpreter.getOutputTensor(0).shape;
      final inputSize = (manifest['input_size'] as num?)?.toInt() ?? 300;
      if (shape.length != 4 ||
          shape[0] != 1 ||
          shape[1] != inputSize ||
          shape[2] != inputSize ||
          shape[3] != 3 ||
          outputShape.length != 2 ||
          outputShape[0] != 1 ||
          outputShape[1] != classes.length) {
        throw StateError('Mô hình nhận diện xe và danh sách lớp không khớp.');
      }
      final output = [List<double>.filled(classes.length, 0)];
      final worker = await IsolateInterpreter.create(
        address: interpreter.address,
      );
      try {
        await worker.run(pixels.reshape([1, inputSize, inputSize, 3]), output);
      } finally {
        await worker.close();
      }
      return classifyVehicleWithEfficientNetB3(
        output.first,
        classes,
        manifest,
        pairs,
      );
    } finally {
      interpreter.close();
    }
  }
}

/// Prevent mismatched model metadata or reordered labels from reaching inference.
@visibleForTesting
void validateEfficientNetB3Assets(
  Map<String, dynamic> manifest,
  List<Map<String, dynamic>> classes,
) {
  final preprocessing = manifest['preprocessing'];
  if (manifest['architecture'] != 'efficientnet_b3' ||
      manifest['input_size'] != 300 ||
      manifest['input_channels'] != 3 ||
      manifest['output_type'] != 'logits' ||
      manifest['num_classes'] != classes.length ||
      classes.isEmpty ||
      preprocessing is! Map ||
      preprocessing['eval_resize'] != 320 ||
      preprocessing['crop_size'] != 300 ||
      preprocessing['crop_policy'] != 'resize_short_edge_then_center_crop') {
    throw StateError('Cấu hình mô hình nhận diện xe không khớp với ứng dụng.');
  }
  for (var index = 0; index < classes.length; index++) {
    final item = classes[index];
    final make = item['make'];
    final model = item['model'] ?? item['model_variant'];
    if (item['index'] != index ||
        make is! String ||
        make.trim().isEmpty ||
        model is! String ||
        model.trim().isEmpty) {
      throw StateError('Danh mục nhãn nhận diện xe không hợp lệ.');
    }
  }
}

@visibleForTesting
Float32List preprocessEfficientNetB3(Uint8List bytes) {
  if (bytes.length < 16) throw const FormatException('Ảnh không hợp lệ.');
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } on img.ImageException {
    throw const FormatException('Không đọc được định dạng ảnh.');
  } on RangeError {
    throw const FormatException('Dữ liệu ảnh không đầy đủ.');
  }
  if (decoded == null) throw const FormatException('Ảnh không hợp lệ.');
  final oriented = img.bakeOrientation(decoded);
  // Match evaluation geometry: resize the short edge to 320, then crop 300.
  // Image/Pillow bicubic implementations may still differ slightly in pixels.
  const resizeShortEdge = 320;
  const inputSize = 300;
  final shortEdge = math.min(oriented.width, oriented.height);
  final resized = img.copyResize(
    oriented,
    width: oriented.width <= oriented.height
        ? resizeShortEdge
        : (oriented.width * resizeShortEdge / shortEdge).floor(),
    height: oriented.height <= oriented.width
        ? resizeShortEdge
        : (oriented.height * resizeShortEdge / shortEdge).floor(),
    interpolation: img.Interpolation.cubic,
  );
  // Torchvision uses Python round (ties to even) for the center offsets.
  int centerOffset(int size) {
    final delta = size - inputSize;
    final lower = delta ~/ 2;
    return delta.isOdd && lower.isOdd ? lower + 1 : lower;
  }

  final cropped = img.copyCrop(
    resized,
    x: centerOffset(resized.width),
    y: centerOffset(resized.height),
    width: inputSize,
    height: inputSize,
  );
  final pixels = Float32List(inputSize * inputSize * 3);
  const means = [0.485, 0.456, 0.406];
  const stds = [0.229, 0.224, 0.225];
  var index = 0;
  for (var y = 0; y < inputSize; y++) {
    for (var x = 0; x < inputSize; x++) {
      final pixel = cropped.getPixel(x, y);
      pixels[index++] = (pixel.rNormalized - means[0]) / stds[0];
      pixels[index++] = (pixel.gNormalized - means[1]) / stds[1];
      pixels[index++] = (pixel.bNormalized - means[2]) / stds[2];
    }
  }
  return pixels;
}

@visibleForTesting
VehicleRecognitionResult classifyVehicleWithEfficientNetB3(
  List<double> logits,
  List<Map<String, dynamic>> classes,
  Map<String, dynamic> manifest,
  List<Map<String, dynamic>> pairs,
) {
  if (logits.length != classes.length || logits.isEmpty) {
    throw ArgumentError('Output của mô hình và danh mục lớp không khớp.');
  }
  final temperature = (manifest['temperature'] as num?)?.toDouble() ?? 1.0;
  if (!temperature.isFinite ||
      temperature <= 0 ||
      logits.any((value) => !value.isFinite)) {
    throw ArgumentError('Output hoặc temperature của mô hình không hợp lệ.');
  }
  final maxLogit = logits.reduce(math.max);
  final exponentials = logits
      .map((value) => math.exp((value - maxLogit) / temperature))
      .toList();
  final total = exponentials.reduce((a, b) => a + b);
  final probabilities = exponentials.map((value) => value / total).toList();
  final order = List<int>.generate(logits.length, (index) => index)
    ..sort((a, b) => probabilities[b].compareTo(probabilities[a]));
  final topIndex = order.first;
  final runnerUpIndex = order.length > 1 ? order[1] : order[0];
  final top = classes[topIndex];
  final confidence = probabilities[topIndex];
  final runnerUpProb = probabilities[runnerUpIndex];
  final margin = confidence - runnerUpProb;

  final minProbability =
      (manifest['min_probability'] as num?)?.toDouble() ?? 0.50;
  final minMargin = (manifest['min_margin'] as num?)?.toDouble() ?? 0.10;
  if (!minProbability.isFinite ||
      minProbability < 0 ||
      minProbability > 1 ||
      !minMargin.isFinite ||
      minMargin < 0 ||
      minMargin > 1) {
    throw ArgumentError('Ngưỡng nhận diện trong manifest không hợp lệ.');
  }
  final candidate = VehicleRecognitionSuggestion(
    make: (top['make'] ?? 'Khác') as String,
    model: (top['model'] ?? top['model_variant'] ?? 'Khác') as String,
    confidence: confidence,
  );

  // Chưa đạt ngưỡng đề xuất: giữ ứng viên để người dùng kiểm tra.
  // Điểm thấp không chứng minh rằng ảnh là xe lạ hoặc không có xe.
  if (confidence < minProbability || margin < minMargin) {
    return VehicleRecognitionResult(
      suggestion: const VehicleRecognitionSuggestion(
        make: 'Khác',
        model: 'Khác',
        confidence: 0.0,
      ),
      reason: 'unknown_or_low_confidence',
      topCandidate: candidate,
      topProbability: confidence,
      topMargin: margin,
    );
  }

  return VehicleRecognitionResult(
    suggestion: candidate,
    reason: null,
    topCandidate: candidate,
    topProbability: confidence,
    topMargin: margin,
  );
}

// =============================================================================
// ALIASES CHO TƯƠNG THÍCH NGƯỢC (Backward Compatibility)
// Giúp không làm xáo trộn các import trong giao diện vehicle_form_sheet.dart
// và đảm bảo toàn bộ nhóm khi pull code về không bị lỗi cú pháp.
// =============================================================================
typedef AutoVisionRecognizer = EfficientNetB3VehicleRecognizer;
typedef AutoVisionSuggestion = VehicleRecognitionSuggestion;
typedef AutoVisionResult = VehicleRecognitionResult;
typedef OnDeviceAutoVisionRecognizer = OnDeviceEfficientNetB3Recognizer;
const classifyAutoVision = classifyVehicleWithEfficientNetB3;
