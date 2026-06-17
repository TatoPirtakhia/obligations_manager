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
    final dates = _reminderDates(schedule);
    for (var index = 0; index < dates.length; index++) {
      final reminderDate = dates[index];
      if (reminderDate.isBefore(tz.TZDateTime.now(tz.local))) {
        continue;
      }

      await _plugin.zonedSchedule(
        id: schedule.id * 10 + index,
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
  }

  List<tz.TZDateTime> _reminderDates(PaymentSchedule schedule) {
    final dueDate = schedule.adjustedPaymentDate;
    final startDate = dueDate.subtract(
      Duration(days: schedule.notificationLeadDays),
    );
    final dates = <tz.TZDateTime>[];
    var cursor = startDate;
    while (!cursor.isAfter(dueDate)) {
      dates.add(_atNotificationTime(cursor, schedule.notificationTime));
      cursor = cursor.add(
        Duration(days: schedule.notificationRepeatMode == 'weekly' ? 7 : 1),
      );
      if (schedule.notificationRepeatMode == 'once') {
        break;
      }
    }
    if (schedule.notificationRepeatMode != 'once' &&
        !dates.any(
          (date) =>
              date.year == dueDate.year &&
              date.month == dueDate.month &&
              date.day == dueDate.day,
        )) {
      dates.add(_atNotificationTime(dueDate, schedule.notificationTime));
    }
    return dates;
  }

  tz.TZDateTime _atNotificationTime(DateTime date, String time) {
    final parts = time.split(':');
    final hour = int.tryParse(parts.first) ?? 9;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return tz.TZDateTime(
      tz.local,
      date.year,
      date.month,
      date.day,
      hour,
      minute,
    );
  }
}
