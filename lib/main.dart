import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/finance_data.dart';
import 'services/account_backup_service.dart';
import 'screens/category_manager_screen.dart';
import 'screens/loan_manager_screen.dart';
import 'screens/transaction_form_screen.dart';
import 'services/attachment_storage.dart';
import 'services/finance_csv_backup_service.dart';
import 'services/finance_csv_importer.dart';
import 'services/local_finance_store.dart';
import 'services/loan_service.dart';
import 'widgets/category_icon_pack.dart';
import 'widgets/image_attachment_preview.dart';
import 'widgets/loading_skeleton.dart';
import 'widgets/transaction_breakdown_chart.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FinanceTrackerApp());
}

class FinanceTrackerApp extends StatefulWidget {
  const FinanceTrackerApp({super.key});

  @override
  State<FinanceTrackerApp> createState() => _FinanceTrackerAppState();
}

class _FinanceTrackerAppState extends State<FinanceTrackerApp> {
  late final Future<({FinanceData data, LocalFinanceStore store})> _startup =
      _load();
  AppThemeMode? _themeModeOverride;

  Future<({FinanceData data, LocalFinanceStore store})> _load() async {
    final preferences = await SharedPreferences.getInstance();
    final store = LocalFinanceStore(preferences);
    final data = await store.load();
    final withDueDrafts = LoanService.generateDueDrafts(data, DateTime.now());
    if (!identical(withDueDrafts, data)) await store.save(withDueDrafts);
    return (data: withDueDrafts, store: store);
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<({FinanceData data, LocalFinanceStore store})>(
        future: _startup,
        builder: (context, snapshot) {
          final themeMode = _themeModeOverride ??
              snapshot.data?.data.themeMode ??
              AppThemeMode.system;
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
                    : FinanceHomeScreen(
                        initialData: snapshot.data!.data,
                        store: snapshot.data!.store,
                        onThemeModeChanged: (mode) {
                          setState(() => _themeModeOverride = mode);
                        },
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
    required this.onThemeModeChanged,
    super.key,
  });

  final FinanceData initialData;
  final LocalFinanceStore store;
  final ValueChanged<AppThemeMode> onThemeModeChanged;

  @override
  State<FinanceHomeScreen> createState() => _FinanceHomeScreenState();
}

class _FinanceHomeScreenState extends State<FinanceHomeScreen> {
  late FinanceData _data = widget.initialData;
  TransactionKind? _filter;
  int _selectedIndex = 0;
  bool _saving = false;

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

  Future<void> _openForm([FinanceTransaction? transaction]) async {
    final result = await Navigator.of(context).push<FinanceTransaction>(
      MaterialPageRoute(
        builder: (_) => TransactionFormScreen(
          categories: _data.categories,
          existing: transaction,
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
    final saved = await _saveData(_data.copyWith(transactions: transactions));
    if (saved && previous != null) {
      final retainedPaths = result.attachments.map((item) => item.path).toSet();
      await _deleteAttachments(
        previous.attachments
            .where((item) => !retainedPaths.contains(item.path))
            .toList(),
      );
    }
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

    final saved = await _saveData(
      _data.copyWith(
        transactions: _data.transactions
            .where((item) => item.id != transaction.id)
            .toList(),
      ),
    );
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
          onChanged: _saveLoans,
        ),
      ),
    );
  }

  Future<bool> _saveLoans(List<FinanceLoan> loans) async {
    final loanIds = loans.map((loan) => loan.id).toSet();
    final transactions = _data.transactions
        .where(
          (transaction) =>
              !transaction.isDraft ||
              transaction.loanId == null ||
              loanIds.contains(transaction.loanId),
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
    final saved = await _saveData(_data.copyWith(transactions: transactions));
    if (saved && mounted) _showMessage('EMI transaction saved.');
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
      final additions =
          result.addedTransactions + result.addedCategories + result.addedLoans;
      final updates = result.updatedTransactions +
          result.updatedCategories +
          result.updatedLoans;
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

      final withDueDrafts = LoanService.generateDueDrafts(
        result.data,
        DateTime.now(),
      );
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
    final transactions = _data.transactions
        .where((item) => !item.isDraft)
        .toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final pendingDrafts = _data.transactions
        .where((item) => item.isDraft)
        .toList()
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
    final income = transactions
        .where((item) => item.kind == TransactionKind.income)
        .fold<double>(0, (total, item) => total + item.amount);
    final expenses = transactions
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
            transactions: transactions.take(4).toList(),
            allTransactions: transactions,
            categories: _data.categories,
            categoriesById: categoriesById,
            currency: currency,
            onSeeAll: () => setState(() => _selectedIndex = 1),
            onEdit: _openForm,
            onDelete: _deleteTransaction,
            pendingDrafts: pendingDrafts,
            onApproveDraft: _confirmDraft,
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
          ),
          _SettingsTab(
            themeMode: _data.themeMode,
            onThemeModeChanged: _changeThemeMode,
            onManageCategories: _openCategories,
            onManageLoans: _openLoans,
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
    required this.onSeeAll,
    required this.onEdit,
    required this.onDelete,
    required this.pendingDrafts,
    required this.onApproveDraft,
  });

  final double income;
  final double expenses;
  final List<FinanceTransaction> transactions;
  final List<FinanceTransaction> allTransactions;
  final List<FinanceCategory> categories;
  final Map<String, FinanceCategory> categoriesById;
  final String Function(double) currency;
  final VoidCallback onSeeAll;
  final ValueChanged<FinanceTransaction> onEdit;
  final ValueChanged<FinanceTransaction> onDelete;
  final List<FinanceTransaction> pendingDrafts;
  final ValueChanged<FinanceTransaction> onApproveDraft;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            _OverviewCard(
              balance: income - expenses,
              income: income,
              expenses: expenses,
              currency: currency,
            ),
            if (pendingDrafts.isNotEmpty) ...[
              const SizedBox(height: 18),
              _PendingEmiDrafts(
                drafts: pendingDrafts,
                currency: currency,
                onApprove: onApproveDraft,
              ),
            ],
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Recent activity',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(onPressed: onSeeAll, child: const Text('View all')),
              ],
            ),
            if (transactions.isEmpty)
              SizedBox(
                height: 300,
                child: const _EmptyState(hasTransactions: false),
              )
            else
              ...transactions.map(
                (transaction) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _TransactionTile(
                    transaction: transaction,
                    category: categoriesById[transaction.categoryId],
                    currency: currency,
                    onTap: () => onEdit(transaction),
                    onDelete: () => onDelete(transaction),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            TransactionBreakdownChart(
              transactions: allTransactions,
              categories: categories,
              currency: currency,
            ),
          ],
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
                          DateFormat('MMMM yyyy').format(draft.occurredAt),
                          style: const TextStyle(fontWeight: FontWeight.w700),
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
  });

  final List<FinanceTransaction> transactions;
  final List<FinanceTransaction> allTransactions;
  final Map<String, FinanceCategory> categoriesById;
  final String Function(double) currency;
  final TransactionKind? filter;
  final ValueChanged<TransactionKind?> onFilterChanged;
  final ValueChanged<FinanceTransaction> onEdit;
  final ValueChanged<FinanceTransaction> onDelete;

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
              child: transactions.isEmpty
                  ? _EmptyState(hasTransactions: allTransactions.isNotEmpty)
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                      itemCount: transactions.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final transaction = transactions[index];
                        return _TransactionTile(
                          transaction: transaction,
                          category: categoriesById[transaction.categoryId],
                          currency: currency,
                          onTap: () => onEdit(transaction),
                          onDelete: () => onDelete(transaction),
                        );
                      },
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
    required this.onManageCategories,
    required this.onManageLoans,
    required this.onImportCsv,
    required this.onBackupAccount,
    required this.onBackupCsvAccount,
    required this.onImportCsvBackup,
  });

  final AppThemeMode themeMode;
  final ValueChanged<AppThemeMode> onThemeModeChanged;
  final VoidCallback onManageCategories;
  final VoidCallback onManageLoans;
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
                    const SizedBox(height: 6),
                    Text(
                      'Save your account as JSON or as a portable CSV backup. Choose Google Drive in the file picker to store a copy there.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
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
                      'Import a CSV with Date, Type, Amount, Category, and Subcategory columns. Description and Time are optional.',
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
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lock_outline,
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Private by design',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Your transactions and attachments are stored on this device.',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
    required this.currency,
  });

  final double balance;
  final double income;
  final double expenses;
  final String Function(double) currency;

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
            Text(
              'NET BALANCE',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .72),
                fontSize: 11,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              currency(balance),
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
          ],
        ),
      );
}

class _BalanceStat extends StatelessWidget {
  const _BalanceStat({
    required this.label,
    required this.amount,
    required this.icon,
  });

  final String label;
  final String amount;
  final IconData icon;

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
