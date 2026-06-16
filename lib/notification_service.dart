import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'app_database.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  Future<void> initialize() async {
    tz_data.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Tbilisi'));

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      settings: const InitializationSettings(android: android, iOS: ios),
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestExactAlarmsPermission();
  }

  Future<void> rescheduleAll(List<PaymentSchedule> schedules) async {
    await _plugin.cancelAll();
    for (final schedule in schedules) {
      await schedulePaymentReminder(schedule);
    }
  }

  Future<void> schedulePaymentReminder(PaymentSchedule schedule) async {
    final reminderDate = _atNotificationTime(schedule.adjustedPaymentDate);
    if (reminderDate.isBefore(tz.TZDateTime.now(tz.local))) {
      return;
    }

    await _plugin.zonedSchedule(
      id: schedule.id,
      title: 'გადასახადი მოსულია',
      body:
          '${schedule.bankName} - ${schedule.obligationTitle}: '
          '${schedule.amount.toStringAsFixed(2)} ${schedule.currency}',
      scheduledDate: reminderDate,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'payment_reminders',
          'Payment reminders',
          channelDescription: 'Local reminders for due obligations',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: 'schedule:${schedule.id}',
    );
  }

  tz.TZDateTime _atNotificationTime(DateTime date) {
    return tz.TZDateTime(tz.local, date.year, date.month, date.day, 9);
  }
}
