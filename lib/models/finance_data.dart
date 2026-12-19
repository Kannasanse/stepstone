import 'dart:math' as math;

import 'package:uuid/uuid.dart';

enum TransactionKind { expense, income }

enum AppThemeMode { system, light, dark }

extension TransactionKindLabel on TransactionKind {
  String get label => this == TransactionKind.expense ? 'Expense' : 'Income';

  static TransactionKind fromJson(Object? value) {
    return TransactionKind.values.firstWhere(
      (kind) => kind.name == value,
      orElse: () => throw FormatException('Unknown transaction kind: $value'),
    );
  }
}

class FinanceCategory {
  FinanceCategory({
    required this.id,
    required this.name,
    required this.kind,
    required List<String> subcategories,
    this.iconKey = 'category',
    Map<String, String> subcategoryIconKeys = const {},
    this.isCustom = false,
  })  : subcategories = List.unmodifiable(subcategories),
        subcategoryIconKeys = Map.unmodifiable(subcategoryIconKeys);

  final String id;
  final String name;
  final TransactionKind kind;
  final List<String> subcategories;
  final String iconKey;
  final Map<String, String> subcategoryIconKeys;
  final bool isCustom;

  String iconKeyForSubcategory(String name) =>
      subcategoryIconKeys[name] ?? defaultIconForSubcategory(name);

  FinanceCategory withSubcategory(String name, {String? iconKey}) {
    if (subcategories.any((item) => item.toLowerCase() == name.toLowerCase())) {
      return this;
    }
    return FinanceCategory(
      id: id,
      name: this.name,
      kind: kind,
      subcategories: [...subcategories, name],
      iconKey: this.iconKey,
      subcategoryIconKeys: {
        ...subcategoryIconKeys,
        name: iconKey ?? defaultIconForSubcategory(name),
      },
      isCustom: isCustom,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'subcategories': subcategories,
        'iconKey': iconKey,
        'subcategoryIconKeys': subcategoryIconKeys,
        'isCustom': isCustom,
      };

  factory FinanceCategory.fromJson(Map<String, Object?> json) {
    final name = json['name']! as String;
    final subcategories =
        (json['subcategories']! as List<Object?>).cast<String>();
    final subcategoryIcons = <String, String>{};
    final rawIcons = json['subcategoryIconKeys'];
    if (rawIcons is Map) {
      for (final entry in rawIcons.entries) {
        if (entry.key is String && entry.value is String) {
          subcategoryIcons[entry.key as String] = entry.value as String;
        }
      }
    }
    for (final subcategory in subcategories) {
      subcategoryIcons.putIfAbsent(
        subcategory,
        () => defaultIconForSubcategory(subcategory),
      );
    }

    return FinanceCategory(
      id: json['id']! as String,
      name: name,
      kind: TransactionKindLabel.fromJson(json['kind']),
      subcategories: subcategories,
      iconKey: json['iconKey'] as String? ?? defaultIconForCategory(name),
      subcategoryIconKeys: subcategoryIcons,
      isCustom: json['isCustom'] as bool? ?? false,
    );
  }
}

String defaultIconForCategory(String name) {
  switch (name.toLowerCase()) {
    case 'food & dining':
      return 'food';
    case 'home':
      return 'home';
    case 'transport':
      return 'transport';
    case 'health':
      return 'health';
    case 'lifestyle':
      return 'shopping';
    case 'work':
      return 'work';
    case 'investments':
      return 'investment';
    default:
      return 'category';
  }
}

String defaultIconForSubcategory(String name) {
  switch (name.toLowerCase()) {
    case 'groceries':
      return 'groceries';
    case 'restaurants':
      return 'food';
    case 'coffee':
      return 'coffee';
    case 'rent':
    case 'supplies':
      return 'home';
    case 'utilities':
      return 'utilities';
    case 'fuel':
    case 'taxi':
    case 'public transit':
      return 'transport';
    case 'doctor':
    case 'pharmacy':
    case 'fitness':
      return 'health';
    case 'shopping':
      return 'shopping';
    case 'entertainment':
      return 'entertainment';
    case 'salary':
    case 'freelance':
    case 'bonus':
      return 'work';
    case 'interest':
    case 'dividends':
    case 'returns':
      return 'investment';
    case 'gift':
      return 'gift';
    default:
      return 'receipt';
  }
}

class AttachmentRef {
  const AttachmentRef({
    required this.path,
    required this.name,
    required this.isImage,
  });

  final String path;
  final String name;
  final bool isImage;

  Map<String, Object?> toJson() => {
        'path': path,
        'name': name,
        'isImage': isImage,
      };

  factory AttachmentRef.fromJson(Map<String, Object?> json) => AttachmentRef(
        path: json['path']! as String,
        name: json['name']! as String,
        isImage: json['isImage']! as bool,
      );
}

class FinanceTransaction {
  FinanceTransaction({
    required this.id,
    required this.kind,
    required this.amount,
    required this.categoryId,
    required this.subcategory,
    required this.description,
    required this.occurredAt,
    required List<AttachmentRef> attachments,
    this.isDraft = false,
    this.loanId,
    this.loanInstallmentIndex,
  }) : attachments = List.unmodifiable(attachments);

  final String id;
  final TransactionKind kind;
  final double amount;
  final String categoryId;
  final String subcategory;
  final String description;
  final DateTime occurredAt;
  final List<AttachmentRef> attachments;
  final bool isDraft;
  final String? loanId;
  final int? loanInstallmentIndex;

  factory FinanceTransaction.create({
    String? id,
    required TransactionKind kind,
    required double amount,
    required String categoryId,
    required String subcategory,
    required String description,
    required DateTime occurredAt,
    required List<AttachmentRef> attachments,
    bool isDraft = false,
    String? loanId,
    int? loanInstallmentIndex,
  }) {
    return FinanceTransaction(
      id: id ?? const Uuid().v4(),
      kind: kind,
      amount: amount,
      categoryId: categoryId,
      subcategory: subcategory,
      description: description,
      occurredAt: occurredAt,
      attachments: attachments,
      isDraft: isDraft,
      loanId: loanId,
      loanInstallmentIndex: loanInstallmentIndex,
    );
  }

  FinanceTransaction withDraftStatus(bool value) => FinanceTransaction(
        id: id,
        kind: kind,
        amount: amount,
        categoryId: categoryId,
        subcategory: subcategory,
        description: description,
        occurredAt: occurredAt,
        attachments: attachments,
        isDraft: value,
        loanId: loanId,
        loanInstallmentIndex: loanInstallmentIndex,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'amount': amount,
        'categoryId': categoryId,
        'subcategory': subcategory,
        'description': description,
        'occurredAt': occurredAt.toIso8601String(),
        'attachments':
            attachments.map((attachment) => attachment.toJson()).toList(),
        'isDraft': isDraft,
        'loanId': loanId,
        'loanInstallmentIndex': loanInstallmentIndex,
      };

  factory FinanceTransaction.fromJson(Map<String, Object?> json) {
    final rawAttachments = json['attachments'];
    return FinanceTransaction(
      id: json['id']! as String,
      kind: TransactionKindLabel.fromJson(json['kind']),
      amount: (json['amount']! as num).toDouble(),
      categoryId: json['categoryId']! as String,
      subcategory: json['subcategory']! as String,
      description: json['description']! as String,
      occurredAt: DateTime.parse(json['occurredAt']! as String),
      attachments: (rawAttachments is List<Object?> ? rawAttachments : const [])
          .map((item) => AttachmentRef.fromJson(item! as Map<String, Object?>))
          .toList(),
      isDraft: json['isDraft'] as bool? ?? false,
      loanId: json['loanId'] as String?,
      loanInstallmentIndex: json['loanInstallmentIndex'] as int?,
    );
  }
}

class FinanceLoan {
  FinanceLoan({
    required this.id,
    required this.principal,
    required this.annualInterestRate,
    required this.tenureMonths,
    required this.startDate,
    required this.firstEmiDate,
  });

  final String id;
  final double principal;
  final double annualInterestRate;
  final int tenureMonths;
  final DateTime startDate;
  final DateTime firstEmiDate;

  double get emiAmount {
    final monthlyRate = annualInterestRate / 1200;
    final installment = monthlyRate == 0
        ? principal / tenureMonths
        : principal *
            monthlyRate /
            (1 - math.pow(1 + monthlyRate, -tenureMonths));
    return (installment * 100).roundToDouble() / 100;
  }

  DateTime emiDateForInstallment(int index) {
    final month = DateTime(firstEmiDate.year, firstEmiDate.month + index);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(
      month.year,
      month.month,
      firstEmiDate.day <= lastDay ? firstEmiDate.day : lastDay,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'principal': principal,
        'annualInterestRate': annualInterestRate,
        'tenureMonths': tenureMonths,
        'startDate': startDate.toIso8601String(),
        'firstEmiDate': firstEmiDate.toIso8601String(),
      };

  factory FinanceLoan.fromJson(Map<String, Object?> json) {
    final principal = (json['principal']! as num).toDouble();
    final annualInterestRate = (json['annualInterestRate']! as num).toDouble();
    final tenureMonths = json['tenureMonths']! as int;
    final startDate = DateTime.parse(json['startDate']! as String);
    final firstEmiDate = DateTime.parse(json['firstEmiDate']! as String);
    if (!principal.isFinite ||
        principal <= 0 ||
        !annualInterestRate.isFinite ||
        annualInterestRate < 0 ||
        tenureMonths < 1 ||
        tenureMonths > 600 ||
        firstEmiDate.isBefore(startDate)) {
      throw const FormatException('Loan details are invalid.');
    }
    return FinanceLoan(
      id: json['id']! as String,
      principal: principal,
      annualInterestRate: annualInterestRate,
      tenureMonths: tenureMonths,
      startDate: startDate,
      firstEmiDate: firstEmiDate,
    );
  }
}

class FinanceData {
  FinanceData({
    required List<FinanceTransaction> transactions,
    required List<FinanceCategory> categories,
    List<FinanceLoan> loans = const [],
    this.themeMode = AppThemeMode.system,
  })  : transactions = List.unmodifiable(transactions),
        categories = List.unmodifiable(categories),
        loans = List.unmodifiable(loans);

  final List<FinanceTransaction> transactions;
  final List<FinanceCategory> categories;
  final List<FinanceLoan> loans;
  final AppThemeMode themeMode;

  static FinanceData initial() =>
      FinanceData(transactions: const [], categories: defaultCategories());

  static List<FinanceCategory> defaultCategories() => [
        FinanceCategory(
          id: 'expense_food',
          name: 'Food & dining',
          kind: TransactionKind.expense,
          subcategories: ['Groceries', 'Restaurants', 'Coffee'],
          iconKey: 'food',
          subcategoryIconKeys: {
            'Groceries': 'groceries',
            'Restaurants': 'food',
            'Coffee': 'coffee',
          },
        ),
        FinanceCategory(
          id: 'expense_home',
          name: 'Home',
          kind: TransactionKind.expense,
          subcategories: ['Rent', 'Utilities', 'Supplies'],
          iconKey: 'home',
          subcategoryIconKeys: {
            'Rent': 'home',
            'Utilities': 'utilities',
            'Supplies': 'shopping',
          },
        ),
        FinanceCategory(
          id: 'expense_transport',
          name: 'Transport',
          kind: TransactionKind.expense,
          subcategories: ['Fuel', 'Public transit', 'Taxi'],
          iconKey: 'transport',
          subcategoryIconKeys: {
            'Fuel': 'fuel',
            'Public transit': 'transport',
            'Taxi': 'transport',
          },
        ),
        FinanceCategory(
          id: 'expense_health',
          name: 'Health',
          kind: TransactionKind.expense,
          subcategories: ['Doctor', 'Pharmacy', 'Fitness'],
          iconKey: 'health',
          subcategoryIconKeys: {
            'Doctor': 'health',
            'Pharmacy': 'health',
            'Fitness': 'fitness',
          },
        ),
        FinanceCategory(
          id: 'expense_lifestyle',
          name: 'Lifestyle',
          kind: TransactionKind.expense,
          subcategories: ['Shopping', 'Entertainment', 'Personal care'],
          iconKey: 'shopping',
          subcategoryIconKeys: {
            'Shopping': 'shopping',
            'Entertainment': 'entertainment',
            'Personal care': 'health',
          },
        ),
        FinanceCategory(
          id: 'expense_other',
          name: 'Other',
          kind: TransactionKind.expense,
          subcategories: ['Miscellaneous'],
        ),
        FinanceCategory(
          id: 'income_work',
          name: 'Work',
          kind: TransactionKind.income,
          subcategories: ['Salary', 'Freelance', 'Bonus'],
          iconKey: 'work',
          subcategoryIconKeys: {
            'Salary': 'payments',
            'Freelance': 'computer',
            'Bonus': 'celebration',
          },
        ),
        FinanceCategory(
          id: 'income_investments',
          name: 'Investments',
          kind: TransactionKind.income,
          subcategories: ['Interest', 'Dividends', 'Returns'],
          iconKey: 'investment',
          subcategoryIconKeys: {
            'Interest': 'investment',
            'Dividends': 'payments',
            'Returns': 'payments',
          },
        ),
        FinanceCategory(
          id: 'income_other',
          name: 'Other',
          kind: TransactionKind.income,
          subcategories: ['Gift', 'Refund', 'Miscellaneous'],
          iconKey: 'payments',
          subcategoryIconKeys: {
            'Gift': 'gift',
            'Refund': 'payments',
            'Miscellaneous': 'receipt',
          },
        ),
        FinanceCategory(
          id: 'expense_loans',
          name: 'Loans & debt',
          kind: TransactionKind.expense,
          subcategories: ['EMI'],
          iconKey: 'payments',
          subcategoryIconKeys: {'EMI': 'payments'},
        ),
      ];

  FinanceData copyWith({
    List<FinanceTransaction>? transactions,
    List<FinanceCategory>? categories,
    List<FinanceLoan>? loans,
    AppThemeMode? themeMode,
  }) =>
      FinanceData(
        transactions: transactions ?? this.transactions,
        categories: categories ?? this.categories,
        loans: loans ?? this.loans,
        themeMode: themeMode ?? this.themeMode,
      );

  Map<String, Object?> toJson() => {
        'transactions':
            transactions.map((transaction) => transaction.toJson()).toList(),
        'categories': categories.map((category) => category.toJson()).toList(),
        'loans': loans.map((loan) => loan.toJson()).toList(),
        'themeMode': themeMode.name,
      };

  factory FinanceData.fromJson(Map<String, Object?> json) {
    final rawLoans = json['loans'];
    return FinanceData(
      transactions: (json['transactions']! as List<Object?>)
          .map(
            (item) =>
                FinanceTransaction.fromJson(item! as Map<String, Object?>),
          )
          .toList(),
      categories: (json['categories']! as List<Object?>)
          .map(
              (item) => FinanceCategory.fromJson(item! as Map<String, Object?>))
          .toList(),
      loans: (rawLoans is List<Object?> ? rawLoans : const [])
          .map((item) => FinanceLoan.fromJson(item! as Map<String, Object?>))
          .toList(),
      themeMode: AppThemeMode.values.firstWhere(
        (mode) => mode.name == json['themeMode'],
        orElse: () => AppThemeMode.system,
      ),
    );
  }
}
