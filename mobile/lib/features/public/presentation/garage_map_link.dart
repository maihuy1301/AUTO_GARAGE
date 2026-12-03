import '../../appointments/domain/appointment_models.dart';

Uri? garageMapLink(BranchOption branch, {bool directions = true}) {
  final point = branch.hasCoordinates
      ? '${branch.latitude},${branch.longitude}'
      : null;
  if (directions && point != null) {
    return Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': point,
      'travelmode': 'driving',
    });
  }

  final query = point ?? branch.address.trim();
  if (query.isEmpty) return null;
  return Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': query,
  });
}
