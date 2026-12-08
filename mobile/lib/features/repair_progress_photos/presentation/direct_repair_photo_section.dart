import 'package:flutter/material.dart';

import '../data/repair_progress_photo_service.dart';
import 'repair_photo_gallery.dart';

class DirectRepairPhotoSection extends StatefulWidget {
  const DirectRepairPhotoSection({super.key, required this.service});

  final RepairProgressPhotoService service;

  @override
  State<DirectRepairPhotoSection> createState() =>
      _DirectRepairPhotoSectionState();
}

class _DirectRepairPhotoSectionState extends State<DirectRepairPhotoSection> {
  late Future<List<DirectRepairVisit>> _visits;

  @override
  void initState() {
    super.initState();
    _visits = widget.service.directVisits();
  }

  void _openVisit(DirectRepairVisit visit) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.85,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  visit.plate,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                subtitle: Text(visit.branchName),
                trailing: IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
              RepairPhotoGallery(
                service: widget.service,
                loadPhotos: () =>
                    widget.service.forDirectVisit(visit.receptionId),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<DirectRepairVisit>>(
      future: _visits,
      builder: (context, snapshot) {
        final visits = snapshot.data ?? [];
        if (visits.isEmpty && !snapshot.hasError) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            Text(
              'Xe sửa trực tiếp',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (snapshot.hasError)
              OutlinedButton(
                onPressed: () {
                  final next = widget.service.directVisits();
                  setState(() {
                    _visits = next;
                  });
                },
                child: const Text('Thử tải lại xe sửa trực tiếp'),
              ),
            for (final visit in visits)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.directions_car_outlined),
                  title: Text(visit.plate),
                  subtitle: Text(
                    [
                      visit.branchName,
                      if (visit.receivedAt != null)
                        repairPhotoDate(visit.receivedAt!),
                    ].join('\n'),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _openVisit(visit),
                ),
              ),
          ],
        );
      },
    );
  }
}
