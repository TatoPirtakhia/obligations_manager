import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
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
    const seed = Color(0xFF0F6B5D);
    final lightScheme = ColorScheme.fromSeed(seedColor: seed);
    final darkScheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ვალდებულებები',
      themeMode: _themeMode,
      theme: _theme(lightScheme, const Color(0xFFF5F7F4)),
      darkTheme: _theme(darkScheme, const Color(0xFF101817)),
      home: HomeScreen(
        onThemeChanged: (mode) => setState(() => _themeMode = mode),
        themeMode: _themeMode,
      ),
    );
  }

  ThemeData _theme(ColorScheme scheme, Color scaffold) {
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      scaffoldBackgroundColor: scaffold,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: scheme.surface.withValues(alpha: 0.84),
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface.withValues(alpha: 0.76),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.54),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface.withValues(alpha: 0.92),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
        ),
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
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  var _loading = true;
  var _banks = <Bank>[];
  var _schedules = <PaymentSchedule>[];
  AppSummary? _summary;

  List<PaymentSchedule> get _dueToday => _schedules
      .where((item) => item.status == PaymentStatus.dueToday)
      .toList();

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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      key: _scaffoldKey,
      endDrawer: DueTodayDrawer(schedules: _dueToday),
      appBar: AppBar(
        title: const Text('ვალდებულებები'),
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: const SizedBox.expand(),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'თემა',
            onPressed: () {
              widget.onThemeChanged(isDark ? ThemeMode.light : ThemeMode.dark);
            },
            icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode),
          ),
          IconButton(
            tooltip: 'განახლება',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Stack(
        children: [
          const AppBackdrop(),
          _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      if (summary != null)
                        SummaryHeader(
                          summary: summary,
                          onDueTodayTap: () =>
                              _scaffoldKey.currentState?.openEndDrawer(),
                        ),
                      const SizedBox(height: 16),
                      BankStrip(banks: _banks),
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
        ],
      ),
    );
  }
}

class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer.withValues(alpha: 0.58),
            Theme.of(context).scaffoldBackgroundColor,
            scheme.tertiaryContainer.withValues(alpha: 0.42),
          ],
        ),
      ),
      child: const SizedBox.expand(),
    );
  }
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Material(
          color: scheme.surface.withValues(alpha: 0.66),
          child: InkWell(
            onTap: onTap,
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.42),
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class SummaryHeader extends StatelessWidget {
  const SummaryHeader({
    super.key,
    required this.summary,
    required this.onDueTodayTap,
  });

  final AppSummary summary;
  final VoidCallback onDueTodayTap;

  @override
  Widget build(BuildContext context) {
    final next = summary.nextPayment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassPanel(
          onTap: onDueTodayTap,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.today),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'დღეს გადასახდელია',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${money(summary.dueTodayTotal)} GEL',
                style: Theme.of(
                  context,
                ).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800),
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

class DueTodayDrawer extends StatelessWidget {
  const DueTodayDrawer({super.key, required this.schedules});

  final List<PaymentSchedule> schedules;

  @override
  Widget build(BuildContext context) {
    final total = schedules.fold<double>(0, (sum, item) => sum + item.amount);
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'დღევანდელი ჯამი',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${money(total)} GEL',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            if (schedules.isEmpty)
              const EmptyState(message: 'დღეს გადასახდელი არ არის')
            else
              for (final schedule in schedules)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: BankLogo(
                    name: schedule.bankName,
                    logoPath: schedule.bankLogoPath,
                  ),
                  title: Text(schedule.bankName),
                  subtitle: Text(
                    '${schedule.obligationType} • ${schedule.obligationTitle}',
                  ),
                  trailing: Text(
                    '${money(schedule.amount)} ${schedule.currency}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class BankStrip extends StatelessWidget {
  const BankStrip({super.key, required this.banks});

  final List<Bank> banks;

  @override
  Widget build(BuildContext context) {
    if (banks.isEmpty) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemBuilder: (context, index) {
          final bank = banks[index];
          return SizedBox(
            width: 132,
            child: GlassPanel(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BankLogo(name: bank.name, logoPath: bank.logoPath),
                  const Spacer(),
                  Text(
                    bank.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ],
              ),
            ),
          );
        },
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemCount: banks.length,
      ),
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
    return GlassPanel(
      padding: const EdgeInsets.all(14),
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
          const SizedBox(height: 3),
          Container(height: 3, width: 36, color: color),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassPanel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                BankLogo(
                  name: schedule.bankName,
                  logoPath: schedule.bankLogoPath,
                  accent: color,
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
                      Text('${schedule.bankName} • ${schedule.obligationType}'),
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
            Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  size: 18,
                  color: Theme.of(context).colorScheme.outline,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${schedule.notificationLeadDays} დღით ადრე • '
                    '${notificationRepeatLabel(schedule.notificationRepeatMode)} '
                    '${schedule.notificationTime}',
                  ),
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

class BankLogo extends StatelessWidget {
  const BankLogo({super.key, required this.name, this.logoPath, this.accent});

  final String name;
  final String? logoPath;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final colors = bankColors(logoPath ?? name);
    return CircleAvatar(
      radius: 22,
      backgroundColor: colors.$1.withValues(alpha: 0.16),
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [accent ?? colors.$1, colors.$2],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          bankInitials(name),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.message = 'ჯერ ვალდებულება არ არის დამატებული',
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Icon(Icons.event_note, size: 42),
          const SizedBox(height: 10),
          Text(message),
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
    await AppDatabase.instance.addBank(_name.text, logoPath: _name.text);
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
  final _contract = TextEditingController();
  Bank? _bank;
  String _type = 'სესხი';
  String _currency = 'GEL';
  int _paymentDay = DateTime.now().day;
  DateTime _firstPaymentDate = DateTime.now();
  var _autoAdjust = true;
  var _notifications = true;
  int _notificationLeadDays = 1;
  TimeOfDay _notificationTime = const TimeOfDay(hour: 9, minute: 0);
  String _notificationRepeatMode = 'once';
  var _aiLoading = false;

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
    _contract.dispose();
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

  Future<void> _pickNotificationTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _notificationTime,
    );
    if (picked != null) {
      setState(() => _notificationTime = picked);
    }
  }

  Future<void> _fillFromAi() async {
    if (_contract.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ჩასვით ხელშეკრულების ტექსტი')),
      );
      return;
    }
    setState(() => _aiLoading = true);
    try {
      final draft = await ContractAiService().draftFromContract(_contract.text);
      if (!mounted) {
        return;
      }
      setState(() {
        _title.text = draft.title ?? _title.text;
        _amount.text =
            draft.monthlyPaymentAmount?.toStringAsFixed(2) ?? _amount.text;
        _months.text = draft.numberOfMonths?.toString() ?? _months.text;
        _currency = draft.currency ?? _currency;
        _type = draft.type ?? _type;
        _paymentDay = draft.paymentDay ?? _paymentDay;
        _firstPaymentDate = draft.firstPaymentDate ?? _firstPaymentDate;
        final bankName = draft.bankName?.toLowerCase();
        if (bankName != null) {
          _bank =
              widget.banks.firstWhereOrNull(
                (bank) => bank.name.toLowerCase().contains(bankName),
              ) ??
              _bank;
        }
        _note.text = draft.note ?? _note.text;
      });
    } finally {
      if (mounted) {
        setState(() => _aiLoading = false);
      }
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
      notificationLeadDays: _notificationLeadDays,
      notificationTime: formatTimeOfDay(_notificationTime),
      notificationRepeatMode: _notificationRepeatMode,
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
            TextFormField(
              controller: _contract,
              decoration: const InputDecoration(
                labelText: 'ხელშეკრულების ტექსტი AI შევსებისთვის',
                prefixIcon: Icon(Icons.auto_awesome),
              ),
              minLines: 2,
              maxLines: 5,
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: _aiLoading ? null : _fillFromAi,
                icon: _aiLoading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_fix_high),
                label: const Text('AI-ით შევსება'),
              ),
            ),
            const SizedBox(height: 12),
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
                DropdownMenuItem(value: 'იპოთეკა', child: Text('იპოთეკა')),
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
            if (_notifications) ...[
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _notificationLeadDays,
                      decoration: const InputDecoration(
                        labelText: 'რამდენი დღით ადრე',
                      ),
                      items: const [
                        DropdownMenuItem(value: 0, child: Text('იმავე დღეს')),
                        DropdownMenuItem(value: 1, child: Text('1 დღით ადრე')),
                        DropdownMenuItem(value: 3, child: Text('3 დღით ადრე')),
                        DropdownMenuItem(value: 7, child: Text('7 დღით ადრე')),
                      ],
                      onChanged: (value) => setState(
                        () => _notificationLeadDays =
                            value ?? _notificationLeadDays,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonalIcon(
                    onPressed: _pickNotificationTime,
                    icon: const Icon(Icons.schedule),
                    label: Text(formatTimeOfDay(_notificationTime)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _notificationRepeatMode,
                decoration: const InputDecoration(
                  labelText: 'შეტყობინების სიხშირე',
                ),
                items: const [
                  DropdownMenuItem(value: 'once', child: Text('ერთჯერადად')),
                  DropdownMenuItem(
                    value: 'daily',
                    child: Text('ყოველდღე ვადამდე'),
                  ),
                  DropdownMenuItem(
                    value: 'weekly',
                    child: Text('ყოველ კვირას'),
                  ),
                ],
                onChanged: (value) => setState(
                  () => _notificationRepeatMode =
                      value ?? _notificationRepeatMode,
                ),
              ),
            ],
            const SizedBox(height: 12),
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

class ContractDraft {
  const ContractDraft({
    this.bankName,
    this.title,
    this.type,
    this.monthlyPaymentAmount,
    this.currency,
    this.paymentDay,
    this.firstPaymentDate,
    this.numberOfMonths,
    this.note,
  });

  final String? bankName;
  final String? title;
  final String? type;
  final double? monthlyPaymentAmount;
  final String? currency;
  final int? paymentDay;
  final DateTime? firstPaymentDate;
  final int? numberOfMonths;
  final String? note;

  factory ContractDraft.fromJson(Map<String, dynamic> json) {
    return ContractDraft(
      bankName: json['bankName'] as String?,
      title: json['title'] as String?,
      type: json['type'] as String?,
      monthlyPaymentAmount: (json['monthlyPaymentAmount'] as num?)?.toDouble(),
      currency: json['currency'] as String?,
      paymentDay: json['paymentDay'] as int?,
      firstPaymentDate: json['firstPaymentDate'] == null
          ? null
          : DateTime.tryParse(json['firstPaymentDate'] as String),
      numberOfMonths: json['numberOfMonths'] as int?,
      note: json['note'] as String?,
    );
  }
}

class ContractAiService {
  static const _endpoint = String.fromEnvironment('CONTRACT_AI_ENDPOINT');

  Future<ContractDraft> draftFromContract(String text) async {
    if (_endpoint.isEmpty) {
      return _localDraft(text);
    }

    final response = await http.post(
      Uri.parse(_endpoint),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'task': 'extract_obligation_fields',
        'language': 'ka',
        'contractText': text,
        'schema': {
          'bankName': 'string',
          'title': 'string',
          'type': 'სესხი | განვადება | იპოთეკა | საკრედიტო ბარათი | სხვა',
          'monthlyPaymentAmount': 'number',
          'currency': 'GEL | USD | EUR',
          'paymentDay': '1-31',
          'firstPaymentDate': 'YYYY-MM-DD',
          'numberOfMonths': 'integer',
          'note': 'string',
        },
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return _localDraft(text);
    }
    return ContractDraft.fromJson(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
    );
  }

  ContractDraft _localDraft(String text) {
    final lower = text.toLowerCase();
    final amount = RegExp(
      r'(\d+(?:[.,]\d{1,2})?)\s*(gel|₾|usd|eur)',
      caseSensitive: false,
    ).firstMatch(text);
    final months = RegExp(
      r'(\d{1,3})\s*(თვე|თვის|month)',
      caseSensitive: false,
    ).firstMatch(lower);
    final day = RegExp(
      r'(\d{1,2})\s*(რიცხვ|დღ)',
      caseSensitive: false,
    ).firstMatch(lower);
    final date = RegExp(
      r'(\d{4})[-./](\d{1,2})[-./](\d{1,2})',
    ).firstMatch(text);
    final bank = [
      'tbc',
      'bog',
      'liberty',
      'basis',
      'credo',
      'cartu',
      'procredit',
      'terabank',
    ].firstWhereOrNull(lower.contains);

    return ContractDraft(
      bankName: bank,
      title: lower.contains('იპოთეკ')
          ? 'იპოთეკური ვალდებულება'
          : 'ხელშეკრულებით დამატებული',
      type: lower.contains('იპოთეკ')
          ? 'იპოთეკა'
          : lower.contains('განვად')
          ? 'განვადება'
          : 'სესხი',
      monthlyPaymentAmount: amount == null
          ? null
          : double.tryParse(amount.group(1)!.replaceAll(',', '.')),
      currency: amount?.group(2)?.replaceAll('₾', 'GEL').toUpperCase(),
      paymentDay: day == null ? null : int.tryParse(day.group(1)!),
      firstPaymentDate: date == null
          ? null
          : DateTime.tryParse(
              '${date.group(1)!}-${date.group(2)!.padLeft(2, '0')}-${date.group(3)!.padLeft(2, '0')}',
            ),
      numberOfMonths: months == null ? null : int.tryParse(months.group(1)!),
      note: 'შევსებულია ხელშეკრულების ტექსტიდან',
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

String formatTimeOfDay(TimeOfDay time) {
  return '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
}

String statusLabel(PaymentStatus status) {
  return switch (status) {
    PaymentStatus.paid => 'გადახდილია',
    PaymentStatus.dueToday => 'დღეს',
    PaymentStatus.overdue => 'დაგვიანებული',
    PaymentStatus.upcoming => 'მომავალი',
  };
}

String notificationRepeatLabel(String value) {
  return switch (value) {
    'daily' => 'ყოველდღე',
    'weekly' => 'ყოველ კვირას',
    _ => 'ერთჯერადად',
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

String bankInitials(String value) {
  final parts = value
      .replaceAll('/', ' ')
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) {
    return 'B';
  }
  return parts
      .take(2)
      .map((part) => part.characters.first)
      .join()
      .toUpperCase();
}

(Color, Color) bankColors(String key) {
  final normalized = key.toLowerCase();
  if (normalized.contains('tbc')) {
    return (const Color(0xFF00A3E0), const Color(0xFF004B8D));
  }
  if (normalized.contains('bog')) {
    return (const Color(0xFFFF6B2C), const Color(0xFF7A1E18));
  }
  if (normalized.contains('liberty')) {
    return (const Color(0xFFE4002B), const Color(0xFF6F1624));
  }
  if (normalized.contains('basis')) {
    return (const Color(0xFF2F855A), const Color(0xFF174E37));
  }
  if (normalized.contains('credo')) {
    return (const Color(0xFF8A2BE2), const Color(0xFF27316C));
  }
  if (normalized.contains('cartu')) {
    return (const Color(0xFFB68D40), const Color(0xFF4D3920));
  }
  if (normalized.contains('procredit')) {
    return (const Color(0xFF009A44), const Color(0xFF0057A3));
  }
  if (normalized.contains('tera')) {
    return (const Color(0xFF1E88E5), const Color(0xFF263238));
  }
  return (const Color(0xFF0F6B5D), const Color(0xFF305D73));
}

extension FirstWhereOrNull<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T item) test) {
    for (final item in this) {
      if (test(item)) {
        return item;
      }
    }
    return null;
  }
}
