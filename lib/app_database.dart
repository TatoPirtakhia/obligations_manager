import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

enum PaymentStatus { upcoming, dueToday, overdue, paid }

class Bank {
  const Bank({
    required this.id,
    required this.name,
    this.logoPath,
    required this.isDefault,
    required this.isHidden,
  });

  final int id;
  final String name;
  final String? logoPath;
  final bool isDefault;
  final bool isHidden;

  factory Bank.fromMap(Map<String, Object?> map) {
    return Bank(
      id: map['id'] as int,
      name: map['name'] as String,
      logoPath: map['logoPath'] as String?,
      isDefault: (map['isDefault'] as int) == 1,
      isHidden: (map['isHidden'] as int) == 1,
    );
  }
}

class Obligation {
  const Obligation({
    required this.id,
    required this.bankId,
    required this.title,
    required this.type,
    required this.monthlyPaymentAmount,
    required this.currency,
    required this.paymentDay,
    required this.firstPaymentDate,
    required this.numberOfMonths,
    required this.autoAdjustToBusinessDay,
    required this.notificationEnabled,
    required this.notificationLeadDays,
    required this.notificationTime,
    required this.notificationRepeatMode,
    required this.isActive,
    this.note,
  });

  final int id;
  final int bankId;
  final String title;
  final String type;
  final double monthlyPaymentAmount;
  final String currency;
  final int paymentDay;
  final DateTime firstPaymentDate;
  final int numberOfMonths;
  final bool autoAdjustToBusinessDay;
  final bool notificationEnabled;
  final int notificationLeadDays;
  final String notificationTime;
  final String notificationRepeatMode;
  final bool isActive;
  final String? note;

  factory Obligation.fromMap(Map<String, Object?> map) {
    return Obligation(
      id: map['id'] as int,
      bankId: map['bankId'] as int,
      title: map['title'] as String,
      type: map['type'] as String,
      monthlyPaymentAmount: (map['monthlyPaymentAmount'] as num).toDouble(),
      currency: map['currency'] as String,
      paymentDay: map['paymentDay'] as int,
      firstPaymentDate: DateTime.parse(map['firstPaymentDate'] as String),
      numberOfMonths: map['numberOfMonths'] as int,
      autoAdjustToBusinessDay: (map['autoAdjustToBusinessDay'] as int) == 1,
      notificationEnabled: (map['notificationEnabled'] as int) == 1,
      notificationLeadDays: map['notificationLeadDays'] as int? ?? 1,
      notificationTime: map['notificationTime'] as String? ?? '09:00',
      notificationRepeatMode:
          map['notificationRepeatMode'] as String? ?? 'once',
      isActive: (map['isActive'] as int) == 1,
      note: map['note'] as String?,
    );
  }
}

class PaymentSchedule {
  const PaymentSchedule({
    required this.id,
    required this.obligationId,
    required this.bankName,
    this.bankLogoPath,
    required this.obligationTitle,
    required this.obligationType,
    required this.originalPaymentDate,
    required this.adjustedPaymentDate,
    required this.amount,
    required this.currency,
    required this.status,
    required this.notificationLeadDays,
    required this.notificationTime,
    required this.notificationRepeatMode,
    this.paidAt,
  });

  final int id;
  final int obligationId;
  final String bankName;
  final String? bankLogoPath;
  final String obligationTitle;
  final String obligationType;
  final DateTime originalPaymentDate;
  final DateTime adjustedPaymentDate;
  final double amount;
  final String currency;
  final PaymentStatus status;
  final int notificationLeadDays;
  final String notificationTime;
  final String notificationRepeatMode;
  final DateTime? paidAt;

  factory PaymentSchedule.fromJoinedMap(Map<String, Object?> map) {
    return PaymentSchedule(
      id: map['id'] as int,
      obligationId: map['obligationId'] as int,
      bankName: map['bankName'] as String,
      bankLogoPath: map['bankLogoPath'] as String?,
      obligationTitle: map['obligationTitle'] as String,
      obligationType: map['obligationType'] as String,
      originalPaymentDate: DateTime.parse(map['originalPaymentDate'] as String),
      adjustedPaymentDate: DateTime.parse(map['adjustedPaymentDate'] as String),
      amount: (map['amount'] as num).toDouble(),
      currency: map['currency'] as String,
      status: _statusFromMap(map),
      notificationLeadDays: map['notificationLeadDays'] as int? ?? 1,
      notificationTime: map['notificationTime'] as String? ?? '09:00',
      notificationRepeatMode:
          map['notificationRepeatMode'] as String? ?? 'once',
      paidAt: map['paidAt'] == null
          ? null
          : DateTime.parse(map['paidAt'] as String),
    );
  }

  static PaymentStatus _statusFromMap(Map<String, Object?> map) {
    final stored = map['status'] as String;
    if (stored == 'paid') {
      return PaymentStatus.paid;
    }

    final today = dateOnly(DateTime.now());
    final dueDate = dateOnly(
      DateTime.parse(map['adjustedPaymentDate'] as String),
    );
    if (dueDate == today) {
      return PaymentStatus.dueToday;
    }
    if (dueDate.isBefore(today)) {
      return PaymentStatus.overdue;
    }
    return PaymentStatus.upcoming;
  }
}

class AppSummary {
  const AppSummary({
    required this.dueTodayTotal,
    required this.dueTodayCount,
    required this.overdueTotal,
    required this.monthTotal,
    required this.monthPaidTotal,
    required this.nextPayment,
  });

  final double dueTodayTotal;
  final int dueTodayCount;
  final double overdueTotal;
  final double monthTotal;
  final double monthPaidTotal;
  final PaymentSchedule? nextPayment;
}

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) {
      return _db!;
    }
    final dbPath = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dbPath, 'obligations_manager.db'),
      version: 2,
      onCreate: _create,
      onUpgrade: _upgrade,
    );
    return _db!;
  }

  Future<void> _upgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE obligations ADD COLUMN notificationLeadDays INTEGER NOT NULL DEFAULT 1",
      );
      await db.execute(
        "ALTER TABLE obligations ADD COLUMN notificationTime TEXT NOT NULL DEFAULT '09:00'",
      );
      await db.execute(
        "ALTER TABLE obligations ADD COLUMN notificationRepeatMode TEXT NOT NULL DEFAULT 'once'",
      );
    }
  }

  Future<void> _create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE banks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        logoPath TEXT,
        isDefault INTEGER NOT NULL DEFAULT 0,
        isHidden INTEGER NOT NULL DEFAULT 0,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE obligations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bankId INTEGER NOT NULL,
        title TEXT NOT NULL,
        type TEXT NOT NULL,
        principalAmount REAL,
        monthlyPaymentAmount REAL NOT NULL,
        currency TEXT NOT NULL,
        paymentDay INTEGER NOT NULL,
        firstPaymentDate TEXT NOT NULL,
        endDate TEXT,
        numberOfMonths INTEGER NOT NULL,
        remainingAmount REAL,
        interestRate REAL,
        note TEXT,
        autoAdjustToBusinessDay INTEGER NOT NULL DEFAULT 1,
        notificationEnabled INTEGER NOT NULL DEFAULT 1,
        notificationLeadDays INTEGER NOT NULL DEFAULT 1,
        notificationTime TEXT NOT NULL DEFAULT '09:00',
        notificationRepeatMode TEXT NOT NULL DEFAULT 'once',
        isActive INTEGER NOT NULL DEFAULT 1,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL,
        FOREIGN KEY (bankId) REFERENCES banks (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE payment_schedules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        obligationId INTEGER NOT NULL,
        originalPaymentDate TEXT NOT NULL,
        adjustedPaymentDate TEXT NOT NULL,
        amount REAL NOT NULL,
        currency TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'upcoming',
        paidAmount REAL,
        paidAt TEXT,
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL,
        FOREIGN KEY (obligationId) REFERENCES obligations (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE holidays (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        countryCode TEXT NOT NULL DEFAULT 'GE',
        isActive INTEGER NOT NULL DEFAULT 1,
        source TEXT NOT NULL DEFAULT 'default',
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE notification_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        enabled INTEGER NOT NULL DEFAULT 1,
        notifyOnDueDate INTEGER NOT NULL DEFAULT 1,
        notifyBeforeDays INTEGER NOT NULL DEFAULT 1,
        notificationTime TEXT NOT NULL DEFAULT '09:00',
        repeatMode TEXT NOT NULL DEFAULT 'none',
        quietHoursEnabled INTEGER NOT NULL DEFAULT 1,
        quietStart TEXT NOT NULL DEFAULT '22:00',
        quietEnd TEXT NOT NULL DEFAULT '08:00',
        createdAt TEXT NOT NULL,
        updatedAt TEXT NOT NULL
      )
    ''');

    await _seedDefaults(db);
  }

  Future<void> _seedDefaults(Database db) async {
    final now = DateTime.now().toIso8601String();
    const banks = [
      ('TBC Bank', 'tbc'),
      ('Bank of Georgia / BOG', 'bog'),
      ('Liberty Bank', 'liberty'),
      ('BasisBank', 'basisbank'),
      ('Credo Bank', 'credo'),
      ('Cartu Bank', 'cartu'),
      ('ProCredit Bank', 'procredit'),
      ('Terabank', 'terabank'),
      ('სხვა', 'other'),
    ];
    for (final bank in banks) {
      await db.insert('banks', {
        'name': bank.$1,
        'logoPath': bank.$2,
        'isDefault': 1,
        'isHidden': 0,
        'createdAt': now,
        'updatedAt': now,
      });
    }

    for (final holiday in defaultGeorgianHolidays(DateTime.now().year)) {
      await db.insert('holidays', {
        'date': toIsoDate(holiday.$1),
        'name': holiday.$2,
        'countryCode': 'GE',
        'isActive': 1,
        'source': 'default',
        'createdAt': now,
        'updatedAt': now,
      });
    }

    await db.insert('notification_settings', {
      'id': 1,
      'enabled': 1,
      'notifyOnDueDate': 1,
      'notifyBeforeDays': 1,
      'notificationTime': '09:00',
      'repeatMode': 'none',
      'quietHoursEnabled': 1,
      'quietStart': '22:00',
      'quietEnd': '08:00',
      'createdAt': now,
      'updatedAt': now,
    });
  }

  Future<List<Bank>> getBanks({bool includeHidden = false}) async {
    final db = await database;
    final rows = await db.query(
      'banks',
      where: includeHidden ? null : 'isHidden = 0',
      orderBy: 'isDefault DESC, name COLLATE NOCASE',
    );
    return rows.map(Bank.fromMap).toList();
  }

  Future<int> addBank(String name, {String? logoPath}) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    return db.insert('banks', {
      'name': name.trim(),
      'logoPath': logoPath,
      'isDefault': 0,
      'isHidden': 0,
      'createdAt': now,
      'updatedAt': now,
    });
  }

  Future<int> addObligation({
    required int bankId,
    required String title,
    required String type,
    required double monthlyPaymentAmount,
    required String currency,
    required int paymentDay,
    required DateTime firstPaymentDate,
    required int numberOfMonths,
    required bool autoAdjustToBusinessDay,
    required bool notificationEnabled,
    required int notificationLeadDays,
    required String notificationTime,
    required String notificationRepeatMode,
    String? note,
  }) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final obligationId = await db.insert('obligations', {
      'bankId': bankId,
      'title': title.trim(),
      'type': type,
      'monthlyPaymentAmount': monthlyPaymentAmount,
      'currency': currency,
      'paymentDay': paymentDay,
      'firstPaymentDate': toIsoDate(firstPaymentDate),
      'numberOfMonths': numberOfMonths,
      'note': note?.trim().isEmpty ?? true ? null : note!.trim(),
      'autoAdjustToBusinessDay': autoAdjustToBusinessDay ? 1 : 0,
      'notificationEnabled': notificationEnabled ? 1 : 0,
      'notificationLeadDays': notificationLeadDays,
      'notificationTime': notificationTime,
      'notificationRepeatMode': notificationRepeatMode,
      'isActive': 1,
      'createdAt': now,
      'updatedAt': now,
    });
    await _generateSchedules(db, obligationId);
    return obligationId;
  }

  Future<void> _generateSchedules(Database db, int obligationId) async {
    final obligationRows = await db.query(
      'obligations',
      where: 'id = ?',
      whereArgs: [obligationId],
      limit: 1,
    );
    final obligation = Obligation.fromMap(obligationRows.single);
    final holidays = await _holidaySet(db);
    final now = DateTime.now().toIso8601String();

    await db.delete(
      'payment_schedules',
      where: 'obligationId = ?',
      whereArgs: [obligationId],
    );

    for (var i = 0; i < obligation.numberOfMonths; i++) {
      final month = DateTime(
        obligation.firstPaymentDate.year,
        obligation.firstPaymentDate.month + i,
      );
      final original = DateTime(
        month.year,
        month.month,
        clampPaymentDay(month.year, month.month, obligation.paymentDay),
      );
      final adjusted = obligation.autoAdjustToBusinessDay
          ? nextBusinessDay(original, holidays)
          : original;
      await db.insert('payment_schedules', {
        'obligationId': obligationId,
        'originalPaymentDate': toIsoDate(original),
        'adjustedPaymentDate': toIsoDate(adjusted),
        'amount': obligation.monthlyPaymentAmount,
        'currency': obligation.currency,
        'status': 'upcoming',
        'createdAt': now,
        'updatedAt': now,
      });
    }
  }

  Future<List<PaymentSchedule>> getSchedules({
    int limit = 200,
    bool includePaid = true,
  }) async {
    final db = await database;
    final rows = await db.rawQuery(
      '''
      SELECT ps.*,
             b.name AS bankName,
             b.logoPath AS bankLogoPath,
             o.title AS obligationTitle,
             o.type AS obligationType,
             o.notificationLeadDays AS notificationLeadDays,
             o.notificationTime AS notificationTime,
             o.notificationRepeatMode AS notificationRepeatMode
      FROM payment_schedules ps
      JOIN obligations o ON o.id = ps.obligationId
      JOIN banks b ON b.id = o.bankId
      WHERE o.isActive = 1 ${includePaid ? '' : "AND ps.status != 'paid'"}
      ORDER BY ps.adjustedPaymentDate ASC
      LIMIT ?
    ''',
      [limit],
    );
    return rows.map(PaymentSchedule.fromJoinedMap).toList();
  }

  Future<List<PaymentSchedule>> getPendingNotificationSchedules() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT ps.*,
             b.name AS bankName,
             b.logoPath AS bankLogoPath,
             o.title AS obligationTitle,
             o.type AS obligationType,
             o.notificationLeadDays AS notificationLeadDays,
             o.notificationTime AS notificationTime,
             o.notificationRepeatMode AS notificationRepeatMode
      FROM payment_schedules ps
      JOIN obligations o ON o.id = ps.obligationId
      JOIN banks b ON b.id = o.bankId
      WHERE o.isActive = 1
        AND o.notificationEnabled = 1
        AND ps.status != 'paid'
        AND date(ps.adjustedPaymentDate) >= date('now')
      ORDER BY ps.adjustedPaymentDate ASC
      LIMIT 64
    ''');
    return rows.map(PaymentSchedule.fromJoinedMap).toList();
  }

  Future<void> markPaid(int scheduleId) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    await db.update(
      'payment_schedules',
      {
        'status': 'paid',
        'paidAt': now,
        'paidAmount': await _scheduleAmount(db, scheduleId),
        'updatedAt': now,
      },
      where: 'id = ?',
      whereArgs: [scheduleId],
    );
  }

  Future<double> _scheduleAmount(Database db, int scheduleId) async {
    final rows = await db.query(
      'payment_schedules',
      columns: ['amount'],
      where: 'id = ?',
      whereArgs: [scheduleId],
      limit: 1,
    );
    return (rows.single['amount'] as num).toDouble();
  }

  Future<AppSummary> getSummary() async {
    final schedules = await getSchedules(limit: 500);
    final today = dateOnly(DateTime.now());
    final monthStart = DateTime(today.year, today.month);
    final nextMonthStart = DateTime(today.year, today.month + 1);

    final dueToday = schedules.where(
      (item) => item.status == PaymentStatus.dueToday,
    );
    final overdue = schedules.where(
      (item) => item.status == PaymentStatus.overdue,
    );
    final thisMonth = schedules.where((item) {
      final date = item.adjustedPaymentDate;
      return !date.isBefore(monthStart) && date.isBefore(nextMonthStart);
    });
    final paidThisMonth = thisMonth.where(
      (item) => item.status == PaymentStatus.paid,
    );
    final nextPayment = schedules
        .where(
          (item) =>
              item.status != PaymentStatus.paid &&
              !item.adjustedPaymentDate.isBefore(today),
        )
        .cast<PaymentSchedule?>()
        .firstOrNull;

    return AppSummary(
      dueTodayTotal: dueToday.fold(0, (sum, item) => sum + item.amount),
      dueTodayCount: dueToday.length,
      overdueTotal: overdue.fold(0, (sum, item) => sum + item.amount),
      monthTotal: thisMonth.fold(0, (sum, item) => sum + item.amount),
      monthPaidTotal: paidThisMonth.fold(0, (sum, item) => sum + item.amount),
      nextPayment: nextPayment,
    );
  }

  Future<Set<String>> _holidaySet(Database db) async {
    final rows = await db.query(
      'holidays',
      columns: ['date'],
      where: 'isActive = 1',
    );
    return rows.map((row) => row['date'] as String).toSet();
  }
}

int clampPaymentDay(int year, int month, int requestedDay) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return requestedDay.clamp(1, lastDay);
}

DateTime nextBusinessDay(DateTime original, Set<String> holidays) {
  var date = dateOnly(original);
  while (date.weekday == DateTime.saturday ||
      date.weekday == DateTime.sunday ||
      holidays.contains(toIsoDate(date))) {
    date = date.add(const Duration(days: 1));
  }
  return date;
}

DateTime dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

String toIsoDate(DateTime date) {
  final normalized = dateOnly(date);
  return normalized.toIso8601String().split('T').first;
}

List<(DateTime, String)> defaultGeorgianHolidays(int year) {
  return [
    (DateTime(year, 1, 1), 'ახალი წელი'),
    (DateTime(year, 1, 2), 'ახალი წელი'),
    (DateTime(year, 1, 7), 'შობა'),
    (DateTime(year, 1, 19), 'ნათლისღება'),
    (DateTime(year, 3, 3), 'დედის დღე'),
    (DateTime(year, 3, 8), 'ქალთა საერთაშორისო დღე'),
    (DateTime(year, 4, 9), 'ეროვნული ერთიანობის დღე'),
    (DateTime(year, 5, 9), 'ფაშიზმზე გამარჯვების დღე'),
    (DateTime(year, 5, 12), 'წმინდა ანდრია პირველწოდებულის დღე'),
    (DateTime(year, 5, 26), 'დამოუკიდებლობის დღე'),
    (DateTime(year, 8, 28), 'მარიამობა'),
    (DateTime(year, 10, 14), 'სვეტიცხოვლობა'),
    (DateTime(year, 11, 23), 'გიორგობა'),
  ];
}

extension FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
