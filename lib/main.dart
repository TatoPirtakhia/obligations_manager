import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'app_database.dart';
import 'notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDatabase.instance.database;
  await NotificationService.instance.initialize();
  runApp(const ObligationsApp());
}

class ObligationsApp extends StatefulWidget {
  const ObligationsApp({super.key});

  @override
  State<ObligationsApp> createState() => _ObligationsAppState();
}

class _ObligationsAppState extends State<ObligationsApp> {
  ThemeMode _themeMode = ThemeMode.system;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF11615C);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ვალდებულებები',
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        scaffoldBackgroundColor: const Color(0xFFF7F8F5),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      home: HomeScreen(
        onThemeChanged: (mode) => setState(() => _themeMode = mode),
        themeMode: _themeMode,
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onThemeChanged,
    required this.themeMode,
  });

  final ValueChanged<ThemeMode> onThemeChanged;
  final ThemeMode themeMode;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _db = AppDatabase.instance;
  var _loading = true;
  var _banks = <Bank>[];
  var _schedules = <PaymentSchedule>[];
  AppSummary? _summary;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    final banks = await _db.getBanks();
    final schedules = await _db.getSchedules(includePaid: true);
    final summary = await _db.getSummary();
    final notificationSchedules = await _db.getPendingNotificationSchedules();
    await NotificationService.instance.rescheduleAll(notificationSchedules);
    if (!mounted) {
      return;
    }
    setState(() {
      _banks = banks;
      _schedules = schedules;
      _summary = summary;
      _loading = false;
    });
  }

  Future<void> _markPaid(PaymentSchedule schedule) async {
    await _db.markPaid(schedule.id);
    await _reload();
  }

  Future<void> _openAddBank() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const AddBankSheet(),
    );
    if (created == true) {
      await _reload();
    }
  }

  Future<void> _openAddObligation() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AddObligationSheet(banks: _banks),
    );
    if (created == true) {
      await _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ვალდებულებები'),
        actions: [
          IconButton(
            tooltip: 'თემა',
            onPressed: () {
              widget.onThemeChanged(
                widget.themeMode == ThemeMode.dark
                    ? ThemeMode.light
                    : ThemeMode.dark,
              );
            },
            icon: Icon(
              widget.themeMode == ThemeMode.dark
                  ? Icons.light_mode
                  : Icons.dark_mode,
            ),
          ),
          IconButton(
            tooltip: 'განახლება',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  if (summary != null) SummaryHeader(summary: summary),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _openAddObligation,
                        icon: const Icon(Icons.add),
                        label: const Text('ვალდებულება'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _openAddBank,
                        icon: const Icon(Icons.account_balance),
                        label: const Text('ბანკი'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'გადახდების გრაფიკი',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  if (_schedules.isEmpty)
                    const EmptyState()
                  else
                    for (final schedule in _schedules)
                      PaymentCard(
                        schedule: schedule,
                        onMarkPaid: () => _markPaid(schedule),
                      ),
                ],
              ),
            ),
    );
  }
}

class SummaryHeader extends StatelessWidget {
  const SummaryHeader({super.key, required this.summary});

  final AppSummary summary;

  @override
  Widget build(BuildContext context) {
    final next = summary.nextPayment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'დღეს გადასახდელია',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                '${money(summary.dueTodayTotal)} GEL',
                style: Theme.of(
                  context,
                ).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text('${summary.dueTodayCount} ვალდებულება'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: MetricTile(
                label: 'ამ თვეში',
                value: '${money(summary.monthTotal)} GEL',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: MetricTile(
                label: 'გადახდილია',
                value: '${money(summary.monthPaidTotal)} GEL',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        MetricTile(
          label: summary.overdueTotal > 0 ? 'დაგვიანებულია' : 'შემდეგი გადახდა',
          value: summary.overdueTotal > 0
              ? '${money(summary.overdueTotal)} GEL'
              : next == null
              ? 'არ არის'
              : '${formatDate(next.adjustedPaymentDate)} - ${next.bankName}',
          tone: summary.overdueTotal > 0 ? MetricTone.danger : MetricTone.info,
        ),
      ],
    );
  }
}

enum MetricTone { neutral, danger, info }

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.tone = MetricTone.neutral,
  });

  final String label;
  final String value;
  final MetricTone tone;

  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      MetricTone.danger => Theme.of(context).colorScheme.errorContainer,
      MetricTone.info => Theme.of(context).colorScheme.secondaryContainer,
      MetricTone.neutral => Theme.of(
        context,
      ).colorScheme.surfaceContainerHighest,
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class PaymentCard extends StatelessWidget {
  const PaymentCard({
    super.key,
    required this.schedule,
    required this.onMarkPaid,
  });

  final PaymentSchedule schedule;
  final VoidCallback onMarkPaid;

  @override
  Widget build(BuildContext context) {
    final status = statusLabel(schedule.status);
    final color = statusColor(context, schedule.status);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.16),
                  child: Icon(Icons.account_balance, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        schedule.obligationTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(schedule.bankName),
                    ],
                  ),
                ),
                Text(
                  '${money(schedule.amount)} ${schedule.currency}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.event,
                  size: 18,
                  color: Theme.of(context).colorScheme.outline,
                ),
                const SizedBox(width: 6),
                Expanded(child: Text(formatDate(schedule.adjustedPaymentDate))),
                Chip(
                  label: Text(status),
                  backgroundColor: color.withValues(alpha: 0.14),
                  side: BorderSide.none,
                ),
              ],
            ),
            if (schedule.status != PaymentStatus.paid) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onMarkPaid,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('გადახდილად მონიშვნა'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: const Column(
        children: [
          Icon(Icons.event_note, size: 42),
          SizedBox(height: 10),
          Text('ჯერ ვალდებულება არ არის დამატებული'),
        ],
      ),
    );
  }
}

class AddBankSheet extends StatefulWidget {
  const AddBankSheet({super.key});

  @override
  State<AddBankSheet> createState() => _AddBankSheetState();
}

class _AddBankSheetState extends State<AddBankSheet> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    await AppDatabase.instance.addBank(_name.text);
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      title: 'ბანკის დამატება',
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'ბანკის სახელი',
                prefixIcon: Icon(Icons.account_balance),
              ),
              validator: requiredText,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('შენახვა'),
            ),
          ],
        ),
      ),
    );
  }
}

class AddObligationSheet extends StatefulWidget {
  const AddObligationSheet({super.key, required this.banks});

  final List<Bank> banks;

  @override
  State<AddObligationSheet> createState() => _AddObligationSheetState();
}

class _AddObligationSheetState extends State<AddObligationSheet> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _months = TextEditingController(text: '12');
  final _note = TextEditingController();
  Bank? _bank;
  String _type = 'სესხი';
  String _currency = 'GEL';
  int _paymentDay = DateTime.now().day;
  DateTime _firstPaymentDate = DateTime.now();
  var _autoAdjust = true;
  var _notifications = true;

  @override
  void initState() {
    super.initState();
    _bank = widget.banks.firstOrNull;
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _months.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickFirstDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _firstPaymentDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2045),
    );
    if (picked != null) {
      setState(() {
        _firstPaymentDate = picked;
        _paymentDay = picked.day;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _bank == null) {
      return;
    }
    await AppDatabase.instance.addObligation(
      bankId: _bank!.id,
      title: _title.text,
      type: _type,
      monthlyPaymentAmount: double.parse(_amount.text.replaceAll(',', '.')),
      currency: _currency,
      paymentDay: _paymentDay,
      firstPaymentDate: _firstPaymentDate,
      numberOfMonths: int.parse(_months.text),
      autoAdjustToBusinessDay: _autoAdjust,
      notificationEnabled: _notifications,
      note: _note.text,
    );
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      title: 'ვალდებულების დამატება',
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            DropdownButtonFormField<Bank>(
              initialValue: _bank,
              decoration: const InputDecoration(
                labelText: 'ბანკი / ორგანიზაცია',
                prefixIcon: Icon(Icons.account_balance),
              ),
              items: [
                for (final bank in widget.banks)
                  DropdownMenuItem(value: bank, child: Text(bank.name)),
              ],
              onChanged: (value) => setState(() => _bank = value),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'ვალდებულების სახელი',
                prefixIcon: Icon(Icons.edit_note),
              ),
              validator: requiredText,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'ტიპი'),
              items: const [
                DropdownMenuItem(value: 'სესხი', child: Text('სესხი')),
                DropdownMenuItem(value: 'განვადება', child: Text('განვადება')),
                DropdownMenuItem(
                  value: 'საკრედიტო ბარათი',
                  child: Text('საკრედიტო ბარათი'),
                ),
                DropdownMenuItem(value: 'სხვა', child: Text('სხვა')),
              ],
              onChanged: (value) => setState(() => _type = value ?? _type),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _amount,
                    decoration: const InputDecoration(
                      labelText: 'თვიური თანხა',
                      prefixIcon: Icon(Icons.payments),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: positiveNumber,
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 112,
                  child: DropdownButtonFormField<String>(
                    initialValue: _currency,
                    decoration: const InputDecoration(labelText: 'ვალუტა'),
                    items: const [
                      DropdownMenuItem(value: 'GEL', child: Text('GEL')),
                      DropdownMenuItem(value: 'USD', child: Text('USD')),
                      DropdownMenuItem(value: 'EUR', child: Text('EUR')),
                    ],
                    onChanged: (value) =>
                        setState(() => _currency = value ?? _currency),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _months,
                    decoration: const InputDecoration(
                      labelText: 'თვეების რაოდენობა',
                      prefixIcon: Icon(Icons.calendar_month),
                    ),
                    keyboardType: TextInputType.number,
                    validator: positiveInt,
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.tonalIcon(
                  onPressed: _pickFirstDate,
                  icon: const Icon(Icons.event),
                  label: Text(formatDate(_firstPaymentDate)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _paymentDay.clamp(1, 31),
              decoration: const InputDecoration(labelText: 'გადახდის დღე'),
              items: [
                for (var day = 1; day <= 31; day++)
                  DropdownMenuItem(value: day, child: Text('$day')),
              ],
              onChanged: (value) =>
                  setState(() => _paymentDay = value ?? _paymentDay),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _autoAdjust,
              onChanged: (value) => setState(() => _autoAdjust = value),
              title: const Text('უქმე დღიდან სამუშაო დღეზე გადატანა'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _notifications,
              onChanged: (value) => setState(() => _notifications = value),
              title: const Text('შეტყობინებების ჩართვა'),
            ),
            TextFormField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'შენიშვნა',
                prefixIcon: Icon(Icons.notes),
              ),
              minLines: 1,
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('შენახვა'),
            ),
          ],
        ),
      ),
    );
  }
}

class SheetFrame extends StatelessWidget {
  const SheetFrame({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

String? requiredText(String? value) {
  if (value == null || value.trim().isEmpty) {
    return 'შეავსეთ ველი';
  }
  return null;
}

String? positiveNumber(String? value) {
  final parsed = double.tryParse((value ?? '').replaceAll(',', '.'));
  if (parsed == null || parsed <= 0) {
    return 'შეიყვანეთ სწორი თანხა';
  }
  return null;
}

String? positiveInt(String? value) {
  final parsed = int.tryParse(value ?? '');
  if (parsed == null || parsed <= 0) {
    return 'შეიყვანეთ სწორი რაოდენობა';
  }
  return null;
}

String money(double value) => NumberFormat('#,##0.00').format(value);

String formatDate(DateTime date) => DateFormat('dd.MM.yyyy').format(date);

String statusLabel(PaymentStatus status) {
  return switch (status) {
    PaymentStatus.paid => 'გადახდილია',
    PaymentStatus.dueToday => 'დღეს',
    PaymentStatus.overdue => 'დაგვიანებული',
    PaymentStatus.upcoming => 'მომავალი',
  };
}

Color statusColor(BuildContext context, PaymentStatus status) {
  return switch (status) {
    PaymentStatus.paid => Colors.green,
    PaymentStatus.dueToday => Colors.orange,
    PaymentStatus.overdue => Theme.of(context).colorScheme.error,
    PaymentStatus.upcoming => Colors.blue,
  };
}
