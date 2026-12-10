import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:garage_mobile/features/appointments/data/appointment_service.dart';
import 'package:garage_mobile/features/appointments/domain/appointment_models.dart';
import 'package:garage_mobile/features/appointments/presentation/appointment_booking_page.dart';
import 'package:garage_mobile/features/maintenance_reminders/data/maintenance_reminder_service.dart';
import 'package:garage_mobile/features/maintenance_reminders/domain/maintenance_reminder_models.dart';
import 'package:garage_mobile/features/maintenance_reminders/presentation/maintenance_reminders_page.dart';

class _FakeMaintenanceReminderGateway implements MaintenanceReminderGateway {
  _FakeMaintenanceReminderGateway(this.items);

  List<MaintenanceReminder> items;
  int? dismissedId;

  @override
  Future<List<MaintenanceReminder>> loadReminders({
    int? vehicleId,
    String? status,
  }) async => items;

  @override
  Future<MaintenanceReminder> dismissReminder(int id) async {
    dismissedId = id;
    final original = items.firstWhere((e) => e.id == id);
    return MaintenanceReminder(
      id: original.id,
      vehicleId: original.vehicleId,
      licensePlate: original.licensePlate,
      vehicleName: original.vehicleName,
      branchId: original.branchId,
      branchName: original.branchName,
      serviceId: original.serviceId,
      itemName: original.itemName,
      cycleSource: original.cycleSource,
      dueDate: original.dueDate,
      dueKm: original.dueKm,
      status: 'DA_BO_QUA',
      notified: original.notified,
      dueSoon: false,
      overdue: false,
    );
  }
}

void main() {
  testWidgets(
    'displays reminders grouped by urgency, navigates to booking with prefill, and dismisses',
    (tester) async {
      String? capturedAppointmentUri;
      final gateway = _FakeMaintenanceReminderGateway([
        MaintenanceReminder(
          id: 1,
          vehicleId: 10,
          licensePlate: '51A-999.88',
          vehicleName: 'Honda Civic',
          branchId: 2,
          branchName: 'Chi nhánh Thủ Đức',
          serviceId: 5,
          itemName: 'Dầu nhớt Castrol 5W-30',
          cycleSource: 'PHU_TUNG',
          dueDate: DateTime(2026, 12, 12),
          dueKm: 20000,
          status: 'DA_NHAC',
          notified: true,
          dueSoon: true,
          overdue: false,
          daysRemaining: 4,
          kmRemaining: 350,
        ),
      ]);

      final router = GoRouter(
        initialLocation: '/account/maintenance-reminders',
        routes: [
          GoRoute(
            path: '/account/maintenance-reminders',
            builder: (_, __) => MaintenanceRemindersPage(gateway: gateway),
          ),
          GoRoute(
            path: '/appointments',
            builder: (_, state) {
              capturedAppointmentUri = state.uri.toString();
              return const Scaffold(body: Text('Booking Screen'));
            },
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('Dầu nhớt Castrol 5W-30'), findsOneWidget);
      expect(find.text('Cần chú ý (1)'), findsOneWidget);
      expect(find.text('Đặt lịch ngay'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('book-reminder-1')));
      await tester.pumpAndSettle();

      expect(find.text('Booking Screen'), findsOneWidget);
      expect(
        capturedAppointmentUri,
        '/appointments?vehicleId=10&branchId=2&serviceIds=5',
      );
    },
  );

  testWidgets('dismiss flow updates card status to DA_BO_QUA', (tester) async {
    final gateway = _FakeMaintenanceReminderGateway([
      MaintenanceReminder(
        id: 2,
        vehicleId: 10,
        licensePlate: '51A-999.88',
        itemName: 'Lọc gió động cơ',
        cycleSource: 'PHU_TUNG',
        dueDate: DateTime(2027, 2, 1),
        status: 'CHO_NHAC',
        notified: false,
        dueSoon: false,
        overdue: false,
        daysRemaining: 55,
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(home: MaintenanceRemindersPage(gateway: gateway)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sắp tới (1)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('dismiss-reminder-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Bỏ qua'));
    await tester.pumpAndSettle();

    expect(gateway.dismissedId, 2);
    expect(find.text('Đã bỏ qua'), findsOneWidget);
  });

  testWidgets('AppointmentBookingPage pre-fills initialServiceIds from reminder', (
    tester,
  ) async {
    final bookingGateway = _FakeBookingGateway();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppointmentBookingPage(
            gateway: bookingGateway,
            initialVehicleId: 10,
            initialBranchId: 2,
            initialServiceIds: const [5],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('51A-999.88'), findsOneWidget);
    expect(find.text('Chi nhánh Thủ Đức'), findsOneWidget);
    expect(find.text('Thay dầu nhớt định kỳ'), findsOneWidget);
  });
}

class _FakeBookingGateway implements AppointmentGateway {
  @override
  Future<AppointmentBookingOptions> loadBookingOptions() async =>
      const AppointmentBookingOptions(
        vehicles: [
          VehicleOption(
            id: 10,
            licensePlate: '51A-999.88',
            brand: 'Honda',
            model: 'Civic',
          ),
        ],
        branches: [
          BranchOption(
            id: 2,
            name: 'Chi nhánh Thủ Đức',
            address: '123 Võ Văn Ngân',
          ),
        ],
        services: [
          ServiceOption(
            id: 5,
            name: 'Thay dầu nhớt định kỳ',
            price: 650000,
            estimatedDurationMinutes: 45,
          ),
          ServiceOption(
            id: 6,
            name: 'Kiểm tra hệ thống phanh',
            price: 300000,
            estimatedDurationMinutes: 30,
          ),
        ],
      );

  @override
  Future<List<AppointmentBookingResult>> loadMyAppointments() async => const [];

  @override
  Future<AppointmentBookingResult> loadAppointment(int appointmentId) =>
      throw UnimplementedError();

  @override
  Future<AppointmentBookingResult> createAppointment({
    required int vehicleId,
    required int branchId,
    required DateTime appointmentTime,
    String? note,
    List<int>? serviceIds,
  }) => throw UnimplementedError();

  @override
  Future<AppointmentBookingResult> cancelAppointment(int appointmentId) =>
      throw UnimplementedError();
}
