import 'dart:convert';

import '../models/finance_data.dart';
import 'csv_codec.dart';

class CsvBackupException implements Exception {
  const CsvBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CsvBackupImportResult {
  const CsvBackupImportResult({
    required this.data,
    required this.addedTransactions,
    required this.updatedTransactions,
    required this.addedCategories,
    required this.updatedCategories,
    required this.addedLoans,
    required this.updatedLoans,
    required this.addedScheduledPayments,
    required this.updatedScheduledPayments,
    required this.addedFinancialGoals,
    required this.updatedFinancialGoals,
    required this.addedBudgets,
    required this.updatedBudgets,
  });

  final FinanceData data;
  final int addedTransactions;
  final int updatedTransactions;
  final int addedCategories;
  final int updatedCategories;
  final int addedLoans;
  final int updatedLoans;
  final int addedScheduledPayments;
  final int updatedScheduledPayments;
  final int addedFinancialGoals;
  final int updatedFinancialGoals;
  final int addedBudgets;
  final int updatedBudgets;
}

class FinanceCsvBackupService {
  static const _header = ['recordType', 'id', 'payload'];
  static const _maximumRows = 20000;

  static String export(FinanceData data) {
    final rows = <List<Object?>>[
      _header,
      [
        'metadata',
        'format',
        jsonEncode({
          'format': 'talli-csv-backup',
          'version': 4,
          'themeMode': data.themeMode.name,
        }),
      ],
      for (final category in data.categories)
        ['category', category.id, jsonEncode(category.toJson())],
      for (final transaction in data.transactions)
        [
          'transaction',
          transaction.id,
          jsonEncode({...transaction.toJson(), 'attachments': <Object?>[]}),
        ],
      for (final loan in data.loans)
        ['loan', loan.id, jsonEncode(loan.toJson())],
      for (final payment in data.scheduledPayments)
        ['scheduledPayment', payment.id, jsonEncode(payment.toJson())],
      for (final goal in data.financialGoals)
        ['financialGoal', goal.id, jsonEncode(goal.toJson())],
      for (final budget in data.budgets)
        ['budget', budget.id, jsonEncode(budget.toJson())],
    ];
    return CsvCodec.encode(rows);
  }

  static CsvBackupImportResult importBackup(
    String input,
    FinanceData current,
  ) {
    late final List<List<String>> rows;
    try {
      rows = CsvCodec.decode(input);
    } on FormatException catch (error) {
      throw CsvBackupException(error.message.toString());
    }
    if (rows.isEmpty) {
      throw const CsvBackupException('The CSV backup is empty.');
    }
    if (rows.length > _maximumRows + 1) {
      throw const CsvBackupException(
        'The CSV backup contains too many records.',
      );
    }
    if (rows.first.length != _header.length ||
        !_header
            .every((header) => rows.first[_header.indexOf(header)] == header)) {
      throw const CsvBackupException(
        'This is not a Talli CSV backup. Use the account-backup CSV file.',
      );
    }

    final categories = {for (final item in current.categories) item.id: item};
    final transactions = {
      for (final item in current.transactions) item.id: item,
    };
    final loans = {for (final item in current.loans) item.id: item};
    final scheduledPayments = {
      for (final item in current.scheduledPayments) item.id: item,
    };
    final financialGoals = {
      for (final item in current.financialGoals) item.id: item,
    };
    final budgets = {for (final item in current.budgets) item.id: item};
    var themeMode = current.themeMode;
    var foundMetadata = false;
    var addedTransactions = 0;
    var updatedTransactions = 0;
    var addedCategories = 0;
    var updatedCategories = 0;
    var addedLoans = 0;
    var updatedLoans = 0;
    var addedScheduledPayments = 0;
    var updatedScheduledPayments = 0;
    var addedFinancialGoals = 0;
    var updatedFinancialGoals = 0;
    var addedBudgets = 0;
    var updatedBudgets = 0;

    for (var index = 1; index < rows.length; index++) {
      final row = rows[index];
      if (row.every((value) => value.trim().isEmpty)) continue;
      if (row.length != _header.length) {
        throw CsvBackupException(
          'Row ${index + 1}: expected ${_header.length} columns.',
        );
      }
      final type = row[0];
      final id = row[1];
      final payload = row[2];
      if (id.isEmpty || payload.isEmpty) {
        throw CsvBackupException(
          'Row ${index + 1}: record ID and payload are required.',
        );
      }

      try {
        final value = jsonDecode(payload);
        if (value is! Map<String, Object?>) {
          throw const FormatException('Record payload must be a JSON object.');
        }
        switch (type) {
          case 'metadata':
            if (foundMetadata || id != 'format') {
              throw const FormatException('Invalid backup metadata record.');
            }
            if (value['format'] != 'talli-csv-backup' ||
                (value['version'] != 1 &&
                    value['version'] != 2 &&
                    value['version'] != 3 &&
                    value['version'] != 4)) {
              throw const FormatException(
                'This Talli backup version is not supported.',
              );
            }
            final mode = value['themeMode'];
            if (mode is String) {
              themeMode = AppThemeMode.values.firstWhere(
                (item) => item.name == mode,
                orElse: () => throw const FormatException(
                  'Backup contains an invalid theme mode.',
                ),
              );
            }
            foundMetadata = true;
          case 'category':
            final category = FinanceCategory.fromJson(value);
            _validateRecordId(id, category.id);
            if (categories.containsKey(id)) {
              updatedCategories++;
            } else {
              addedCategories++;
            }
            categories[id] = category;
          case 'transaction':
            var transaction = FinanceTransaction.fromJson(value);
            _validateRecordId(id, transaction.id);
            if (transactions.containsKey(id)) {
              updatedTransactions++;
              final existing = transactions[id]!;
              if (transaction.attachments.isEmpty &&
                  existing.attachments.isNotEmpty) {
                transaction = FinanceTransaction(
                  id: transaction.id,
                  kind: transaction.kind,
                  amount: transaction.amount,
                  categoryId: transaction.categoryId,
                  subcategory: transaction.subcategory,
                  description: transaction.description,
                  occurredAt: transaction.occurredAt,
                  attachments: existing.attachments,
                  isDraft: transaction.isDraft,
                  loanId: transaction.loanId,
                  loanInstallmentIndex: transaction.loanInstallmentIndex,
                  scheduledPaymentId: transaction.scheduledPaymentId,
                  scheduledPaymentOccurrence:
                      transaction.scheduledPaymentOccurrence,
                  notes: transaction.notes,
                  financialGoalId: transaction.financialGoalId,
                  manualBudgetIds: transaction.manualBudgetIds,
                );
              }
            } else {
              addedTransactions++;
            }
            transactions[id] = transaction;
          case 'loan':
            final loan = FinanceLoan.fromJson(value);
            _validateRecordId(id, loan.id);
            if (loans.containsKey(id)) {
              updatedLoans++;
            } else {
              addedLoans++;
            }
            loans[id] = loan;
          case 'scheduledPayment':
            final payment = FinanceScheduledPayment.fromJson(value);
            _validateRecordId(id, payment.id);
            if (scheduledPayments.containsKey(id)) {
              updatedScheduledPayments++;
            } else {
              addedScheduledPayments++;
            }
            scheduledPayments[id] = payment;
          case 'financialGoal':
            final goal = FinancialGoal.fromJson(value);
            _validateRecordId(id, goal.id);
            if (financialGoals.containsKey(id)) {
              updatedFinancialGoals++;
            } else {
              addedFinancialGoals++;
            }
            financialGoals[id] = goal;
          case 'budget':
            final budget = FinanceBudget.fromJson(value);
            _validateRecordId(id, budget.id);
            if (budgets.containsKey(id)) {
              updatedBudgets++;
            } else {
              addedBudgets++;
            }
            budgets[id] = budget;
          default:
            throw FormatException('Unknown record type "$type".');
        }
      } on FormatException catch (error) {
        throw CsvBackupException('Row ${index + 1}: ${error.message}');
      } on TypeError catch (error) {
        throw CsvBackupException(
          'Row ${index + 1}: the backup record has invalid fields ($error).',
        );
      }
    }

    if (!foundMetadata) {
      throw const CsvBackupException('Backup metadata is missing.');
    }

    return CsvBackupImportResult(
      data: current.copyWith(
        transactions: transactions.values.toList(),
        categories: categories.values.toList(),
        loans: loans.values.toList(),
        scheduledPayments: scheduledPayments.values.toList(),
        financialGoals: financialGoals.values.toList(),
        budgets: budgets.values.toList(),
        themeMode: themeMode,
      ),
      addedTransactions: addedTransactions,
      updatedTransactions: updatedTransactions,
      addedCategories: addedCategories,
      updatedCategories: updatedCategories,
      addedLoans: addedLoans,
      updatedLoans: updatedLoans,
      addedScheduledPayments: addedScheduledPayments,
      updatedScheduledPayments: updatedScheduledPayments,
      addedFinancialGoals: addedFinancialGoals,
      updatedFinancialGoals: updatedFinancialGoals,
      addedBudgets: addedBudgets,
      updatedBudgets: updatedBudgets,
    );
  }

  static void _validateRecordId(String rowId, String payloadId) {
    if (rowId != payloadId) {
      throw const FormatException('Record ID does not match its payload.');
    }
  }
}
