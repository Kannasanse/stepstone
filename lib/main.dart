import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/finance_data.dart';
import 'models/dashboard_range.dart';
import 'screens/gemini_settings_screen.dart';
import 'screens/financial_goals_screen.dart';
import 'services/account_backup_service.dart';
import 'screens/spend_analyser_screen.dart';
import 'screens/category_manager_screen.dart';
import 'screens/loan_manager_screen.dart';
import 'screens/scheduled_payments_screen.dart';
import 'screens/transaction_form_screen.dart';
import 'services/attachment_storage.dart';
import 'services/app_lock_service.dart';
import 'services/finance_csv_backup_service.dart';
import 'services/finance_csv_importer.dart';
import 'services/gemini_ai_service.dart';
import 'services/loan_amortization.dart';
import 'services/local_finance_store.dart';
import 'services/loan_service.dart';
import 'services/scheduled_payment_service.dart';
import 'widgets/category_icon_pack.dart';
import 'widgets/app_lock_gate.dart';
import 'widgets/dashboard_range_picker.dart';
import 'widgets/image_attachment_preview.dart';
import 'widgets/loading_skeleton.dart';
import 'widgets/transaction_breakdown_chart.dart';

const _dashboardWidgetOrderPreferenceKey = 'dashboard_widget_order_v1';
const _geminiConfiguredPreferenceKey = 'gemini_ai_configured_v1';
const _appLockPreferenceKey = 'app_lock_enabled_v1';
const _defaultDashboardWidgetOrder = [
  'overview',
  'upcoming',
  'activity',
  'chart',
];

List<String> _normalizeDashboardWidgetOrder(List<String>? savedOrder) {
  final order = <String>[];
  for (final id in savedOrder ?? const <String>[]) {
    if (_defaultDashboardWidgetOrder.contains(id) && !order.contains(id)) {
      order.add(id);
    }
  }
  for (final id in _defaultDashboardWidgetOrder) {
    if (!order.contains(id)) order.add(id);
  }
  return order;
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FinanceTrackerApp());
}

class FinanceTrackerApp extends StatefulWidget {
  const FinanceTrackerApp({this.geminiAiService, super.key});

  final GeminiAiService? geminiAiService;

  @override
  State<FinanceTrackerApp> createState() => _FinanceTrackerAppState();
}

class _FinanceTrackerAppState extends State<FinanceTrackerApp> {
  late final GeminiAiService _geminiAiService =
      widget.geminiAiService ?? GeminiAiService();
  late final AppLockService _appLockService = AppLockService();
  late final Future<
      ({
        FinanceData data,
        LocalFinanceStore store,
        List<String> dashboardWidgetOrder,
        bool geminiConfigured,
        bool appLockEnabled,
      })> _startup = _load();
  AppThemeMode? _themeModeOverride;
  bool? _appLockEnabledOverride;

  Future<
      ({
        FinanceData data,
        LocalFinanceStore store,
        List<String> dashboardWidgetOrder,
        bool geminiConfigured,
        bool appLockEnabled,
      })> _load() async {
    final preferences = await SharedPreferences.getInstance();
    final store = LocalFinanceStore(preferences);
    final data = await store.load();
    final now = DateTime.now();
    final withEmiDrafts = LoanService.generateDueDrafts(data, now);
    final withDueDrafts =
        ScheduledPaymentService.generateDueDrafts(withEmiDrafts, now);
    if (!identical(withDueDrafts, data)) await store.save(withDueDrafts);
    return (
      data: withDueDrafts,
      store: store,
      dashboardWidgetOrder: _normalizeDashboardWidgetOrder(
        preferences.getStringList(_dashboardWidgetOrderPreferenceKey),
      ),
      geminiConfigured:
          preferences.getBool(_geminiConfiguredPreferenceKey) ?? false,
      appLockEnabled: preferences.getBool(_appLockPreferenceKey) ?? false,
    );
  }

  Future<void> _updateAppLock(bool enabled) async {
    if (enabled && !await _appLockService.isDeviceSupported()) {
      throw StateError(
        'Set up a device screen lock or biometric in Android Settings first.',
      );
    }
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setBool(_appLockPreferenceKey, enabled);
    if (!saved) throw StateError('The app lock setting could not be saved.');
    if (mounted) setState(() => _appLockEnabledOverride = enabled);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<
          ({
            FinanceData data,
            LocalFinanceStore store,
            List<String> dashboardWidgetOrder,
            bool geminiConfigured,
            bool appLockEnabled,
          })>(
        future: _startup,
        builder: (context, snapshot) {
          final themeMode = _themeModeOverride ??
              snapshot.data?.data.themeMode ??
              AppThemeMode.system;
          final appLockEnabled =
              _appLockEnabledOverride ?? snapshot.data?.appLockEnabled ?? false;
          return MaterialApp(
            title: 'Talli',
            debugShowCheckedModeBanner: false,
            theme: _appTheme(Brightness.light),
            darkTheme: _appTheme(Brightness.dark),
            themeMode: _materialThemeMode(themeMode),
            home: snapshot.hasError
                ? _StartupError(message: snapshot.error.toString())
                : !snapshot.hasData
                    ? const FinanceLoadingSkeleton()
                    : AppLockGate(
                        enabled: appLockEnabled,
                        service: _appLockService,
                        child: FinanceHomeScreen(
                          initialData: snapshot.data!.data,
                          store: snapshot.data!.store,
                          initialDashboardWidgetOrder:
                              snapshot.data!.dashboardWidgetOrder,
                          initialGeminiConfigured:
                              snapshot.data!.geminiConfigured,
                          geminiAiService: _geminiAiService,
                          appLockEnabled: appLockEnabled,
                          onAppLockChanged: _updateAppLock,
                          onThemeModeChanged: (mode) {
                            setState(() => _themeModeOverride = mode);
                          },
                        ),
                      ),
          );
        },
      );
}

ThemeMode _materialThemeMode(AppThemeMode mode) => switch (mode) {
      AppThemeMode.system => ThemeMode.system,
      AppThemeMode.light => ThemeMode.light,
      AppThemeMode.dark => ThemeMode.dark,
    };

ThemeData _appTheme(Brightness brightness) {
  const seedColor = Color(0xFF176B58);
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: brightness,
    surface: isDark ? const Color(0xFF171B19) : const Color(0xFFF7F8F5),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor:
        isDark ? const Color(0xFF121614) : const Color(0xFFF7F8F5),
    appBarTheme: AppBarTheme(
      backgroundColor:
          isDark ? const Color(0xFF121614) : const Color(0xFFF7F8F5),
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: seedColor, width: 1.5),
      ),
    ),
  );
}

class _StartupError extends StatelessWidget {
  const _StartupError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 44),
                const SizedBox(height: 12),
                const Text(
                  'Could not open your finance data',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(message, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      );
}

class FinanceHomeScreen extends StatefulWidget {
  const FinanceHomeScreen({
    required this.initialData,
    required this.store,
    required this.initialDashboardWidgetOrder,
    required this.initialGeminiConfigured,
    required this.geminiAiService,
    required this.appLockEnabled,
    required this.onAppLockChanged,
    required this.onThemeModeChanged,
    super.key,
  });

  final FinanceData initialData;
  final LocalFinanceStore store;
  final List<String> initialDashboardWidgetOrder;
  final bool initialGeminiConfigured;
  final GeminiAiService geminiAiService;
  final bool appLockEnabled;
  final Future<void> Function(bool) onAppLockChanged;
  final ValueChanged<AppThemeMode> onThemeModeChanged;

  @override
  State<FinanceHomeScreen> createState() => _FinanceHomeScreenState();
}

class _FinanceHomeScreenState extends State<FinanceHomeScreen> {
  late FinanceData _data = widget.initialData;
  DashboardRange _dashboardRange = const DashboardRange.overall();
  TransactionKind? _filter;
  int _selectedIndex = 0;
  bool _saving = false;
  final Set<String> _selectedCategoryIds = {};
  late List<String> _dashboardWidgetOrder;
  late bool _geminiConfigured = widget.initialGeminiConfigured;

  @override
  void initState() {
    super.initState();
    _dashboardWidgetOrder = [...widget.initialDashboardWidgetOrder];
  }

  Future<void> _reorderDashboardWidgets(int oldIndex, int newIndex) async {
    final previousOrder = [..._dashboardWidgetOrder];
    final nextOrder = [..._dashboardWidgetOrder];
    final moved = nextOrder.removeAt(oldIndex);
    nextOrder.insert(newIndex, moved);
    setState(() => _dashboardWidgetOrder = nextOrder);

    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setStringList(
        _dashboardWidgetOrderPreferenceKey,
        nextOrder,
      );
      if (!saved) throw StateError('Dashboard layout was not saved.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _dashboardWidgetOrder = previousOrder);
      _showMessage('Could not save your dashboard layout: $error');
    }
  }

  Future<bool> _saveData(FinanceData next) async {
    if (_saving) return false;
    setState(() => _saving = true);
    try {
      await widget.store.save(next);
      if (mounted) setState(() => _data = next);
      return true;
    } catch (error) {
      if (mounted) _showMessage('Could not save your changes: $error');
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openForm([
    FinanceTransaction? transaction,
    bool confirmScheduledPayment = false,
  ]) async {
    final result = await Navigator.of(context).push<FinanceTransaction>(
      MaterialPageRoute(
        builder: (_) => TransactionFormScreen(
          categories: _data.categories,
          geminiAiService: widget.geminiAiService,
          geminiSuggestionsEnabled: _geminiConfigured,
          existing: transaction,
          confirmDraft: confirmScheduledPayment,
        ),
      ),
    );
    if (result == null || !mounted) return;

    final transactions = [..._data.transactions];
    final index = transactions.indexWhere((item) => item.id == result.id);
    if (index < 0) {
      transactions.add(result);
    } else {
      transactions[index] = result;
    }
    FinanceTransaction? previous;
    for (final item in _data.transactions) {
      if (item.id == result.id) {
        previous = item;
        break;
      }
    }
    if (previous?.loanId != null || result.loanId != null) {
      try {
        for (final loan in _data.loans) {
          LoanAmortization.calculate(
            loan,
            transactions: transactions,
            asOfDate: DateTime.now(),
          );
        }
      } on FormatException catch (error) {
        _showMessage('Could not save this EMI: ${error.message}');
        return;
      }
    }
    var updatedData = _data.copyWith(transactions: transactions);
    if (previous?.isDraft == true && !result.isDraft) {
      updatedData = ScheduledPaymentService.recordConfirmedPayment(
        updatedData,
        result,
      );
    }
    final now = DateTime.now();
    updatedData = LoanService.generateDueDrafts(updatedData, now);
    updatedData = ScheduledPaymentService.generateDueDrafts(updatedData, now);
    final saved = await _saveData(updatedData);
    if (saved && previous != null) {
      final retainedPaths = result.attachments.map((item) => item.path).toSet();
      await _deleteAttachments(
        previous.attachments
            .where((item) => !retainedPaths.contains(item.path))
            .toList(),
      );
    }
  }

  Future<void> _reviewScheduledPayment(FinanceTransaction draft) async {
    if (!draft.isDraft || draft.scheduledPaymentId == null) return;
    await _openForm(draft, true);
  }

  Future<void> _openScheduledPayments() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ScheduledPaymentsScreen(
          initialPayments: _data.scheduledPayments,
          categories: _data.categories,
          onChanged: _saveScheduledPayments,
        ),
      ),
    );
  }

  Future<void> _openFinancialGoals() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FinancialGoalsScreen(
          goals: _data.financialGoals,
          data: _data,
          service: widget.geminiAiService,
          onChanged: _saveFinancialGoals,
        ),
      ),
    );
  }

  Future<bool> _saveFinancialGoals(List<FinancialGoal> goals) =>
      _saveData(_data.copyWith(financialGoals: goals));

  Future<void> _openGeminiSettings() async {
    final configured = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => GeminiSettingsScreen(service: widget.geminiAiService),
      ),
    );
    if (configured == null || !mounted) return;
    setState(() => _geminiConfigured = configured);
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setBool(
        _geminiConfiguredPreferenceKey,
        configured,
      );
      if (!saved) throw StateError('Gemini setting was not saved.');
    } catch (error) {
      if (mounted) {
        _showMessage(
          'Gemini key is saved, but its enabled state could not be saved: $error',
        );
      }
    }
  }

  Future<void> _openSpendAnalyser() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SpendAnalyserScreen(
          data: _data,
          service: widget.geminiAiService,
        ),
      ),
    );
  }

  Future<bool> _saveScheduledPayments(
    List<FinanceScheduledPayment> payments,
  ) async {
    final now = DateTime.now();
    var next = _data.copyWith(scheduledPayments: payments);
    next = ScheduledPaymentService.generateDueDrafts(next, now);
    return _saveData(next);
  }

  Future<void> _deleteTransaction(FinanceTransaction transaction) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete transaction?'),
        content: Text(
          '“${transaction.description.trim().isEmpty ? transaction.subcategory : transaction.description}” will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (shouldDelete != true) return;

    final updatedData = LoanService.generateDueDrafts(
      _data.copyWith(
        transactions: _data.transactions
            .where((item) => item.id != transaction.id)
            .toList(),
      ),
      DateTime.now(),
    );
    final saved = await _saveData(updatedData);
    if (saved) await _deleteAttachments(transaction.attachments);
  }

  Future<void> _openCategories() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CategoryManagerScreen(
          categories: _data.categories,
          onChanged: (categories) {
            _saveData(_data.copyWith(categories: categories));
          },
        ),
      ),
    );
  }

  Future<void> _openLoans() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => LoanManagerScreen(
          initialLoans: _data.loans,
          transactions: _data.transactions,
          onChanged: _saveLoans,
        ),
      ),
    );
  }

  Future<bool> _saveLoans(List<FinanceLoan> loans) async {
    final loanIds = loans.map((loan) => loan.id).toSet();
    final oldLoans = {for (final loan in _data.loans) loan.id: loan};
    final changedLoanIds = {
      for (final loan in loans)
        if (oldLoans[loan.id] == null ||
            !oldLoans[loan.id]!.hasSameDetailsAs(loan))
          loan.id,
    };
    final transactions = _data.transactions
        .where(
          (transaction) =>
              !transaction.isDraft ||
              transaction.loanId == null ||
              (loanIds.contains(transaction.loanId) &&
                  !changedLoanIds.contains(transaction.loanId)),
        )
        .toList();
    final next = LoanService.generateDueDrafts(
      _data.copyWith(loans: loans, transactions: transactions),
      DateTime.now(),
    );
    return _saveData(next);
  }

  Future<void> _confirmDraft(FinanceTransaction draft) async {
    if (!draft.isDraft) return;
    final transactions = _data.transactions
        .map(
          (transaction) => transaction.id == draft.id
              ? transaction.withDraftStatus(false)
              : transaction,
        )
        .toList();
    if (draft.loanId != null) {
      for (final loan in _data.loans) {
        if (loan.id != draft.loanId) continue;
        try {
          LoanAmortization.calculate(
            loan,
            transactions: transactions,
            asOfDate: DateTime.now(),
          );
        } on FormatException catch (error) {
          if (mounted) {
            _showMessage(
              'This EMI cannot be confirmed because it conflicts with a saved preclosure: ${error.message}',
            );
          }
          return;
        }
        break;
      }
    }
    final saved = await _saveData(_data.copyWith(transactions: transactions));
    if (saved && mounted) _showMessage('EMI transaction saved.');
  }

  Future<void> _chooseDashboardRange(List<DateTime> transactionDates) async {
    final now = DateTime.now();
    final selected = await showModalBottomSheet<DashboardRange>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DashboardRangePicker(
        initialRange: _dashboardRange,
        transactionDates: transactionDates,
        now: now,
      ),
    );
    if (selected != null && mounted) {
      setState(() => _dashboardRange = selected);
    }
  }

  Future<void> _changeThemeMode(AppThemeMode mode) async {
    final saved = await _saveData(_data.copyWith(themeMode: mode));
    if (saved) widget.onThemeModeChanged(mode);
  }

  Future<void> _importCsv() async {
    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        withData: true,
      );
      if (selection == null || selection.files.isEmpty || !mounted) return;
      final bytes = selection.files.single.bytes;
      if (bytes == null) {
        throw StateError('The selected CSV file could not be read.');
      }

      final csv = utf8.decode(bytes);
      final updated = FinanceCsvImporter.importTransactions(csv, _data);
      final importedCount =
          updated.transactions.length - _data.transactions.length;
      final addedCategories =
          updated.categories.length - _data.categories.length;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Import $importedCount transactions?'),
          content: Text(
            'This will add $importedCount transactions and $addedCategories new categories. Existing entries will remain; duplicate rows are not filtered.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Import'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      final saved = await _saveData(updated);
      if (saved && mounted) {
        _showMessage('Imported $importedCount transactions.');
      }
    } on CsvImportException catch (error) {
      if (mounted) _showMessage('CSV import failed: ${error.message}');
    } on FormatException catch (error) {
      if (mounted) _showMessage('The CSV file is not valid UTF-8: $error');
    } catch (error) {
      if (mounted) _showMessage('Could not import the CSV file: $error');
    }
  }

  Future<void> _backupAccount() async {
    try {
      final path = await AccountBackupService().save(_data);
      if (path != null && mounted) {
        _showMessage('Backup saved to the selected location.');
      }
    } catch (error) {
      if (mounted) _showMessage('Could not save the backup: $error');
    }
  }

  Future<void> _backupCsvAccount() async {
    try {
      final path = await AccountBackupService().saveCsv(_data);
      if (path != null && mounted) {
        _showMessage('CSV account backup saved.');
      }
    } catch (error) {
      if (mounted) _showMessage('Could not save the CSV backup: $error');
    }
  }

  Future<void> _importCsvBackup() async {
    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['csv'],
        withData: true,
      );
      if (selection == null || selection.files.isEmpty || !mounted) return;
      final bytes = selection.files.single.bytes;
      if (bytes == null) {
        throw StateError('The selected CSV backup could not be read.');
      }

      final result = FinanceCsvBackupService.importBackup(
        utf8.decode(bytes),
        _data,
      );
      final additions = result.addedTransactions +
          result.addedCategories +
          result.addedLoans +
          result.addedScheduledPayments +
          result.addedFinancialGoals;
      final updates = result.updatedTransactions +
          result.updatedCategories +
          result.updatedLoans +
          result.updatedScheduledPayments +
          result.updatedFinancialGoals;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Merge account backup?'),
          content: Text(
            '$additions new records will be added and $updates matching records updated. '
            'Local records absent from the backup remain. Image files themselves are not included in CSV backups.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Merge backup'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      final now = DateTime.now();
      final withEmiDrafts = LoanService.generateDueDrafts(result.data, now);
      final withDueDrafts =
          ScheduledPaymentService.generateDueDrafts(withEmiDrafts, now);
      final saved = await _saveData(withDueDrafts);
      if (saved && mounted) _showMessage('CSV account backup imported.');
    } on CsvBackupException catch (error) {
      if (mounted) _showMessage('CSV backup import failed: ${error.message}');
    } on FormatException catch (error) {
      if (mounted) _showMessage('The CSV backup is not valid UTF-8: $error');
    } catch (error) {
      if (mounted) _showMessage('Could not import the CSV backup: $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _deleteAttachments(List<AttachmentRef> attachments) async {
    final storage = AttachmentStorage();
    for (final attachment in attachments) {
      try {
        await storage.delete(attachment);
      } catch (error) {
        if (mounted) {
          _showMessage('Could not remove ${attachment.name}: $error');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = _currency;
    final now = DateTime.now();
    final transactions = _data.transactions
        .where((item) => !item.isDraft)
        .toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final rangeTransactions = transactions
        .where(
          (item) => _dashboardRange.includes(item.occurredAt, today: now),
        )
        .toList();
    final dashboardTransactions = rangeTransactions
        .where(
          (item) =>
              _selectedCategoryIds.isEmpty ||
              _selectedCategoryIds.contains(item.categoryId),
        )
        .toList();
    final pendingDrafts = _data.transactions
        .where((item) => item.isDraft && item.loanId != null)
        .toList()
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
    final pendingScheduledPaymentDrafts = _data.transactions
        .where((item) => item.isDraft && item.scheduledPaymentId != null)
        .toList()
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
    final upcomingPayments = <_UpcomingScheduledPayment>[];
    for (final payment in _data.scheduledPayments) {
      if (_selectedCategoryIds.isNotEmpty &&
          !_selectedCategoryIds.contains(payment.categoryId)) {
        continue;
      }
      final dueDate = payment.nextUpcomingAfter(now);
      if (dueDate != null) {
        upcomingPayments.add(
          _UpcomingScheduledPayment(payment: payment, dueDate: dueDate),
        );
      }
    }
    upcomingPayments.sort((first, second) {
      final dateOrder = first.dueDate.compareTo(second.dueDate);
      return dateOrder == 0
          ? first.payment.title.compareTo(second.payment.title)
          : dateOrder;
    });
    final upcomingTotal = upcomingPayments.fold<double>(
      0,
      (total, upcoming) => total + upcoming.payment.amount,
    );
    final income = dashboardTransactions
        .where((item) => item.kind == TransactionKind.income)
        .fold<double>(0, (total, item) => total + item.amount);
    final expenses = dashboardTransactions
        .where((item) => item.kind == TransactionKind.expense)
        .fold<double>(0, (total, item) => total + item.amount);
    final categoriesById = {
      for (final category in _data.categories) category.id: category,
    };

    return Scaffold(
      appBar: AppBar(
        title: _selectedIndex == 0
            ? const Text('Talli', style: TextStyle(fontWeight: FontWeight.w800))
            : Text(_selectedIndex == 1 ? 'Transactions' : 'Settings'),
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _DashboardTab(
            income: income,
            expenses: expenses,
            transactions: dashboardTransactions.take(4).toList(),
            allTransactions: dashboardTransactions,
            categories: _data.categories,
            categoriesById: categoriesById,
            currency: currency,
            rangeLabel: _dashboardRange.label(),
            upcomingTotal: upcomingTotal,
            upcomingCount: upcomingPayments.length,
            onChooseRange: () => _chooseDashboardRange(
              transactions.map((item) => item.occurredAt).toList(),
            ),
            selectedCategoryIds: _selectedCategoryIds,
            availableCategoryIds: rangeTransactions
                .map((transaction) => transaction.categoryId)
                .toSet(),
            onCategoryToggled: (id) {
              setState(() {
                if (!_selectedCategoryIds.add(id)) {
                  _selectedCategoryIds.remove(id);
                }
              });
            },
            upcomingPayments: upcomingPayments.take(5).toList(),
            widgetOrder: _dashboardWidgetOrder,
            onReorder: _reorderDashboardWidgets,
            onSeeAll: () => setState(() => _selectedIndex = 1),
            onEdit: _openForm,
            onDelete: _deleteTransaction,
          ),
          _TransactionsTab(
            transactions: transactions
                .where((item) => _filter == null || item.kind == _filter)
                .toList(),
            allTransactions: transactions,
            categoriesById: categoriesById,
            currency: currency,
            filter: _filter,
            onFilterChanged: (filter) => setState(() => _filter = filter),
            onEdit: _openForm,
            onDelete: _deleteTransaction,
            pendingDrafts: pendingDrafts,
            onApproveDraft: _confirmDraft,
            pendingScheduledPaymentDrafts: pendingScheduledPaymentDrafts,
            onReviewScheduledPayment: _reviewScheduledPayment,
          ),
          _SettingsTab(
            themeMode: _data.themeMode,
            onThemeModeChanged: _changeThemeMode,
            appLockEnabled: widget.appLockEnabled,
            onAppLockChanged: widget.onAppLockChanged,
            geminiConfigured: _geminiConfigured,
            onManageGemini: _openGeminiSettings,
            onManageCategories: _openCategories,
            onManageLoans: _openLoans,
            onManageScheduledPayments: _openScheduledPayments,
            onManageFinancialGoals: _openFinancialGoals,
            onImportCsv: _importCsv,
            onBackupAccount: _backupAccount,
            onBackupCsvAccount: _backupCsvAccount,
            onImportCsvBackup: _importCsvBackup,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .10),
                blurRadius: 22,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: NavigationBar(
              height: 72,
              elevation: 0,
              backgroundColor: Theme.of(context).colorScheme.surface,
              indicatorColor: Theme.of(context).colorScheme.secondaryContainer,
              selectedIndex: _selectedIndex,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.space_dashboard_outlined),
                  selectedIcon: Icon(Icons.space_dashboard_rounded),
                  label: 'Dashboard',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long_rounded),
                  label: 'Transactions',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings_rounded),
                  label: 'Settings',
                ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: _selectedIndex == 2
          ? null
          : _geminiConfigured
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FloatingActionButton.extended(
                      heroTag: 'spend-analyser',
                      tooltip: 'Spend analyser',
                      onPressed: _openSpendAnalyser,
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text('Spend analyser'),
                    ),
                    const SizedBox(height: 12),
                    FloatingActionButton.extended(
                      heroTag: 'add-transaction',
                      tooltip: 'Add transaction',
                      onPressed: _saving ? null : () => _openForm(),
                      icon: const Icon(Icons.add),
                      label: const Text('Add transaction'),
                    ),
                  ],
                )
              : FloatingActionButton.extended(
                  tooltip: 'Add transaction',
                  onPressed: _saving ? null : () => _openForm(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add transaction'),
                ),
    );
  }

  String _currency(double value) => _formatCurrency(value);
}

String _formatCurrency(double amount) => NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: 2,
    ).format(amount);

class _DashboardTab extends StatelessWidget {
  const _DashboardTab({
    required this.income,
    required this.expenses,
    required this.transactions,
    required this.allTransactions,
    required this.categories,
    required this.categoriesById,
    required this.currency,
    required this.rangeLabel,
    required this.upcomingTotal,
    required this.upcomingCount,
    required this.onChooseRange,
    required this.selectedCategoryIds,
    required this.onCategoryToggled,
    required this.availableCategoryIds,
    required this.upcomingPayments,
    required this.widgetOrder,
    required this.onReorder,
    required this.onSeeAll,
    required this.onEdit,
    required this.onDelete,
  });

  final double income;
  final double expenses;
  final List<FinanceTransaction> transactions;
  final List<FinanceTransaction> allTransactions;
  final List<FinanceCategory> categories;
  final Map<String, FinanceCategory> categoriesById;
  final String Function(double) currency;
  final String rangeLabel;
  final double upcomingTotal;
  final int upcomingCount;
  final VoidCallback onChooseRange;
  final Set<String> selectedCategoryIds;
  final Set<String> availableCategoryIds;
  final ValueChanged<String> onCategoryToggled;
  final List<_UpcomingScheduledPayment> upcomingPayments;
  final List<String> widgetOrder;
  final ReorderCallback onReorder;
  final VoidCallback onSeeAll;
  final ValueChanged<FinanceTransaction> onEdit;
  final ValueChanged<FinanceTransaction> onDelete;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ReorderableListView.builder(
          key: const ValueKey('dashboard-list'),
          onReorderItem: onReorder,
          buildDefaultDragHandles: false,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          itemCount: widgetOrder.length,
          itemBuilder: (context, index) {
            final id = widgetOrder[index];
            final dragHandle = _DashboardDragHandle(index: index);
            final child = switch (id) {
              'overview' => _OverviewCard(
                  balance: income - expenses,
                  income: income,
                  expenses: expenses,
                  upcomingTotal: upcomingTotal,
                  upcomingCount: upcomingCount,
                  currency: currency,
                  rangeLabel: rangeLabel,
                  onChooseRange: onChooseRange,
                  dragHandle: dragHandle,
                ),
              'upcoming' => _UpcomingPaymentsCard(
                  payments: upcomingPayments,
                  currency: currency,
                  dragHandle: dragHandle,
                ),
              'activity' => _RecentActivityCard(
                  transactions: transactions,
                  categoriesById: categoriesById,
                  currency: currency,
                  onSeeAll: onSeeAll,
                  onEdit: onEdit,
                  onDelete: onDelete,
                  dragHandle: dragHandle,
                ),
              'chart' => TransactionBreakdownChart(
                  transactions: allTransactions,
                  categories: categories,
                  availableCategoryIds: availableCategoryIds,
                  currency: currency,
                  selectedCategoryIds: selectedCategoryIds,
                  onCategoryToggled: onCategoryToggled,
                  dragHandle: dragHandle,
                ),
              _ => throw StateError('Unknown dashboard widget: $id'),
            };
            return Padding(
              key: ValueKey('dashboard-widget-$id'),
              padding: const EdgeInsets.only(bottom: 18),
              child: child,
            );
          },
        ),
      );
}

class _DashboardDragHandle extends StatelessWidget {
  const _DashboardDragHandle({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) => ReorderableDragStartListener(
        index: index,
        child: Tooltip(
          message: 'Reorder widget',
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(
              Icons.drag_handle_rounded,
              key: ValueKey('dashboard-drag-handle-$index'),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
}

class _RecentActivityCard extends StatelessWidget {
  const _RecentActivityCard({
    required this.transactions,
    required this.categoriesById,
    required this.currency,
    required this.onSeeAll,
    required this.onEdit,
    required this.onDelete,
    required this.dragHandle,
  });

  final List<FinanceTransaction> transactions;
  final Map<String, FinanceCategory> categoriesById;
  final String Function(double) currency;
  final VoidCallback onSeeAll;
  final ValueChanged<FinanceTransaction> onEdit;
  final ValueChanged<FinanceTransaction> onDelete;
  final Widget dragHandle;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Recent activity',
                      style:
                          TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                  ),
                  TextButton(
                      onPressed: onSeeAll, child: const Text('View all')),
                  dragHandle,
                ],
              ),
              if (transactions.isEmpty)
                const SizedBox(
                  height: 280,
                  child: _EmptyState(hasTransactions: false),
                )
              else
                for (final transaction in transactions)
                  Padding(
                    key: ValueKey('recent-activity-${transaction.id}'),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _TransactionTile(
                      transaction: transaction,
                      category: categoriesById[transaction.categoryId],
                      currency: currency,
                      onTap: () => onEdit(transaction),
                      onDelete: () => onDelete(transaction),
                    ),
                  ),
            ],
          ),
        ),
      );
}

class _UpcomingScheduledPayment {
  const _UpcomingScheduledPayment({
    required this.payment,
    required this.dueDate,
  });

  final FinanceScheduledPayment payment;
  final DateTime dueDate;
}

class _UpcomingPaymentsCard extends StatelessWidget {
  const _UpcomingPaymentsCard({
    required this.payments,
    required this.currency,
    required this.dragHandle,
  });

  final List<_UpcomingScheduledPayment> payments;
  final String Function(double) currency;
  final Widget dragHandle;

  @override
  Widget build(BuildContext context) => Card(
        key: const ValueKey('upcoming-payments-widget'),
        elevation: 0,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.event_available_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Upcoming payments',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  dragHandle,
                ],
              ),
              if (payments.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    'No upcoming payments',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                for (final upcoming in payments)
                  ListTile(
                    key: ValueKey(
                      'upcoming-payment-${upcoming.payment.id}',
                    ),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      upcoming.payment.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      DateFormat('d MMM yyyy').format(upcoming.dueDate),
                    ),
                    trailing: Text(
                      currency(upcoming.payment.amount),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
            ],
          ),
        ),
      );
}

class _PendingEmiDrafts extends StatelessWidget {
  const _PendingEmiDrafts({
    required this.drafts,
    required this.currency,
    required this.onApprove,
  });

  final List<FinanceTransaction> drafts;
  final String Function(double) currency;
  final ValueChanged<FinanceTransaction> onApprove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.tertiaryContainer, colors.secondaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'EMI drafts to review',
            style: TextStyle(
              color: colors.onTertiaryContainer,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Confirm a draft to add it to your transactions.',
            style: TextStyle(color: colors.onTertiaryContainer, fontSize: 12),
          ),
          const SizedBox(height: 10),
          for (final draft in drafts)
            Padding(
              key: ValueKey('emi-draft-${draft.id}'),
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  const Icon(Icons.event_repeat_rounded, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          draft.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          DateFormat('MMMM yyyy').format(draft.occurredAt),
                          style: TextStyle(
                            color: colors.onTertiaryContainer.withValues(
                              alpha: .8,
                            ),
                            fontSize: 12,
                          ),
                        ),
                        Text(currency(draft.amount)),
                      ],
                    ),
                  ),
                  FilledButton.tonal(
                    key: ValueKey('confirm-emi-${draft.id}'),
                    onPressed: () => onApprove(draft),
                    child: const Text('Save'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PendingScheduledPaymentDrafts extends StatelessWidget {
  const _PendingScheduledPaymentDrafts({
    required this.drafts,
    required this.currency,
    required this.onReview,
  });

  final List<FinanceTransaction> drafts;
  final String Function(double) currency;
  final ValueChanged<FinanceTransaction> onReview;

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('scheduled-payment-drafts'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.secondaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Scheduled payment drafts',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSecondaryContainer,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Review the payment, then confirm it to add it to your transactions.',
              style: TextStyle(
                color: Theme.of(context)
                    .colorScheme
                    .onSecondaryContainer
                    .withValues(alpha: .8),
                fontSize: 12,
              ),
            ),
            for (final draft in drafts)
              Padding(
                key: ValueKey('scheduled-payment-draft-${draft.id}'),
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    const Icon(Icons.event_repeat_rounded, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            draft.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${DateFormat('d MMM yyyy').format(draft.scheduledPaymentOccurrence ?? draft.occurredAt)} · '
                            '${currency(draft.amount)}',
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      key: ValueKey('review-scheduled-${draft.id}'),
                      onPressed: () => onReview(draft),
                      child: const Text('Review'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
}

class _TransactionsTab extends StatelessWidget {
  const _TransactionsTab({
    required this.transactions,
    required this.allTransactions,
    required this.categoriesById,
    required this.currency,
    required this.filter,
    required this.onFilterChanged,
    required this.onEdit,
    required this.onDelete,
    required this.pendingDrafts,
    required this.onApproveDraft,
    required this.pendingScheduledPaymentDrafts,
    required this.onReviewScheduledPayment,
  });

  final List<FinanceTransaction> transactions;
  final List<FinanceTransaction> allTransactions;
  final Map<String, FinanceCategory> categoriesById;
  final String Function(double) currency;
  final TransactionKind? filter;
  final ValueChanged<TransactionKind?> onFilterChanged;
  final ValueChanged<FinanceTransaction> onEdit;
  final ValueChanged<FinanceTransaction> onDelete;
  final List<FinanceTransaction> pendingDrafts;
  final ValueChanged<FinanceTransaction> onApproveDraft;
  final List<FinanceTransaction> pendingScheduledPaymentDrafts;
  final ValueChanged<FinanceTransaction> onReviewScheduledPayment;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'All activity',
                      style:
                          TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                    ),
                  ),
                  _FilterChip(
                    label: 'All',
                    selected: filter == null,
                    onTap: () => onFilterChanged(null),
                  ),
                  const SizedBox(width: 6),
                  _FilterChip(
                    label: 'Out',
                    selected: filter == TransactionKind.expense,
                    onTap: () => onFilterChanged(TransactionKind.expense),
                  ),
                  const SizedBox(width: 6),
                  _FilterChip(
                    label: 'In',
                    selected: filter == TransactionKind.income,
                    onTap: () => onFilterChanged(TransactionKind.income),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                children: [
                  if (pendingDrafts.isNotEmpty) ...[
                    _PendingEmiDrafts(
                      drafts: pendingDrafts,
                      currency: currency,
                      onApprove: onApproveDraft,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (pendingScheduledPaymentDrafts.isNotEmpty) ...[
                    _PendingScheduledPaymentDrafts(
                      drafts: pendingScheduledPaymentDrafts,
                      currency: currency,
                      onReview: onReviewScheduledPayment,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (transactions.isEmpty &&
                      (allTransactions.isNotEmpty || pendingDrafts.isEmpty))
                    _EmptyState(hasTransactions: allTransactions.isNotEmpty),
                  for (final transaction in transactions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _TransactionTile(
                        transaction: transaction,
                        category: categoriesById[transaction.categoryId],
                        currency: currency,
                        onTap: () => onEdit(transaction),
                        onDelete: () => onDelete(transaction),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _SettingsTab extends StatelessWidget {
  const _SettingsTab({
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.appLockEnabled,
    required this.onAppLockChanged,
    required this.geminiConfigured,
    required this.onManageGemini,
    required this.onManageCategories,
    required this.onManageLoans,
    required this.onManageScheduledPayments,
    required this.onManageFinancialGoals,
    required this.onImportCsv,
    required this.onBackupAccount,
    required this.onBackupCsvAccount,
    required this.onImportCsvBackup,
  });

  final AppThemeMode themeMode;
  final ValueChanged<AppThemeMode> onThemeModeChanged;
  final bool appLockEnabled;
  final Future<void> Function(bool) onAppLockChanged;
  final bool geminiConfigured;
  final VoidCallback onManageGemini;
  final VoidCallback onManageCategories;
  final VoidCallback onManageLoans;
  final VoidCallback onManageScheduledPayments;
  final VoidCallback onManageFinancialGoals;
  final VoidCallback onImportCsv;
  final VoidCallback onBackupAccount;
  final VoidCallback onBackupCsvAccount;
  final VoidCallback onImportCsvBackup;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Account backup',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: [
                        FilledButton.icon(
                          onPressed: onBackupAccount,
                          icon: const Icon(Icons.data_object_outlined),
                          label: const Text('JSON backup'),
                        ),
                        OutlinedButton.icon(
                          onPressed: onBackupCsvAccount,
                          icon: const Icon(Icons.table_view_outlined),
                          label: const Text('CSV backup'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Restore or sync from CSV backup',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Merge a Talli account-backup CSV by record ID. Matching records update and local-only records stay. Image files are not included.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: onImportCsvBackup,
                        icon: const Icon(Icons.sync_alt_rounded),
                        label: const Text('Import account backup'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Import transactions',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Import a CSV with Date, Type, Amount, Category, and Subcategory columns. Title is read from Description; missing titles use the subcategory. Time is optional.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: onImportCsv,
                        icon: const Icon(Icons.upload_file_outlined),
                        label: const Text('Import CSV'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.account_balance_outlined,
                    color: Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                ),
                title: const Text(
                  'Manage loans',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Track EMI schedules and drafts'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onManageLoans,
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.event_repeat_outlined,
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
                ),
                title: const Text(
                  'Scheduled payments',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle:
                    const Text('Manage subscriptions and future payments'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onManageScheduledPayments,
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                title: const Text(
                  'Gemini AI',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  geminiConfigured
                      ? 'API key validated'
                      : 'Configure Spend analyser',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: onManageGemini,
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Appearance',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      'System follows your device setting.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<AppThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: AppThemeMode.system,
                            label: Text('System'),
                            icon: Icon(Icons.settings_suggest_outlined),
                          ),
                          ButtonSegment(
                            value: AppThemeMode.light,
                            label: Text('Light'),
                            icon: Icon(Icons.light_mode_outlined),
                          ),
                          ButtonSegment(
                            value: AppThemeMode.dark,
                            label: Text('Dark'),
                            icon: Icon(Icons.dark_mode_outlined),
                          ),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (selection) =>
                            onThemeModeChanged(selection.first),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.category_outlined,
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
                ),
                title: const Text(
                  'Manage categories',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Create categories and subcategories'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onManageCategories,
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.flag_outlined,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                title: const Text(
                  'Financial goals',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Plan savings and track your progress'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onManageFinancialGoals,
              ),
            ),
            const SizedBox(height: 14),
            Card(
              color: Theme.of(context).colorScheme.surface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: SwitchListTile.adaptive(
                value: appLockEnabled,
                onChanged: (enabled) async {
                  try {
                    await onAppLockChanged(enabled);
                  } catch (error) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            'Could not ${enabled ? 'enable' : 'disable'} '
                            'app lock: $error',
                          ),
                        ),
                      );
                  }
                },
                secondary: const Icon(Icons.lock_outline_rounded),
                title: const Text(
                  'App lock',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Require your device fingerprint, face, PIN, pattern, '
                  'or password',
                ),
              ),
            ),
          ],
        ),
      );
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.balance,
    required this.income,
    required this.expenses,
    required this.upcomingTotal,
    required this.upcomingCount,
    required this.currency,
    required this.rangeLabel,
    required this.onChooseRange,
    required this.dragHandle,
  });

  final double balance;
  final double income;
  final double expenses;
  final double upcomingTotal;
  final int upcomingCount;
  final String Function(double) currency;
  final String rangeLabel;
  final VoidCallback onChooseRange;
  final Widget dragHandle;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF173F35),
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xFF173F35), Color(0xFF236A57)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'NET BALANCE',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .72),
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        rangeLabel.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .86),
                          fontSize: 11,
                          letterSpacing: .5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Choose dashboard time range',
                  onPressed: onChooseRange,
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: .14),
                  ),
                  icon: const Icon(Icons.history_rounded),
                ),
                dragHandle,
              ],
            ),
            const SizedBox(height: 8),
            Text(
              currency(balance),
              key: const ValueKey('dashboard-net-balance'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 31,
                fontWeight: FontWeight.w800,
                letterSpacing: -.5,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _BalanceStat(
                    label: 'Income',
                    amount: currency(income),
                    icon: Icons.south_west_rounded,
                  ),
                ),
                Expanded(
                  child: _BalanceStat(
                    label: 'Expenses',
                    amount: currency(expenses),
                    icon: Icons.north_east_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _BalanceStat(
              label: 'Upcoming payments · $upcomingCount',
              amount: currency(upcomingTotal),
              icon: Icons.event_available_outlined,
              amountKey: const ValueKey('dashboard-upcoming-total'),
            ),
          ],
        ),
      );
}

class _BalanceStat extends StatelessWidget {
  const _BalanceStat({
    required this.label,
    required this.amount,
    required this.icon,
    this.amountKey,
  });

  final String label;
  final String amount;
  final IconData icon;
  final Key? amountKey;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, color: Colors.white70, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: Colors.white70)),
                Text(
                  amount,
                  key: amountKey,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? Theme.of(context).colorScheme.onPrimary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.transaction,
    required this.category,
    required this.currency,
    required this.onTap,
    required this.onDelete,
  });

  final FinanceTransaction transaction;
  final FinanceCategory? category;
  final String Function(double) currency;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isIncome = transaction.kind == TransactionKind.income;
    final subcategoryIconKey =
        category?.iconKeyForSubcategory(transaction.subcategory) ?? 'receipt';
    final imageAttachments = transaction.attachments.where(
      (attachment) => attachment.isImage,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final amountColor = isIncome
        ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B7F45))
        : (isDark ? const Color(0xFFEF9A9A) : const Color(0xFFC62828));

    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isIncome
                      ? Theme.of(context).colorScheme.secondaryContainer
                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: CategoryIconView(
                  iconKey: subcategoryIconKey,
                  color: amountColor,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transaction.description.trim().isEmpty
                          ? transaction.subcategory
                          : transaction.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${category?.name ?? 'Category'} · ${transaction.subcategory}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_dateLabel(transaction.occurredAt)}${transaction.attachments.isEmpty ? '' : ' · ${transaction.attachments.length} attachment${transaction.attachments.length == 1 ? '' : 's'}'}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                    if (imageAttachments.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: imageAttachments
                            .take(3)
                            .map(
                              (attachment) => ImageAttachmentThumbnail(
                                attachment: attachment,
                                width: 46,
                                height: 38,
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isIncome ? '+' : '−'}${currency(transaction.amount)}',
                    style: TextStyle(
                      color: amountColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Transaction options',
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    onSelected: (value) {
                      if (value == 'edit') onTap();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasTransactions});

  final bool hasTransactions;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 34,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                hasTransactions
                    ? 'Nothing in this filter'
                    : 'A clearer view starts here',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                hasTransactions
                    ? 'Try another filter to see your transactions.'
                    : 'Add your first transaction and keep your money in view.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
}

String _dateLabel(DateTime date) {
  final local = date.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '${local.day} ${_monthShort(local.month)} · $hour:$minute $period';
}

String _monthShort(int month) => const [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ][month - 1];
