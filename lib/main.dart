import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';

import 'models/finance_data.dart';
import 'models/dashboard_range.dart';
import 'models/transaction_date_filter.dart';
import 'models/upi_payment.dart';
import 'screens/upi_qr_scanner_screen.dart';
import 'screens/gemini_settings_screen.dart';
import 'screens/financial_goals_screen.dart';
import 'screens/finance_budgets_screen.dart';
import 'services/account_backup_service.dart';
import 'screens/spend_analyser_screen.dart';
import 'screens/category_manager_screen.dart';
import 'screens/loan_manager_screen.dart';
import 'screens/scheduled_payments_screen.dart';
import 'screens/transaction_form_screen.dart';
import 'screens/upi_attempt_log_screen.dart';
import 'services/attachment_storage.dart';
import 'services/app_lock_service.dart';
import 'services/finance_csv_backup_service.dart';
import 'services/finance_csv_importer.dart';
import 'services/finance_budget_service.dart';
import 'services/gemini_ai_service.dart';
import 'services/google_drive_backup_service.dart';
import 'services/daily_drive_backup_scheduler.dart';
import 'services/loan_amortization.dart';
import 'services/local_finance_store.dart';
import 'services/loan_service.dart';
import 'services/scheduled_payment_service.dart';
import 'services/upi_payment_launcher.dart';
import 'services/upi_payment_store.dart';
import 'widgets/category_icon_pack.dart';
import 'widgets/app_lock_gate.dart';
import 'widgets/dashboard_range_picker.dart';
import 'widgets/image_attachment_preview.dart';
import 'widgets/loading_skeleton.dart';
import 'widgets/transaction_breakdown_chart.dart';

const _dashboardWidgetOrderPreferenceKey = 'dashboard_widget_order_v1';
const _geminiConfiguredPreferenceKey = 'gemini_ai_configured_v1';
const _appLockPreferenceKey = 'app_lock_enabled_v1';
const _maskAmountsPreferenceKey = 'mask_amounts_enabled_v1';
const _defaultDashboardWidgetOrder = [
  'overview',
  'budgets',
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

bool _isUnpaidUpcomingTransaction(FinanceTransaction transaction) =>
    transaction.isDraft &&
    transaction.loanId == null &&
    transaction.scheduledPaymentId == null;

FinanceTransaction? _financeTransactionFromUpiAttempt(
  UpiPaymentAttempt attempt,
  List<FinanceCategory> categories,
) {
  FinanceCategory? category;
  for (final item in categories) {
    if (item.id == attempt.categoryId && item.kind == TransactionKind.expense) {
      category = item;
      break;
    }
  }
  if (category == null) return null;
  final subcategory = category.subcategories.contains(attempt.subcategory)
      ? attempt.subcategory
      : category.subcategories.firstOrNull ?? '';
  return FinanceTransaction.create(
    id: attempt.id,
    kind: TransactionKind.expense,
    amount: attempt.amount,
    categoryId: category.id,
    subcategory: subcategory,
    description: attempt.payeeName?.trim().isNotEmpty == true
        ? attempt.payeeName!.trim()
        : attempt.payeeVpa?.trim().isNotEmpty == true
            ? attempt.payeeVpa!.trim()
            : 'UPI payment',
    occurredAt: attempt.createdAt,
    attachments: const [],
  );
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(FinanceTrackerApp(upiPaymentStore: SqliteUpiPaymentStore()));
}

class FinanceTrackerApp extends StatefulWidget {
  const FinanceTrackerApp({
    this.geminiAiService,
    this.googleDriveBackupService,
    this.upiPaymentStore,
    super.key,
  });

  final GeminiAiService? geminiAiService;
  final CloudBackupService? googleDriveBackupService;
  final UpiPaymentStore? upiPaymentStore;

  @override
  State<FinanceTrackerApp> createState() => _FinanceTrackerAppState();
}

class _FinanceTrackerAppState extends State<FinanceTrackerApp> {
  late final GeminiAiService _geminiAiService =
      widget.geminiAiService ?? GeminiAiService();
  late final AppLockService _appLockService = AppLockService();
  late final CloudBackupService _googleDriveBackupService =
      widget.googleDriveBackupService ?? GoogleDriveBackupService();
  late final UpiPaymentStore _upiPaymentStore =
      widget.upiPaymentStore ?? MemoryUpiPaymentStore();
  late final Future<
      ({
        FinanceData data,
        LocalFinanceStore store,
        List<String> dashboardWidgetOrder,
        bool geminiConfigured,
        bool appLockEnabled,
        bool maskAmountsEnabled,
        DateTime? lastGoogleDriveSync,
        String? lastGoogleDriveSyncAccount,
        String? googleDriveSyncError,
        String? googleDriveAccountEmail,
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
        bool maskAmountsEnabled,
        DateTime? lastGoogleDriveSync,
        String? lastGoogleDriveSyncAccount,
        String? googleDriveSyncError,
        String? googleDriveAccountEmail,
      })> _load() async {
    await _upiPaymentStore.initialize();
    final preferences = await SharedPreferences.getInstance();
    final store = LocalFinanceStore(preferences);
    final data = await store.load();
    final now = DateTime.now();
    var withDueDrafts = ScheduledPaymentService.generateDueDrafts(
      LoanService.generateDueDrafts(data, now),
      now,
    );
    final transactions = [...withDueDrafts.transactions];
    for (final attempt in await _upiPaymentStore.getAll()) {
      if (attempt.status != UpiPaymentStatus.success ||
          transactions.any((transaction) => transaction.id == attempt.id)) {
        continue;
      }
      final transaction = _financeTransactionFromUpiAttempt(
        attempt,
        withDueDrafts.categories,
      );
      if (transaction != null) transactions.add(transaction);
    }
    if (transactions.length != withDueDrafts.transactions.length) {
      withDueDrafts = withDueDrafts.copyWith(transactions: transactions);
    }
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
      maskAmountsEnabled:
          preferences.getBool(_maskAmountsPreferenceKey) ?? false,
      lastGoogleDriveSync: DateTime.tryParse(
        preferences.getString(lastGoogleDriveSyncPreferenceKey) ?? '',
      )?.toLocal(),
      lastGoogleDriveSyncAccount:
          preferences.getString(lastGoogleDriveSyncAccountPreferenceKey),
      googleDriveSyncError:
          preferences.getString(googleDriveSyncErrorPreferenceKey),
      googleDriveAccountEmail:
          preferences.getString(googleDriveAccountEmailPreferenceKey),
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
            bool maskAmountsEnabled,
            DateTime? lastGoogleDriveSync,
            String? lastGoogleDriveSyncAccount,
            String? googleDriveSyncError,
            String? googleDriveAccountEmail,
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
                          upiPaymentStore: _upiPaymentStore,
                          initialDashboardWidgetOrder:
                              snapshot.data!.dashboardWidgetOrder,
                          initialGeminiConfigured:
                              snapshot.data!.geminiConfigured,
                          geminiAiService: _geminiAiService,
                          googleDriveBackupService: _googleDriveBackupService,
                          initialLastGoogleDriveSync:
                              snapshot.data!.lastGoogleDriveSync,
                          initialLastGoogleDriveSyncAccount:
                              snapshot.data!.lastGoogleDriveSyncAccount,
                          initialGoogleDriveSyncError:
                              snapshot.data!.googleDriveSyncError,
                          initialGoogleDriveAccountEmail:
                              snapshot.data!.googleDriveAccountEmail,
                          appLockEnabled: appLockEnabled,
                          initialMaskAmountsEnabled:
                              snapshot.data!.maskAmountsEnabled,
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
    required this.upiPaymentStore,
    required this.initialDashboardWidgetOrder,
    required this.initialGeminiConfigured,
    required this.geminiAiService,
    required this.googleDriveBackupService,
    required this.initialLastGoogleDriveSync,
    required this.initialLastGoogleDriveSyncAccount,
    required this.initialGoogleDriveSyncError,
    required this.initialGoogleDriveAccountEmail,
    required this.appLockEnabled,
    required this.initialMaskAmountsEnabled,
    required this.onAppLockChanged,
    required this.onThemeModeChanged,
    super.key,
  });

  final FinanceData initialData;
  final LocalFinanceStore store;
  final UpiPaymentStore upiPaymentStore;
  final List<String> initialDashboardWidgetOrder;
  final bool initialGeminiConfigured;
  final GeminiAiService geminiAiService;
  final CloudBackupService googleDriveBackupService;
  final DateTime? initialLastGoogleDriveSync;
  final String? initialLastGoogleDriveSyncAccount;
  final String? initialGoogleDriveSyncError;
  final String? initialGoogleDriveAccountEmail;
  final bool appLockEnabled;
  final bool initialMaskAmountsEnabled;
  final Future<void> Function(bool) onAppLockChanged;
  final ValueChanged<AppThemeMode> onThemeModeChanged;

  @override
  State<FinanceHomeScreen> createState() => _FinanceHomeScreenState();
}

class _FinanceHomeScreenState extends State<FinanceHomeScreen>
    with WidgetsBindingObserver {
  final UpiPaymentLauncher _upiPaymentLauncher = UpiPaymentLauncher();
  late FinanceData _data = widget.initialData;
  DashboardRange _dashboardRange = const DashboardRange.overall();
  late TransactionDateFilter _transactionDateFilter =
      TransactionDateFilter.currentDay(DateTime.now());
  TransactionKind? _filter;
  int _selectedIndex = 0;
  bool _saving = false;
  final Set<String> _selectedCategoryIds = {};
  late List<String> _dashboardWidgetOrder;
  late bool _geminiConfigured = widget.initialGeminiConfigured;
  late bool _maskAmountsEnabled = widget.initialMaskAmountsEnabled;
  late String? _googleAccountEmail = widget.initialGoogleDriveAccountEmail;
  DateTime? _lastGoogleDriveSync;
  String? _lastGoogleDriveSyncAccount;
  String? _googleDriveSyncError;
  bool _googleDriveSyncBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dashboardWidgetOrder = [...widget.initialDashboardWidgetOrder];
    _lastGoogleDriveSync = widget.initialLastGoogleDriveSync;
    _lastGoogleDriveSyncAccount = widget.initialLastGoogleDriveSyncAccount;
    _googleDriveSyncError = widget.initialGoogleDriveSyncError;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_resolvePendingUpiAttempts());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshGoogleDriveSyncStatus());
    }
  }

  Future<void> _refreshGoogleDriveSyncStatus() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _lastGoogleDriveSync = DateTime.tryParse(
        preferences.getString(lastGoogleDriveSyncPreferenceKey) ?? '',
      )?.toLocal();
      _lastGoogleDriveSyncAccount =
          preferences.getString(lastGoogleDriveSyncAccountPreferenceKey);
      _googleDriveSyncError =
          preferences.getString(googleDriveSyncErrorPreferenceKey);
    });
  }

  Future<void> _setMaskAmounts(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setBool(_maskAmountsPreferenceKey, enabled);
    if (!saved) {
      throw StateError('The amount-masking setting could not be saved.');
    }
    if (mounted) setState(() => _maskAmountsEnabled = enabled);
  }

  Future<void> _connectGoogleDrive() async {
    if (_googleDriveSyncBusy) return;
    setState(() => _googleDriveSyncBusy = true);
    try {
      final accountEmail = await widget.googleDriveBackupService.signIn();
      if (!mounted) return;
      final preferences = await SharedPreferences.getInstance();
      final saved = await preferences.setString(
        googleDriveAccountEmailPreferenceKey,
        accountEmail,
      );
      if (!saved) {
        throw StateError('The Google account could not be saved.');
      }
      setState(() => _googleAccountEmail = accountEmail);
      await _syncGoogleDriveBackup(
        accountEmail: accountEmail,
        showMessage: false,
      );
      if (_googleDriveSyncError == null) {
        _showMessage('Google account connected and data synced.');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _googleDriveSyncError = error.toString());
        _showMessage('Could not connect or sync Google Drive: $error');
      }
    } finally {
      if (mounted) setState(() => _googleDriveSyncBusy = false);
    }
  }

  Future<void> _syncGoogleDriveBackup({
    String? accountEmail,
    bool showMessage = true,
  }) async {
    if (_googleDriveSyncBusy && accountEmail == null) return;
    final wasAlreadyBusy = _googleDriveSyncBusy;
    if (!wasAlreadyBusy) setState(() => _googleDriveSyncBusy = true);
    try {
      final email = accountEmail ??
          _googleAccountEmail ??
          await widget.googleDriveBackupService.restoreSignedInAccount();
      if (email == null) {
        throw const GoogleDriveSyncException(
          'Sign in with Google in Settings before syncing.',
        );
      }
      if (mounted && _googleAccountEmail != email) {
        setState(() => _googleAccountEmail = email);
      }
      final result = await GoogleDriveBackupCoordinator(
        service: widget.googleDriveBackupService,
        preferences: await SharedPreferences.getInstance(),
      ).sync(
        currentData: _data,
        accountEmail: email,
        saveLocal: (data) async {
          await widget.store.save(data);
          if (mounted) setState(() => _data = data);
        },
      );
      if (!mounted) return;
      setState(() {
        _lastGoogleDriveSync = result.syncedAt.toLocal();
        _lastGoogleDriveSyncAccount = result.accountEmail;
        _googleDriveSyncError = null;
      });
      try {
        await DailyDriveBackupScheduler.scheduleDaily();
      } catch (error) {
        final schedulingError = 'Daily backup scheduling failed: $error';
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString(
          googleDriveSyncErrorPreferenceKey,
          schedulingError,
        );
        if (mounted) setState(() => _googleDriveSyncError = schedulingError);
        if (showMessage) _showMessage(schedulingError);
        return;
      }
      if (showMessage) _showMessage('Data synced with Google Drive.');
    } catch (error) {
      if (mounted) {
        setState(() => _googleDriveSyncError = error.toString());
        if (showMessage) _showMessage('Google Drive sync failed: $error');
      }
    } finally {
      if (mounted && !wasAlreadyBusy) {
        setState(() => _googleDriveSyncBusy = false);
      }
    }
  }

  Future<void> _disconnectGoogleDrive() async {
    if (_googleDriveSyncBusy) return;
    setState(() => _googleDriveSyncBusy = true);
    try {
      await widget.googleDriveBackupService.signOut();
      await DailyDriveBackupScheduler.cancel();
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(googleDriveAccountEmailPreferenceKey);
      if (mounted) {
        setState(() {
          _googleAccountEmail = null;
          _googleDriveSyncError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() => _googleDriveSyncError = error.toString());
        _showMessage('Could not disconnect Google Drive: $error');
      }
    } finally {
      if (mounted) setState(() => _googleDriveSyncBusy = false);
    }
  }

  String _googleDriveSyncLabel() {
    final lastSync = _lastGoogleDriveSync;
    if (lastSync == null) return 'Not synced yet';
    final formatted = DateFormat('d MMM yyyy, h:mm a').format(lastSync);
    if (_googleAccountEmail != null) {
      return _lastGoogleDriveSyncAccount == _googleAccountEmail
          ? 'Last synced $formatted'
          : 'Not synced with this account yet';
    }
    final previousAccount = _lastGoogleDriveSyncAccount;
    return previousAccount == null
        ? 'Last synced $formatted'
        : 'Last synced with $previousAccount on $formatted';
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

  Future<void> _scanAndPay() async {
    final qr = await Navigator.of(context).push<UpiQrData>(
      MaterialPageRoute(builder: (_) => const UpiQrScannerScreen()),
    );
    if (qr == null || !mounted) return;

    String? rememberedCategoryId;
    try {
      rememberedCategoryId =
          await widget.upiPaymentStore.categoryIdForVendor(qr.payeeVpa);
    } catch (error) {
      _showMessage('Could not load this vendor’s saved category: $error');
      return;
    }
    if (!mounted) return;
    final transaction = await Navigator.of(context).push<FinanceTransaction>(
      MaterialPageRoute(
        builder: (_) => TransactionFormScreen(
          categories: _data.categories,
          budgets: _data.budgets,
          financialGoals: _data.financialGoals,
          maskAmounts: _maskAmountsEnabled,
          geminiAiService: widget.geminiAiService,
          geminiSuggestionsEnabled: _geminiConfigured,
          upiQr: qr,
          initialCategoryId: rememberedCategoryId,
          onUpiPay: (transaction) => _payWithUpi(transaction, qr),
        ),
      ),
    );
    if (transaction == null || !mounted) return;
    final transactions = [..._data.transactions];
    final index = transactions.indexWhere((item) => item.id == transaction.id);
    if (index < 0) {
      transactions.add(transaction);
    } else {
      transactions[index] = transaction;
    }
    await _saveData(_data.copyWith(transactions: transactions));
  }

  Future<bool> _payWithUpi(
    FinanceTransaction transaction,
    UpiQrData qr,
  ) async {
    final attempt = UpiPaymentAttempt(
      id: transaction.id,
      createdAt: transaction.occurredAt,
      rawQr: qr.raw,
      payeeVpa: qr.payeeVpa,
      payeeName: qr.payeeName,
      merchantCode: qr.merchantCode,
      qrTransactionReference: qr.transactionReference,
      amount: transaction.amount,
      categoryId: transaction.categoryId,
      category: _data.categories
              .where((category) => category.id == transaction.categoryId)
              .firstOrNull
              ?.name ??
          'Unknown',
      subcategory: transaction.subcategory,
      amountAppended: !qr.hasAmountParameter,
      status: UpiPaymentStatus.pending,
    );

    try {
      await widget.upiPaymentStore.insert(attempt);
    } catch (error) {
      _showMessage('Could not save the pending UPI payment: $error');
      return false;
    }
    try {
      await widget.upiPaymentStore.rememberVendorCategory(
        qr.payeeVpa,
        transaction.categoryId,
      );
    } catch (error) {
      _showMessage(
          'Payment is saved, but the vendor category was not saved: $error');
    }

    try {
      final result = await _upiPaymentLauncher.launch(
        qr.uriForPayment(
          amount: transaction.amount,
        ),
      );
      final parsed = UpiResponseParser.parse(result);
      var updated = attempt.copyWith(
        resultCode: result.resultCode,
        clearResultCode: result.resultCode == null,
        rawResponse: result.fullRawResponse,
        clearRawResponse: result.fullRawResponse.isEmpty,
        upiReference: parsed.upiReference,
        clearUpiReference: parsed.upiReference == null,
        status: parsed.status,
        statusSource: parsed.status == UpiPaymentStatus.pending
            ? null
            : UpiStatusSource.upiApp,
      );
      if (parsed.status == UpiPaymentStatus.success ||
          parsed.status == UpiPaymentStatus.failed) {
        await widget.upiPaymentStore.update(updated);
        await _showUpiResult(updated);
        return parsed.status == UpiPaymentStatus.success;
      }

      await widget.upiPaymentStore.update(updated);
      final confirmation = await _askUpiOutcome(updated);
      if (confirmation == null) return false;
      if (confirmation == UpiConfirmation.yes) {
        updated = updated.copyWith(
          status: UpiPaymentStatus.success,
          statusSource: UpiStatusSource.user,
        );
        await widget.upiPaymentStore.update(updated);
        return true;
      }
      if (confirmation == UpiConfirmation.no) {
        updated = updated.copyWith(
          status: UpiPaymentStatus.failed,
          statusSource: UpiStatusSource.user,
        );
        await widget.upiPaymentStore.update(updated);
      } else {
        updated = updated.copyWith(statusSource: UpiStatusSource.user);
        await widget.upiPaymentStore.update(updated);
      }
      return false;
    } on PlatformException catch (error) {
      final noUpiApp = error.code == 'no_upi_app';
      final failed = attempt.copyWith(
        status: noUpiApp ? UpiPaymentStatus.failed : UpiPaymentStatus.pending,
        statusSource: UpiStatusSource.system,
        rawResponse: 'Could not launch UPI payment (${error.code}): '
            '${error.message ?? 'Unknown platform error'}',
      );
      await widget.upiPaymentStore.update(failed);
      _showMessage(
        noUpiApp
            ? 'No UPI payment app is installed.'
            : 'Could not open the UPI app: ${error.message ?? error.code}',
      );
      return false;
    } catch (error) {
      final pending = attempt.copyWith(
        statusSource: UpiStatusSource.system,
        rawResponse: 'UPI payment result could not be read: $error',
      );
      await widget.upiPaymentStore.update(pending);
      _showMessage('The UPI payment result could not be read: $error');
      return false;
    }
  }

  Future<void> _showUpiResult(UpiPaymentAttempt attempt) async {
    final success = attempt.status == UpiPaymentStatus.success;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(success ? 'Payment successful' : 'Payment failed'),
        content: SingleChildScrollView(
          child: SelectableText(
            attempt.rawResponse?.isNotEmpty == true
                ? attempt.rawResponse!
                : 'The UPI app did not provide a response.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<UpiConfirmation?> _askUpiOutcome(UpiPaymentAttempt attempt) =>
      showDialog<UpiConfirmation>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Did the payment go through?'),
          content: SingleChildScrollView(
            child: SelectableText(
              attempt.rawResponse?.isNotEmpty == true
                  ? attempt.rawResponse!
                  : 'The UPI app returned no readable response.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, UpiConfirmation.notSure),
              child: const Text('Not sure'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, UpiConfirmation.no),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, UpiConfirmation.yes),
              child: const Text('Yes'),
            ),
          ],
        ),
      );

  Future<void> _addSuccessfulUpiTransaction(
    UpiPaymentAttempt attempt,
  ) async {
    final transaction =
        _financeTransactionFromUpiAttempt(attempt, _data.categories);
    if (transaction == null) {
      _showMessage(
        'Payment confirmed, but its category is no longer available. '
        'Restore the category before adding it to your totals.',
      );
      return;
    }
    if (_data.transactions.any((item) => item.id == transaction.id)) return;
    await _saveData(
      _data.copyWith(transactions: [..._data.transactions, transaction]),
    );
  }

  Future<void> _resolvePendingUpiAttempts() async {
    try {
      final attempts = await widget.upiPaymentStore.getAll();
      for (var attempt in attempts) {
        if (!mounted || attempt.status != UpiPaymentStatus.pending) continue;
        final confirmation = await _askUpiOutcome(attempt);
        if (confirmation == null) continue;
        final resolvedStatus = switch (confirmation) {
          UpiConfirmation.yes => UpiPaymentStatus.success,
          UpiConfirmation.no => UpiPaymentStatus.failed,
          UpiConfirmation.notSure => UpiPaymentStatus.pending,
        };
        attempt = attempt.copyWith(
          status: resolvedStatus,
          statusSource: UpiStatusSource.user,
        );
        await widget.upiPaymentStore.update(attempt);
        if (resolvedStatus == UpiPaymentStatus.success) {
          await _addSuccessfulUpiTransaction(attempt);
        }
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Could not restore pending UPI payment attempts: $error');
      }
    }
  }

  Future<void> _openUpiAttemptLog() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => UpiAttemptLogScreen(
          store: widget.upiPaymentStore,
          maskAmounts: _maskAmountsEnabled,
        ),
      ),
    );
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
          maskAmounts: _maskAmountsEnabled,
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
          maskAmounts: _maskAmountsEnabled,
          onChanged: _saveFinancialGoals,
        ),
      ),
    );
  }

  Future<bool> _saveFinancialGoals(List<FinancialGoal> goals) =>
      _saveData(_data.copyWith(financialGoals: goals));

  Future<void> _openBudgets([String? initialBudgetId]) async {
    final transaction = await Navigator.of(context).push<FinanceTransaction>(
      MaterialPageRoute(
        builder: (_) => FinanceBudgetsScreen(
          budgets: _data.budgets,
          categories: _data.categories,
          transactions: _data.transactions,
          maskAmounts: _maskAmountsEnabled,
          onChanged: _saveBudgets,
          initialBudgetId: initialBudgetId,
        ),
      ),
    );
    if (transaction != null && mounted) await _openForm(transaction);
  }

  Future<bool> _saveBudgets(List<FinanceBudget> budgets) =>
      _saveData(_data.copyWith(budgets: budgets));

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
          maskAmounts: _maskAmountsEnabled,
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

  Future<void> _duplicateTransaction(FinanceTransaction transaction) async {
    final storage = AttachmentStorage();
    final attachments = <AttachmentRef>[];
    try {
      for (final attachment in transaction.attachments) {
        attachments.add(
          await storage.copyIntoAppStorage(
            sourcePath: attachment.path,
            name: attachment.name,
            isImage: attachment.isImage,
          ),
        );
      }
      final duplicate = FinanceTransaction.create(
        kind: transaction.kind,
        amount: transaction.amount,
        categoryId: transaction.categoryId,
        subcategory: transaction.subcategory,
        description: transaction.description,
        notes: transaction.notes,
        occurredAt: DateTime.now(),
        attachments: attachments,
        financialGoalId: transaction.financialGoalId,
        manualBudgetIds: transaction.manualBudgetIds,
      );
      final saved = await _saveData(
        _data.copyWith(transactions: [..._data.transactions, duplicate]),
      );
      if (saved) {
        _showMessage('Transaction duplicated with today’s date.');
      } else {
        await _deleteAttachments(attachments);
      }
    } catch (error) {
      await _deleteAttachments(attachments);
      if (mounted) _showMessage('Could not duplicate the transaction: $error');
    }
  }

  Future<void> _markUpcomingTransactionPaid(
    FinanceTransaction transaction,
  ) async {
    if (!transaction.isDraft ||
        transaction.loanId != null ||
        transaction.scheduledPaymentId != null) {
      return;
    }
    final updated = _data.copyWith(
      transactions: [
        for (final item in _data.transactions)
          if (item.id == transaction.id) item.withDraftStatus(false) else item,
      ],
    );
    if (await _saveData(updated)) {
      _showMessage('Upcoming transaction marked as paid.');
    }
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
          maskAmounts: _maskAmountsEnabled,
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
          result.addedFinancialGoals +
          result.addedBudgets;
      final updates = result.updatedTransactions +
          result.updatedCategories +
          result.updatedLoans +
          result.updatedScheduledPayments +
          result.updatedFinancialGoals +
          result.updatedBudgets;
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
    final periodTransactions = transactions
        .where((item) => _transactionDateFilter.includes(item.occurredAt))
        .toList();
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
    final unpaidUpcomingTransactions = _data.transactions
        .where(_isUnpaidUpcomingTransaction)
        .toList()
      ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
    final upcomingPayments = <_UpcomingPaymentItem>[];
    for (final payment in _data.scheduledPayments) {
      if (_selectedCategoryIds.isNotEmpty &&
          !_selectedCategoryIds.contains(payment.categoryId)) {
        continue;
      }
      final dueDate = payment.nextUpcomingAfter(now);
      if (dueDate != null) {
        upcomingPayments.add(
          _UpcomingPaymentItem(
            id: 'scheduled-${payment.id}',
            title: payment.title,
            amount: payment.amount,
            dueDate: dueDate,
          ),
        );
      }
    }
    for (final transaction in unpaidUpcomingTransactions) {
      if (_selectedCategoryIds.isNotEmpty &&
          !_selectedCategoryIds.contains(transaction.categoryId)) {
        continue;
      }
      upcomingPayments.add(
        _UpcomingPaymentItem(
          id: 'transaction-${transaction.id}',
          title: transaction.description.trim().isEmpty
              ? transaction.subcategory
              : transaction.description,
          amount: transaction.amount,
          dueDate: transaction.occurredAt,
          transaction: transaction,
        ),
      );
    }
    upcomingPayments.sort((first, second) {
      final dateOrder = first.dueDate.compareTo(second.dueDate);
      return dateOrder == 0 ? first.title.compareTo(second.title) : dateOrder;
    });
    final upcomingTotal = upcomingPayments.fold<double>(
      0,
      (total, upcoming) => total + upcoming.amount,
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

    return Stack(
      children: [
        Scaffold(
          appBar: AppBar(
            title: _selectedIndex == 0
                ? const Text('Talli',
                    style: TextStyle(fontWeight: FontWeight.w800))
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
                budgets: _data.budgets,
                budgetTransactions: transactions,
                maskAmounts: _maskAmountsEnabled,
                categories: _data.categories,
                categoriesById: categoriesById,
                currency: currency,
                transactionAmountLabel: (transaction) =>
                    _transactionAmountLabel(transaction, dashboardTransactions),
                transactionLinkLabel: _transactionLinkLabel,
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
                onDuplicate: _duplicateTransaction,
                onMarkPaid: _markUpcomingTransactionPaid,
                onManageBudgets: _openBudgets,
                onOpenBudget: (budget) => _openBudgets(budget.id),
              ),
              _TransactionsTab(
                transactions: periodTransactions
                    .where((item) => _filter == null || item.kind == _filter)
                    .toList(),
                allTransactions: periodTransactions,
                categoriesById: categoriesById,
                currency: currency,
                maskAmounts: _maskAmountsEnabled,
                transactionAmountLabel: (transaction) =>
                    _transactionAmountLabel(transaction, periodTransactions),
                transactionLinkLabel: _transactionLinkLabel,
                filter: _filter,
                onFilterChanged: (filter) => setState(() => _filter = filter),
                dateFilter: _transactionDateFilter,
                onPeriodChanged: (period) => setState(
                  () => _transactionDateFilter =
                      _transactionDateFilter.withPeriod(period, DateTime.now()),
                ),
                onStepPeriod: (amount) => setState(
                  () => _transactionDateFilter =
                      _transactionDateFilter.shift(amount),
                ),
                onEdit: _openForm,
                onDelete: _deleteTransaction,
                onDuplicate: _duplicateTransaction,
                pendingDrafts: pendingDrafts,
                onApproveDraft: _confirmDraft,
                pendingScheduledPaymentDrafts: pendingScheduledPaymentDrafts,
                onReviewScheduledPayment: _reviewScheduledPayment,
                unpaidUpcomingTransactions: unpaidUpcomingTransactions
                    .where(
                      (item) =>
                          _transactionDateFilter.includes(item.occurredAt),
                    )
                    .toList(),
                onMarkPaid: _markUpcomingTransactionPaid,
              ),
              _SettingsTab(
                themeMode: _data.themeMode,
                onThemeModeChanged: _changeThemeMode,
                googleDriveAccountEmail: _googleAccountEmail,
                googleDriveSyncLabel: _googleDriveSyncLabel(),
                googleDriveSyncError: _googleDriveSyncError,
                googleDriveSyncBusy: _googleDriveSyncBusy,
                onConnectGoogleDrive: _connectGoogleDrive,
                onSyncGoogleDrive: () => _syncGoogleDriveBackup(),
                onDisconnectGoogleDrive: _disconnectGoogleDrive,
                appLockEnabled: widget.appLockEnabled,
                onAppLockChanged: widget.onAppLockChanged,
                maskAmountsEnabled: _maskAmountsEnabled,
                onMaskAmountsChanged: _setMaskAmounts,
                geminiConfigured: _geminiConfigured,
                onManageGemini: _openGeminiSettings,
                onManageCategories: _openCategories,
                onManageLoans: _openLoans,
                onManageScheduledPayments: _openScheduledPayments,
                onManageUpiAttempts: _openUpiAttemptLog,
                onManageFinancialGoals: _openFinancialGoals,
                onManageBudgets: _openBudgets,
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
                  indicatorColor:
                      Theme.of(context).colorScheme.secondaryContainer,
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
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (_geminiConfigured) ...[
                      FloatingActionButton.extended(
                        heroTag: 'spend-analyser',
                        tooltip: 'Spend analyser',
                        onPressed: _openSpendAnalyser,
                        icon: const Icon(Icons.auto_awesome_rounded),
                        label: const Text('Spend analyser'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    FloatingActionButton.extended(
                      heroTag: 'scan-upi-pay',
                      tooltip: 'Scan & Pay',
                      onPressed: _saving ? null : _scanAndPay,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Scan & Pay'),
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
                ),
        ),
        if (_googleDriveSyncBusy)
          Positioned.fill(
            child: ColoredBox(
              color: Theme.of(context).colorScheme.scrim.withValues(alpha: .24),
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 16,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _googleAccountEmail == null
                              ? 'Connecting to Google…'
                              : 'Syncing your finance data…',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _currency(double value) =>
      _maskAmountsEnabled ? '••••' : _formatCurrency(value);

  String _transactionAmountLabel(
    FinanceTransaction transaction,
    List<FinanceTransaction> periodTransactions,
  ) {
    if (!_maskAmountsEnabled) {
      final sign = transaction.kind == TransactionKind.income ? '+' : '−';
      return '$sign${_formatCurrency(transaction.amount)}';
    }
    final total = periodTransactions
        .where((item) => item.kind == transaction.kind && !item.isDraft)
        .fold<double>(0, (sum, item) => sum + item.amount);
    final share = total <= 0 ? 0 : transaction.amount / total * 100;
    return '${share.toStringAsFixed(1)}%';
  }

  String? _transactionLinkLabel(FinanceTransaction transaction) {
    final links = _data.budgets
        .where((budget) => FinanceBudgetService.matches(budget, transaction))
        .map((budget) => budget.name)
        .toList();
    final goal = _data.financialGoals
        .where((item) => item.id == transaction.financialGoalId)
        .firstOrNull;
    if (goal != null) links.add('Goal: ${goal.name}');
    return links.isEmpty ? null : links.join(' · ');
  }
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
    required this.budgets,
    required this.budgetTransactions,
    required this.maskAmounts,
    required this.categories,
    required this.categoriesById,
    required this.currency,
    required this.transactionAmountLabel,
    required this.transactionLinkLabel,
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
    required this.onDuplicate,
    required this.onMarkPaid,
    required this.onManageBudgets,
    required this.onOpenBudget,
  });

  final double income;
  final double expenses;
  final List<FinanceTransaction> transactions;
  final List<FinanceTransaction> allTransactions;
  final List<FinanceBudget> budgets;
  final List<FinanceTransaction> budgetTransactions;
  final bool maskAmounts;
  final List<FinanceCategory> categories;
  final Map<String, FinanceCategory> categoriesById;
  final String Function(double) currency;
  final String Function(FinanceTransaction) transactionAmountLabel;
  final String? Function(FinanceTransaction) transactionLinkLabel;
  final String rangeLabel;
  final double upcomingTotal;
  final int upcomingCount;
  final VoidCallback onChooseRange;
  final Set<String> selectedCategoryIds;
  final Set<String> availableCategoryIds;
  final ValueChanged<String> onCategoryToggled;
  final List<_UpcomingPaymentItem> upcomingPayments;
  final List<String> widgetOrder;
  final ReorderCallback onReorder;
  final VoidCallback onSeeAll;
  final ValueChanged<FinanceTransaction> onEdit;
  final ValueChanged<FinanceTransaction> onDelete;
  final ValueChanged<FinanceTransaction> onDuplicate;
  final ValueChanged<FinanceTransaction> onMarkPaid;
  final VoidCallback onManageBudgets;
  final ValueChanged<FinanceBudget> onOpenBudget;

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
                  maskAmounts: maskAmounts,
                  rangeLabel: rangeLabel,
                  onChooseRange: onChooseRange,
                  dragHandle: dragHandle,
                ),
              'budgets' => FinanceBudgetOverviewCard(
                  budgets: budgets,
                  transactions: budgetTransactions,
                  maskAmounts: maskAmounts,
                  onOpen: onOpenBudget,
                  onCreate: onManageBudgets,
                ),
              'upcoming' => _UpcomingPaymentsCard(
                  payments: upcomingPayments,
                  currency: currency,
                  maskAmounts: maskAmounts,
                  dragHandle: dragHandle,
                  onMarkPaid: onMarkPaid,
                ),
              'activity' => _RecentActivityCard(
                  transactions: transactions,
                  categoriesById: categoriesById,
                  currency: currency,
                  onSeeAll: onSeeAll,
                  onEdit: onEdit,
                  onDelete: onDelete,
                  onDuplicate: onDuplicate,
                  transactionAmountLabel: transactionAmountLabel,
                  transactionLinkLabel: transactionLinkLabel,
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
    required this.transactionAmountLabel,
    required this.transactionLinkLabel,
    required this.onSeeAll,
    required this.onEdit,
    required this.onDelete,
    required this.onDuplicate,
    required this.dragHandle,
  });

  final List<FinanceTransaction> transactions;
  final Map<String, FinanceCategory> categoriesById;
  final String Function(double) currency;
  final String Function(FinanceTransaction) transactionAmountLabel;
  final String? Function(FinanceTransaction) transactionLinkLabel;
  final VoidCallback onSeeAll;
  final ValueChanged<FinanceTransaction> onEdit;
  final ValueChanged<FinanceTransaction> onDelete;
  final ValueChanged<FinanceTransaction> onDuplicate;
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
                for (var index = 0; index < transactions.length; index++)
                  Padding(
                    key: ValueKey('recent-activity-${transactions[index].id}'),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _TransactionTile(
                      transaction: transactions[index],
                      category: categoriesById[transactions[index].categoryId],
                      currency: currency,
                      amountLabel: transactionAmountLabel,
                      linkLabel: transactionLinkLabel(transactions[index]),
                      isLatest: index == 0,
                      onTap: () => onEdit(transactions[index]),
                      onDelete: () => onDelete(transactions[index]),
                      onDuplicate: () => onDuplicate(transactions[index]),
                    ),
                  ),
            ],
          ),
        ),
      );
}

class _UpcomingPaymentItem {
  const _UpcomingPaymentItem({
    required this.id,
    required this.title,
    required this.amount,
    required this.dueDate,
    this.transaction,
  });

  final String id;
  final String title;
  final double amount;
  final DateTime dueDate;
  final FinanceTransaction? transaction;
}

class _UpcomingPaymentsCard extends StatelessWidget {
  const _UpcomingPaymentsCard({
    required this.payments,
    required this.currency,
    required this.maskAmounts,
    required this.dragHandle,
    required this.onMarkPaid,
  });

  final List<_UpcomingPaymentItem> payments;
  final String Function(double) currency;
  final bool maskAmounts;
  final Widget dragHandle;
  final ValueChanged<FinanceTransaction> onMarkPaid;

  @override
  Widget build(BuildContext context) {
    final total =
        payments.fold<double>(0, (sum, payment) => sum + payment.amount);
    String amountLabel(double amount) => maskAmounts
        ? '${(total <= 0 ? 0 : amount / total * 100).toStringAsFixed(1)}% of upcoming'
        : currency(amount);
    return Card(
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
                  key: ValueKey('upcoming-payment-${upcoming.id}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    upcoming.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _upcomingPaymentDateLabel(upcoming),
                  ),
                  trailing: upcoming.transaction == null
                      ? Text(
                          amountLabel(upcoming.amount),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              amountLabel(upcoming.amount),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextButton(
                              key: ValueKey(
                                'mark-upcoming-paid-${upcoming.transaction!.id}',
                              ),
                              onPressed: () =>
                                  onMarkPaid(upcoming.transaction!),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 30),
                                padding: EdgeInsets.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('Mark paid'),
                            ),
                          ],
                        ),
                ),
          ],
        ),
      ),
    );
  }
}

String _upcomingPaymentDateLabel(_UpcomingPaymentItem payment) {
  final dueDate = DateTime(
    payment.dueDate.year,
    payment.dueDate.month,
    payment.dueDate.day,
  );
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final date = DateFormat('d MMM yyyy').format(dueDate);
  if (payment.transaction == null) return date;
  if (dueDate.isBefore(today)) return 'Overdue · $date';
  if (dueDate == today) return 'Unpaid · due today';
  return 'Unpaid · $date';
}

class _PendingEmiDrafts extends StatelessWidget {
  const _PendingEmiDrafts({
    required this.drafts,
    required this.currency,
    required this.maskAmounts,
    required this.onApprove,
  });

  final List<FinanceTransaction> drafts;
  final String Function(double) currency;
  final bool maskAmounts;
  final ValueChanged<FinanceTransaction> onApprove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = drafts.fold<double>(0, (sum, draft) => sum + draft.amount);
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
                        Text(
                          maskAmounts
                              ? '${(total <= 0 ? 0 : draft.amount / total * 100).toStringAsFixed(1)}% of EMI drafts'
                              : currency(draft.amount),
                        ),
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
    required this.maskAmounts,
    required this.onReview,
  });

  final List<FinanceTransaction> drafts;
  final String Function(double) currency;
  final bool maskAmounts;
  final ValueChanged<FinanceTransaction> onReview;

  @override
  Widget build(BuildContext context) {
    final total = drafts.fold<double>(0, (sum, draft) => sum + draft.amount);
    return Container(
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
                          '${maskAmounts ? '${(total <= 0 ? 0 : draft.amount / total * 100).toStringAsFixed(1)}% of drafts' : currency(draft.amount)}',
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
}

class _UnpaidUpcomingTransactionsCard extends StatelessWidget {
  const _UnpaidUpcomingTransactionsCard({
    required this.transactions,
    required this.currency,
    required this.maskAmounts,
    required this.onMarkPaid,
  });

  final List<FinanceTransaction> transactions;
  final String Function(double) currency;
  final bool maskAmounts;
  final ValueChanged<FinanceTransaction> onMarkPaid;

  @override
  Widget build(BuildContext context) {
    final total = transactions.fold<double>(
        0, (sum, transaction) => sum + transaction.amount);
    return Card(
      key: const ValueKey('unpaid-upcoming-transactions'),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Unpaid upcoming',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            for (final transaction in transactions)
              ListTile(
                key: ValueKey('unpaid-upcoming-${transaction.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  transaction.description.trim().isEmpty
                      ? transaction.subcategory
                      : transaction.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  _upcomingPaymentDateLabel(
                    _UpcomingPaymentItem(
                      id: transaction.id,
                      title: transaction.description,
                      amount: transaction.amount,
                      dueDate: transaction.occurredAt,
                      transaction: transaction,
                    ),
                  ),
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      maskAmounts
                          ? '${(total <= 0 ? 0 : transaction.amount / total * 100).toStringAsFixed(1)}% of upcoming'
                          : currency(transaction.amount),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextButton(
                      key: ValueKey('mark-unpaid-paid-${transaction.id}'),
                      onPressed: () => onMarkPaid(transaction),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 30),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Mark paid'),
                    ),
                  ],
                ),
              ),
          ],
        ),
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
    required this.maskAmounts,
    required this.transactionAmountLabel,
    required this.transactionLinkLabel,
    required this.filter,
    required this.onFilterChanged,
    required this.dateFilter,
    required this.onPeriodChanged,
    required this.onStepPeriod,
    required this.onEdit,
    required this.onDelete,
    required this.onDuplicate,
    required this.pendingDrafts,
    required this.onApproveDraft,
    required this.pendingScheduledPaymentDrafts,
    required this.onReviewScheduledPayment,
    required this.unpaidUpcomingTransactions,
    required this.onMarkPaid,
  });

  final List<FinanceTransaction> transactions;
  final List<FinanceTransaction> allTransactions;
  final Map<String, FinanceCategory> categoriesById;
  final String Function(double) currency;
  final bool maskAmounts;
  final String Function(FinanceTransaction) transactionAmountLabel;
  final String? Function(FinanceTransaction) transactionLinkLabel;
  final TransactionKind? filter;
  final ValueChanged<TransactionKind?> onFilterChanged;
  final TransactionDateFilter dateFilter;
  final ValueChanged<TransactionPeriod> onPeriodChanged;
  final ValueChanged<int> onStepPeriod;
  final ValueChanged<FinanceTransaction> onEdit;
  final ValueChanged<FinanceTransaction> onDelete;
  final ValueChanged<FinanceTransaction> onDuplicate;
  final List<FinanceTransaction> pendingDrafts;
  final ValueChanged<FinanceTransaction> onApproveDraft;
  final List<FinanceTransaction> pendingScheduledPaymentDrafts;
  final ValueChanged<FinanceTransaction> onReviewScheduledPayment;
  final List<FinanceTransaction> unpaidUpcomingTransactions;
  final ValueChanged<FinanceTransaction> onMarkPaid;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'All activity',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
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
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final entry in const [
                          (TransactionPeriod.day, 'Day'),
                          (TransactionPeriod.week, 'Week'),
                          (TransactionPeriod.month, 'Month'),
                          (TransactionPeriod.year, 'Year'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              key: ValueKey(
                                'transaction-period-${entry.$1.name}',
                              ),
                              label: Text(entry.$2),
                              selected: dateFilter.period == entry.$1,
                              onSelected: (_) => onPeriodChanged(entry.$1),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        key: const ValueKey('previous-transaction-period'),
                        tooltip: 'Previous period',
                        onPressed: () => onStepPeriod(-1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Center(
                          child: Text(
                            dateFilter.label(DateTime.now()),
                            key: const ValueKey('transaction-period-label'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('next-transaction-period'),
                        tooltip: 'Next period',
                        onPressed: () => onStepPeriod(1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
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
                      maskAmounts: maskAmounts,
                      onApprove: onApproveDraft,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (pendingScheduledPaymentDrafts.isNotEmpty) ...[
                    _PendingScheduledPaymentDrafts(
                      drafts: pendingScheduledPaymentDrafts,
                      currency: currency,
                      maskAmounts: maskAmounts,
                      onReview: onReviewScheduledPayment,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (unpaidUpcomingTransactions.isNotEmpty) ...[
                    _UnpaidUpcomingTransactionsCard(
                      transactions: unpaidUpcomingTransactions,
                      currency: currency,
                      maskAmounts: maskAmounts,
                      onMarkPaid: onMarkPaid,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (transactions.isEmpty &&
                      (allTransactions.isNotEmpty ||
                          pendingDrafts.isEmpty &&
                              pendingScheduledPaymentDrafts.isEmpty &&
                              unpaidUpcomingTransactions.isEmpty))
                    _EmptyState(hasTransactions: allTransactions.isNotEmpty),
                  for (final transaction in transactions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _TransactionTile(
                        transaction: transaction,
                        category: categoriesById[transaction.categoryId],
                        currency: currency,
                        amountLabel: transactionAmountLabel,
                        linkLabel: transactionLinkLabel(transaction),
                        isLatest: transactions.isNotEmpty &&
                            transaction.id == transactions.first.id,
                        onTap: () => onEdit(transaction),
                        onDelete: () => onDelete(transaction),
                        onDuplicate: () => onDuplicate(transaction),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _SettingsSectionTitle extends StatelessWidget {
  const _SettingsSectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
        child: Text(
          title.toUpperCase(),
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: .8,
          ),
        ),
      );
}

class _SettingsTab extends StatelessWidget {
  const _SettingsTab({
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.googleDriveAccountEmail,
    required this.googleDriveSyncLabel,
    required this.googleDriveSyncError,
    required this.googleDriveSyncBusy,
    required this.onConnectGoogleDrive,
    required this.onSyncGoogleDrive,
    required this.onDisconnectGoogleDrive,
    required this.appLockEnabled,
    required this.onAppLockChanged,
    required this.maskAmountsEnabled,
    required this.onMaskAmountsChanged,
    required this.geminiConfigured,
    required this.onManageGemini,
    required this.onManageCategories,
    required this.onManageLoans,
    required this.onManageScheduledPayments,
    required this.onManageUpiAttempts,
    required this.onManageFinancialGoals,
    required this.onManageBudgets,
    required this.onImportCsv,
    required this.onBackupAccount,
    required this.onBackupCsvAccount,
    required this.onImportCsvBackup,
  });

  final AppThemeMode themeMode;
  final ValueChanged<AppThemeMode> onThemeModeChanged;
  final String? googleDriveAccountEmail;
  final String googleDriveSyncLabel;
  final String? googleDriveSyncError;
  final bool googleDriveSyncBusy;
  final VoidCallback onConnectGoogleDrive;
  final VoidCallback onSyncGoogleDrive;
  final VoidCallback onDisconnectGoogleDrive;
  final bool appLockEnabled;
  final Future<void> Function(bool) onAppLockChanged;
  final bool maskAmountsEnabled;
  final Future<void> Function(bool) onMaskAmountsChanged;
  final bool geminiConfigured;
  final VoidCallback onManageGemini;
  final VoidCallback onManageCategories;
  final VoidCallback onManageLoans;
  final VoidCallback onManageScheduledPayments;
  final VoidCallback onManageUpiAttempts;
  final VoidCallback onManageFinancialGoals;
  final VoidCallback onManageBudgets;
  final VoidCallback onImportCsv;
  final VoidCallback onBackupAccount;
  final VoidCallback onBackupCsvAccount;
  final VoidCallback onImportCsvBackup;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            const _SettingsSectionTitle('Payments'),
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
                    Icons.qr_code_2_rounded,
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
                ),
                title: const Text(
                  'UPI test log',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Review and export Scan & Pay attempts'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onManageUpiAttempts,
              ),
            ),
            const SizedBox(height: 14),
            const _SettingsSectionTitle('Backup & data'),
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
                    Row(
                      children: [
                        Icon(
                          Icons.cloud_sync_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Google Drive backup',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Your finance records are stored in Talli’s private '
                      'Google Drive app data. Daily backups run when Android '
                      'and a network connection permit. Cloud records merge by '
                      'ID; cloud versions update matches, while local-only '
                      'records remain. Attachments stay on this device.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      googleDriveAccountEmail == null
                          ? googleDriveSyncLabel
                          : 'Signed in as $googleDriveAccountEmail · '
                              '$googleDriveSyncLabel',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (googleDriveSyncError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        googleDriveSyncError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (googleDriveAccountEmail == null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed:
                              googleDriveSyncBusy ? null : onConnectGoogleDrive,
                          icon: const Icon(Icons.login_rounded),
                          label: const Text('Sign in with Google'),
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.end,
                        children: [
                          OutlinedButton.icon(
                            onPressed: googleDriveSyncBusy
                                ? null
                                : onDisconnectGoogleDrive,
                            icon: const Icon(Icons.logout_rounded),
                            label: const Text('Sign out'),
                          ),
                          FilledButton.icon(
                            onPressed:
                                googleDriveSyncBusy ? null : onSyncGoogleDrive,
                            icon: googleDriveSyncBusy
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.sync_rounded),
                            label: Text(
                              googleDriveSyncBusy ? 'Syncing…' : 'Sync now',
                            ),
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
            const _SettingsSectionTitle('Your finances'),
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
                    color: Theme.of(context).colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.account_balance_wallet_outlined,
                    color: Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                ),
                title: const Text(
                  'Budgets',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Track recurring expenses and savings'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onManageBudgets,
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
            const _SettingsSectionTitle('AI & insights'),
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
            const _SettingsSectionTitle('Appearance & security'),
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
                    const Divider(height: 28),
                    SwitchListTile.adaptive(
                      key: const ValueKey('mask-amounts-toggle'),
                      contentPadding: EdgeInsets.zero,
                      value: maskAmountsEnabled,
                      onChanged: (enabled) async {
                        try {
                          await onMaskAmountsChanged(enabled);
                        } catch (error) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Could not ${enabled ? 'enable' : 'disable'} '
                                  'amount masking: $error',
                                ),
                              ),
                            );
                        }
                      },
                      secondary: const Icon(Icons.visibility_off_outlined),
                      title: const Text(
                        'Mask transaction amounts',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Hide exact values and show transaction percentages',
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
              child: SwitchListTile.adaptive(
                key: const ValueKey('app-lock-toggle'),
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
    required this.maskAmounts,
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
  final bool maskAmounts;
  final String rangeLabel;
  final VoidCallback onChooseRange;
  final Widget dragHandle;

  @override
  Widget build(BuildContext context) {
    final totalFlow = income + expenses;
    String amountLabel(double amount,
            {String label = 'of transaction total'}) =>
        maskAmounts
            ? '${(totalFlow <= 0 ? 0 : amount / totalFlow * 100).toStringAsFixed(1)}% $label'
            : currency(amount);
    return Container(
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
            amountLabel(balance),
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
                  amount: amountLabel(income),
                  icon: Icons.south_west_rounded,
                ),
              ),
              Expanded(
                child: _BalanceStat(
                  label: 'Expenses',
                  amount: amountLabel(expenses),
                  icon: Icons.north_east_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _BalanceStat(
            label: 'Upcoming payments · $upcomingCount',
            amount: maskAmounts
                ? (upcomingTotal == 0 ? '0%' : '100% of upcoming')
                : currency(upcomingTotal),
            icon: Icons.event_available_outlined,
            amountKey: const ValueKey('dashboard-upcoming-total'),
          ),
        ],
      ),
    );
  }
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
    this.amountLabel,
    this.linkLabel,
    required this.isLatest,
    required this.onTap,
    required this.onDelete,
    required this.onDuplicate,
  });

  final FinanceTransaction transaction;
  final FinanceCategory? category;
  final String Function(double) currency;
  final String Function(FinanceTransaction)? amountLabel;
  final String? linkLabel;
  final bool isLatest;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onDuplicate;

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
      color: isLatest
          ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .3)
          : Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isLatest
              ? Theme.of(context).colorScheme.primary.withValues(alpha: .65)
              : Theme.of(context).colorScheme.outlineVariant,
          width: isLatest ? 1.2 : .6,
        ),
      ),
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            transaction.description.trim().isEmpty
                                ? transaction.subcategory
                                : transaction.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (isLatest) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'LATEST',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onPrimary,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .4,
                              ),
                            ),
                          ),
                        ],
                      ],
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
                    if (transaction.notes.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        transaction.notes,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (linkLabel != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        linkLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontSize: 11,
                        ),
                      ),
                    ],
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
                    amountLabel?.call(transaction) ??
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
                      if (value == 'duplicate') onDuplicate();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(
                        value: 'duplicate',
                        child: Text('Duplicate'),
                      ),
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
