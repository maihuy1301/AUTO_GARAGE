import 'package:flutter_test/flutter_test.dart';
import 'package:garage_mobile/features/appointments/domain/appointment_models.dart';
import 'package:garage_mobile/features/public/presentation/garage_map_link.dart';

void main() {
  test('address alone opens map search with the full Vietnamese address', () {
    const address = '128 Nguyễn Văn Linh, TP. Hồ Chí Minh';
    final url = garageMapLink(
      const BranchOption(id: 1, name: 'AutoCare Quận 7', address: address),
    )!;

    expect(url.path, '/maps/search/');
    expect(url.queryParameters, {'api': '1', 'query': address});
  });

  test('verified coordinates open driving directions to the exact point', () {
    final url = garageMapLink(
      const BranchOption(
        id: 2,
        name: 'Chi nhánh thử nghiệm',
        address: 'Địa chỉ thử nghiệm',
        latitude: 10.77,
        longitude: 106.70,
      ),
    )!;

    expect(url.path, '/maps/dir/');
    expect(url.queryParameters, {
      'api': '1',
      'destination': '10.77,106.7',
      'travelmode': 'driving',
    });
  });

  test('a branch without an address or a complete point has no map link', () {
    expect(
      garageMapLink(
        const BranchOption(id: 3, name: 'Gara', address: ' ', latitude: 10.77),
      ),
      isNull,
    );
  });
}
