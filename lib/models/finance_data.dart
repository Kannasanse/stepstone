import 'dart:math' as math;

import 'package:uuid/uuid.dart';

enum TransactionKind { expense, income }

enum AppThemeMode { system, light, dark }

enum FinancialGoalType {
  home,
  vehicle,
  education,
  travel,
  emergencyFund,
  custom,
}

extension FinancialGoalTypeLabel on FinancialGoalType {
  String get label => switch (this) {
        FinancialGoalType.home => 'Home',
        FinancialGoalType.vehicle => 'Vehicle',
        FinancialGoalType.education => 'Education',
        FinancialGoalType.travel => 'Travel',
        FinancialGoalType.emergencyFund => 'Emergency fund',
        FinancialGoalType.custom => 'Custom',
      };

  List<String> get options => switch (this) {
        FinancialGoalType.home => const [
            'Apartment',
            'Villa',
            'Bungalow',
            'Townhouse',
            'Land',
          ],
        FinancialGoalType.vehicle => const [
            'Car',
            'Motorcycle',
            'Bicycle',
            'Other vehicle',
          ],
        FinancialGoalType.education => const [
            'College',
            'Course',
            'Certification',
            'Other education',
          ],
        FinancialGoalType.travel => const [
            'Domestic trip',
            'International trip',
            'Other travel',
          ],
        FinancialGoalType.emergencyFund => const [
            'Medical',
            'Job loss',
            'Family needs',
            'General emergency',
          ],
        FinancialGoalType.custom => const [],
      };
}

enum GoalDurationUnit { days, months, years }

extension GoalDurationUnitLabel on GoalDurationUnit {
  String get label => switch (this) {
        GoalDurationUnit.days => 'Days',
        GoalDurationUnit.months => 'Months',
        GoalDurationUnit.years => 'Years',
      };
}

class FinancialGoalContribution {
  FinancialGoalContribution({
    required this.id,
    required double amount,
    required DateTime date,
  })  : amount = (amount * 100).roundToDouble() / 100,
        date = _dateOnly(date) {
    if (id.isEmpty || !amount.isFinite || this.amount <= 0) {
      throw const FormatException('Goal contribution details are invalid.');
    }
  }

  final String id;
  final double amount;
  final DateTime date;

  Map<String, Object?> toJson() => {
        'id': id,
        'amount': amount,
        'date': date.toIso8601String(),
      };

  factory FinancialGoalContribution.fromJson(Map<String, Object?> json) =>
      FinancialGoalContribution(
        id: json['id']! as String,
        amount: (json['amount']! as num).toDouble(),
        date: DateTime.parse(json['date']! as String),
      );
}

class FinancialGoal {
  FinancialGoal({
    required this.id,
    required String name,
    required this.type,
    required String option,
    required double targetAmount,
    required this.duration,
    required this.durationUnit,
    required DateTime startDate,
    String description = '',
    this.aiPlan,
    List<FinancialGoalContribution> contributions = const [],
  })  : name = name.trim(),
        option = option.trim(),
        targetAmount = (targetAmount * 100).roundToDouble() / 100,
        startDate = _dateOnly(startDate),
        description = description.trim(),
        contributions = List.unmodifiable(contributions) {
    if (id.isEmpty ||
        this.name.isEmpty ||
        !targetAmount.isFinite ||
        this.targetAmount <= 0 ||
        duration <= 0 ||
        this.option.isEmpty) {
      throw const FormatException('Financial goal details are invalid.');
    }
  }

  final String id;
  final String name;
  final FinancialGoalType type;
  final String option;
  final double targetAmount;
  final String description;
  final int duration;
  final GoalDurationUnit durationUnit;
  final DateTime startDate;
  final List<FinancialGoalContribution> contributions;
  final String? aiPlan;

  double get savedAmount => contributions.fold<double>(
        0,
        (total, item) => total + item.amount,
      );

  double get remainingAmount => math.max(0.0, targetAmount - savedAmount);

  double get progress =>
      (savedAmount / targetAmount).clamp(0.0, 1.0).toDouble();

  DateTime get targetDate {
    if (durationUnit == GoalDurationUnit.days) {
      return startDate.add(Duration(days: duration));
    }
    final monthCount =
        durationUnit == GoalDurationUnit.years ? duration * 12 : duration;
    final month = DateTime(startDate.year, startDate.month + monthCount);
    final finalDay = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(
      month.year,
      month.month,
      startDate.day <= finalDay ? startDate.day : finalDay,
    );
  }

  FinancialGoal withPlan(String plan) => FinancialGoal(
        id: id,
        name: name,
        type: type,
        option: option,
        targetAmount: targetAmount,
        description: description,
        duration: duration,
        durationUnit: durationUnit,
        startDate: startDate,
        contributions: contributions,
        aiPlan: plan,
      );

  FinancialGoal withContribution(FinancialGoalContribution contribution) =>
      FinancialGoal(
        id: id,
        name: name,
        type: type,
        option: option,
        targetAmount: targetAmount,
        description: description,
        duration: duration,
        durationUnit: durationUnit,
        startDate: startDate,
        contributions: [...contributions, contribution],
        aiPlan: aiPlan,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'option': option,
        'targetAmount': targetAmount,
        'description': description,
        'duration': duration,
        'durationUnit': durationUnit.name,
        'startDate': startDate.toIso8601String(),
        'contributions': contributions.map((item) => item.toJson()).toList(),
        'aiPlan': aiPlan,
      };

  factory FinancialGoal.fromJson(Map<String, Object?> json) {
    final rawContributions = json['contributions'];
    if (rawContributions != null && rawContributions is! List<Object?>) {
      throw const FormatException('Goal contributions are invalid.');
    }
    return FinancialGoal(
      id: json['id']! as String,
      name: json['name']! as String,
      type: FinancialGoalType.values.firstWhere(
        (item) => item.name == json['type'],
        orElse: () =>
            throw const FormatException('Financial goal type is invalid.'),
      ),
      option: json['option']! as String,
      targetAmount: (json['targetAmount']! as num).toDouble(),
      description: json['description'] as String? ?? '',
      duration: json['duration']! as int,
      durationUnit: GoalDurationUnit.values.firstWhere(
        (item) => item.name == json['durationUnit'],
        orElse: () =>
            throw const FormatException('Goal duration unit is invalid.'),
      ),
      startDate: DateTime.parse(json['startDate']! as String),
      contributions: (rawContributions as List<Object?>? ?? const [])
          .map(
            (item) => FinancialGoalContribution.fromJson(
              item! as Map<String, Object?>,
            ),
          )
          .toList(),
      aiPlan: json['aiPlan'] as String?,
    );
  }
}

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
    this.scheduledPaymentId,
    this.scheduledPaymentOccurrence,
    this.notes = '',
    this.financialGoalId,
    List<String> manualBudgetIds = const [],
  })  : attachments = List.unmodifiable(attachments),
        manualBudgetIds = List.unmodifiable(manualBudgetIds.toSet());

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
  final String? scheduledPaymentId;
  final DateTime? scheduledPaymentOccurrence;
  final String notes;
  final String? financialGoalId;
  final List<String> manualBudgetIds;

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
    String? scheduledPaymentId,
    DateTime? scheduledPaymentOccurrence,
    String notes = '',
    String? financialGoalId,
    List<String> manualBudgetIds = const [],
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
      scheduledPaymentId: scheduledPaymentId,
      scheduledPaymentOccurrence: scheduledPaymentOccurrence,
      notes: notes,
      financialGoalId: financialGoalId,
      manualBudgetIds: manualBudgetIds,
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
        scheduledPaymentId: scheduledPaymentId,
        scheduledPaymentOccurrence: scheduledPaymentOccurrence,
        notes: notes,
        financialGoalId: financialGoalId,
        manualBudgetIds: manualBudgetIds,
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
        'scheduledPaymentId': scheduledPaymentId,
        'scheduledPaymentOccurrence':
            scheduledPaymentOccurrence?.toIso8601String(),
        'notes': notes,
        'financialGoalId': financialGoalId,
        'manualBudgetIds': manualBudgetIds,
      };

  factory FinanceTransaction.fromJson(Map<String, Object?> json) {
    final rawAttachments = json['attachments'];
    final rawBudgetIds = json['manualBudgetIds'];
    if (rawBudgetIds != null &&
        (rawBudgetIds is! List<Object?> ||
            rawBudgetIds.any((item) => item is! String))) {
      throw const FormatException('Manual budget links are invalid.');
    }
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
      scheduledPaymentId: json['scheduledPaymentId'] as String?,
      scheduledPaymentOccurrence: json['scheduledPaymentOccurrence'] == null
          ? null
          : DateTime.parse(json['scheduledPaymentOccurrence']! as String),
      notes: json['notes'] as String? ?? '',
      financialGoalId: json['financialGoalId'] as String?,
      manualBudgetIds: rawBudgetIds is List
          ? rawBudgetIds.whereType<String>().toList()
          : const [],
    );
  }
}

enum FinanceBudgetType { expense, savings }

extension FinanceBudgetTypeLabel on FinanceBudgetType {
  String get label => switch (this) {
        FinanceBudgetType.expense => 'Expense',
        FinanceBudgetType.savings => 'Savings',
      };

  TransactionKind get transactionKind => switch (this) {
        FinanceBudgetType.expense => TransactionKind.expense,
        FinanceBudgetType.savings => TransactionKind.income,
      };
}

enum FinanceBudgetPeriod { day, week, month, year }

extension FinanceBudgetPeriodLabel on FinanceBudgetPeriod {
  String get label => switch (this) {
        FinanceBudgetPeriod.day => 'Day',
        FinanceBudgetPeriod.week => 'Week',
        FinanceBudgetPeriod.month => 'Month',
        FinanceBudgetPeriod.year => 'Year',
      };
}

class FinanceBudget {
  FinanceBudget({
    required this.id,
    required String name,
    required double amount,
    required this.type,
    required this.period,
    required DateTime startDate,
    List<String> includedCategoryIds = const [],
    List<String> excludedCategoryIds = const [],
  })  : name = name.trim(),
        amount = (amount * 100).roundToDouble() / 100,
        startDate = _dateOnly(startDate),
        includedCategoryIds = List.unmodifiable(includedCategoryIds.toSet()),
        excludedCategoryIds = List.unmodifiable(excludedCategoryIds.toSet()) {
    if (id.isEmpty ||
        this.name.isEmpty ||
        !amount.isFinite ||
        this.amount <= 0 ||
        this
            .includedCategoryIds
            .toSet()
            .intersection(this.excludedCategoryIds.toSet())
            .isNotEmpty) {
      throw const FormatException('Budget details are invalid.');
    }
  }

  final String id;
  final String name;
  final double amount;
  final FinanceBudgetType type;
  final FinanceBudgetPeriod period;
  final DateTime startDate;
  final List<String> includedCategoryIds;
  final List<String> excludedCategoryIds;

  BudgetPeriodRange? rangeFor(DateTime date) {
    final dateOnly = _dateOnly(date);
    if (dateOnly.isBefore(startDate)) return null;
    var index = switch (period) {
      FinanceBudgetPeriod.day => dateOnly.difference(startDate).inDays,
      FinanceBudgetPeriod.week => dateOnly.difference(startDate).inDays ~/ 7,
      FinanceBudgetPeriod.month => (dateOnly.year - startDate.year) * 12 +
          dateOnly.month -
          startDate.month,
      FinanceBudgetPeriod.year => dateOnly.year - startDate.year,
    };
    var start = _periodStartAt(index);
    if (dateOnly.isBefore(start)) {
      index--;
      start = _periodStartAt(index);
    }
    return BudgetPeriodRange(start: start, end: _periodStartAt(index + 1));
  }

  bool matchesCategory(String categoryId) {
    if (excludedCategoryIds.contains(categoryId)) return false;
    return includedCategoryIds.isEmpty ||
        includedCategoryIds.contains(categoryId);
  }

  bool matchesTransaction(
    FinanceTransaction transaction, {
    bool manuallyLinked = false,
  }) {
    if (transaction.isDraft ||
        transaction.kind != type.transactionKind ||
        rangeFor(transaction.occurredAt) == null) {
      return false;
    }
    return manuallyLinked || matchesCategory(transaction.categoryId);
  }

  BudgetPeriodRange? currentRange([DateTime? date]) =>
      rangeFor(date ?? DateTime.now());

  DateTime _periodStartAt(int index) => switch (period) {
        FinanceBudgetPeriod.day => startDate.add(Duration(days: index)),
        FinanceBudgetPeriod.week => startDate.add(Duration(days: index * 7)),
        FinanceBudgetPeriod.month => _addMonths(startDate, index),
        FinanceBudgetPeriod.year => _addMonths(startDate, index * 12),
      };

  static DateTime _addMonths(DateTime date, int count) {
    final month = DateTime(date.year, date.month + count);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(
      month.year,
      month.month,
      date.day <= lastDay ? date.day : lastDay,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'amount': amount,
        'type': type.name,
        'period': period.name,
        'startDate': startDate.toIso8601String(),
        'includedCategoryIds': includedCategoryIds,
        'excludedCategoryIds': excludedCategoryIds,
      };

  factory FinanceBudget.fromJson(Map<String, Object?> json) {
    List<String> categoryIds(String key) {
      final value = json[key];
      if (value == null) return const [];
      if (value is! List<Object?> || value.any((item) => item is! String)) {
        throw FormatException('Budget $key are invalid.');
      }
      return value.cast<String>();
    }

    return FinanceBudget(
      id: json['id']! as String,
      name: json['name']! as String,
      amount: (json['amount']! as num).toDouble(),
      type: FinanceBudgetType.values.firstWhere(
        (item) => item.name == json['type'],
        orElse: () => throw const FormatException('Budget type is invalid.'),
      ),
      period: FinanceBudgetPeriod.values.firstWhere(
        (item) => item.name == json['period'],
        orElse: () => throw const FormatException('Budget period is invalid.'),
      ),
      startDate: DateTime.parse(json['startDate']! as String),
      includedCategoryIds: categoryIds('includedCategoryIds'),
      excludedCategoryIds: categoryIds('excludedCategoryIds'),
    );
  }
}

class BudgetPeriodRange {
  const BudgetPeriodRange({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  bool contains(DateTime date) {
    final value = _dateOnly(date);
    return !value.isBefore(start) && value.isBefore(end);
  }
}

enum PreclosureAdjustment { reduceTenure, reduceEmi }

class LoanPreclosure {
  LoanPreclosure({
    required this.id,
    required double amount,
    required DateTime date,
    required this.adjustment,
  })  : amount = (amount * 100).roundToDouble() / 100,
        date = DateTime(date.year, date.month, date.day);

  final String id;
  final double amount;
  final DateTime date;
  final PreclosureAdjustment adjustment;

  bool hasSameDetailsAs(LoanPreclosure other) =>
      id == other.id &&
      amount == other.amount &&
      date == other.date &&
      adjustment == other.adjustment;

  Map<String, Object?> toJson() => {
        'id': id,
        'amount': amount,
        'date': date.toIso8601String(),
        'adjustment': adjustment.name,
      };

  factory LoanPreclosure.fromJson(Map<String, Object?> json) {
    final amount = (json['amount']! as num).toDouble();
    final roundedAmount = (amount * 100).roundToDouble() / 100;
    final adjustmentName = json['adjustment']! as String;
    final adjustment = PreclosureAdjustment.values.firstWhere(
      (item) => item.name == adjustmentName,
      orElse: () => throw const FormatException(
        'Preclosure adjustment preference is invalid.',
      ),
    );
    if (!amount.isFinite || roundedAmount <= 0) {
      throw const FormatException('Preclosure amount must be greater than 0.');
    }
    return LoanPreclosure(
      id: json['id']! as String,
      amount: roundedAmount,
      date: DateTime.parse(json['date']! as String),
      adjustment: adjustment,
    );
  }
}

class FinanceLoan {
  FinanceLoan({
    required this.id,
    this.name = 'Loan',
    this.description = '',
    required this.principal,
    required this.annualInterestRate,
    required this.tenureMonths,
    required this.startDate,
    required this.firstEmiDate,
    List<LoanPreclosure> preclosures = const [],
  }) : preclosures = List.unmodifiable(preclosures);

  final String id;
  final String name;
  final String description;
  final double principal;
  final double annualInterestRate;
  final int tenureMonths;
  final DateTime startDate;
  final DateTime firstEmiDate;
  final List<LoanPreclosure> preclosures;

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

  bool hasSameDetailsAs(FinanceLoan other) =>
      id == other.id &&
      name == other.name &&
      description == other.description &&
      principal == other.principal &&
      annualInterestRate == other.annualInterestRate &&
      tenureMonths == other.tenureMonths &&
      startDate == other.startDate &&
      firstEmiDate == other.firstEmiDate &&
      preclosures.length == other.preclosures.length &&
      List.generate(preclosures.length, (index) => index).every((index) =>
          preclosures[index].hasSameDetailsAs(other.preclosures[index]));

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'principal': principal,
        'annualInterestRate': annualInterestRate,
        'tenureMonths': tenureMonths,
        'startDate': startDate.toIso8601String(),
        'firstEmiDate': firstEmiDate.toIso8601String(),
        'preclosures': preclosures.map((item) => item.toJson()).toList(),
      };

  factory FinanceLoan.fromJson(Map<String, Object?> json) {
    final principal = (json['principal']! as num).toDouble();
    final annualInterestRate = (json['annualInterestRate']! as num).toDouble();
    final tenureMonths = json['tenureMonths']! as int;
    final startDate = DateTime.parse(json['startDate']! as String);
    final firstEmiDate = DateTime.parse(json['firstEmiDate']! as String);
    final name = (json['name'] as String?)?.trim() ?? 'Loan';
    final rawPreclosures = json['preclosures'];
    if (rawPreclosures != null && rawPreclosures is! List<Object?>) {
      throw const FormatException('Loan preclosures are invalid.');
    }
    final preclosures = (rawPreclosures as List<Object?>? ?? const [])
        .map(
          (item) => LoanPreclosure.fromJson(item! as Map<String, Object?>),
        )
        .toList();
    if (!principal.isFinite ||
        principal <= 0 ||
        !annualInterestRate.isFinite ||
        annualInterestRate < 0 ||
        tenureMonths < 1 ||
        tenureMonths > 600 ||
        firstEmiDate.isBefore(startDate) ||
        name.isEmpty) {
      throw const FormatException('Loan details are invalid.');
    }
    return FinanceLoan(
      id: json['id']! as String,
      name: name,
      description: json['description'] as String? ?? '',
      principal: principal,
      annualInterestRate: annualInterestRate,
      tenureMonths: tenureMonths,
      startDate: startDate,
      firstEmiDate: firstEmiDate,
      preclosures: preclosures,
    );
  }
}

enum ScheduledPaymentRecurrence { oneTime, daily, monthly, yearly }

class FinanceScheduledPayment {
  FinanceScheduledPayment({
    required this.id,
    required String title,
    required double amount,
    required this.categoryId,
    required this.subcategory,
    required this.recurrence,
    required DateTime startDate,
    required DateTime nextDueDate,
    this.isActive = true,
  })  : title = title.trim(),
        amount = (amount * 100).roundToDouble() / 100,
        startDate = _dateOnly(startDate),
        nextDueDate = _dateOnly(nextDueDate) {
    if (this.title.isEmpty ||
        !amount.isFinite ||
        !this.amount.isFinite ||
        this.amount <= 0 ||
        categoryId.isEmpty ||
        subcategory.isEmpty ||
        this.nextDueDate.isBefore(this.startDate)) {
      throw const FormatException('Scheduled payment details are invalid.');
    }
  }

  final String id;
  final String title;
  final double amount;
  final String categoryId;
  final String subcategory;
  final ScheduledPaymentRecurrence recurrence;
  final DateTime startDate;
  final DateTime nextDueDate;
  final bool isActive;

  FinanceScheduledPayment copyWith({
    String? title,
    double? amount,
    String? categoryId,
    String? subcategory,
    ScheduledPaymentRecurrence? recurrence,
    DateTime? startDate,
    DateTime? nextDueDate,
    bool? isActive,
  }) =>
      FinanceScheduledPayment(
        id: id,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        categoryId: categoryId ?? this.categoryId,
        subcategory: subcategory ?? this.subcategory,
        recurrence: recurrence ?? this.recurrence,
        startDate: startDate ?? this.startDate,
        nextDueDate: nextDueDate ?? this.nextDueDate,
        isActive: isActive ?? this.isActive,
      );

  DateTime? nextOccurrenceAfter(DateTime occurrence) {
    if (recurrence == ScheduledPaymentRecurrence.oneTime) return null;
    final index = _occurrenceIndex(occurrence);
    var next = _occurrenceAt(index + 1);
    if (!next.isAfter(occurrence)) next = _occurrenceAt(index + 2);
    return next;
  }

  DateTime? nextUpcomingAfter(DateTime now) {
    if (!isActive) return null;
    if (recurrence == ScheduledPaymentRecurrence.oneTime) {
      return nextDueDate.isAfter(now) ? nextDueDate : null;
    }
    if (nextDueDate.isAfter(now)) return nextDueDate;

    final index = _occurrenceIndex(now);
    var candidate = _occurrenceAt(index);
    if (!candidate.isAfter(now)) candidate = _occurrenceAt(index + 1);
    return candidate;
  }

  bool hasSameDetailsAs(FinanceScheduledPayment other) =>
      id == other.id &&
      title == other.title &&
      amount == other.amount &&
      categoryId == other.categoryId &&
      subcategory == other.subcategory &&
      recurrence == other.recurrence &&
      startDate == other.startDate &&
      nextDueDate == other.nextDueDate &&
      isActive == other.isActive;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'amount': amount,
        'categoryId': categoryId,
        'subcategory': subcategory,
        'recurrence': recurrence.name,
        'startDate': startDate.toIso8601String(),
        'nextDueDate': nextDueDate.toIso8601String(),
        'isActive': isActive,
      };

  factory FinanceScheduledPayment.fromJson(Map<String, Object?> json) {
    final recurrenceName = json['recurrence']! as String;
    final recurrence = ScheduledPaymentRecurrence.values.firstWhere(
      (item) => item.name == recurrenceName,
      orElse: () => throw const FormatException(
        'Scheduled payment recurrence is invalid.',
      ),
    );
    return FinanceScheduledPayment(
      id: json['id']! as String,
      title: json['title']! as String,
      amount: (json['amount']! as num).toDouble(),
      categoryId: json['categoryId']! as String,
      subcategory: json['subcategory']! as String,
      recurrence: recurrence,
      startDate: DateTime.parse(json['startDate']! as String),
      nextDueDate: DateTime.parse(json['nextDueDate']! as String),
      isActive: json['isActive'] as bool? ?? true,
    );
  }

  int _occurrenceIndex(DateTime date) {
    switch (recurrence) {
      case ScheduledPaymentRecurrence.oneTime:
        return 0;
      case ScheduledPaymentRecurrence.daily:
        final startUtc =
            DateTime.utc(startDate.year, startDate.month, startDate.day);
        final dateUtc = DateTime.utc(date.year, date.month, date.day);
        final days = dateUtc.difference(startUtc).inDays;
        return days < 0 ? 0 : days;
      case ScheduledPaymentRecurrence.monthly:
        final months =
            (date.year - startDate.year) * 12 + date.month - startDate.month;
        return months < 0 ? 0 : months;
      case ScheduledPaymentRecurrence.yearly:
        final years = date.year - startDate.year;
        return years < 0 ? 0 : years;
    }
  }

  DateTime _occurrenceAt(int index) {
    switch (recurrence) {
      case ScheduledPaymentRecurrence.oneTime:
        return startDate;
      case ScheduledPaymentRecurrence.daily:
        return startDate.add(Duration(days: index));
      case ScheduledPaymentRecurrence.monthly:
        final month = DateTime(startDate.year, startDate.month + index);
        final lastDay = DateTime(month.year, month.month + 1, 0).day;
        return DateTime(
          month.year,
          month.month,
          startDate.day <= lastDay ? startDate.day : lastDay,
        );
      case ScheduledPaymentRecurrence.yearly:
        final lastDay = DateTime(
          startDate.year + index,
          startDate.month + 1,
          0,
        ).day;
        return DateTime(
          startDate.year + index,
          startDate.month,
          startDate.day <= lastDay ? startDate.day : lastDay,
        );
    }
  }
}

DateTime _dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

class FinanceData {
  FinanceData({
    required List<FinanceTransaction> transactions,
    required List<FinanceCategory> categories,
    List<FinanceLoan> loans = const [],
    List<FinanceScheduledPayment> scheduledPayments = const [],
    List<FinancialGoal> financialGoals = const [],
    List<FinanceBudget> budgets = const [],
    this.themeMode = AppThemeMode.system,
  })  : transactions = List.unmodifiable(transactions),
        categories = List.unmodifiable(categories),
        loans = List.unmodifiable(loans),
        scheduledPayments = List.unmodifiable(scheduledPayments),
        financialGoals = List.unmodifiable(financialGoals),
        budgets = List.unmodifiable(budgets);

  final List<FinanceTransaction> transactions;
  final List<FinanceCategory> categories;
  final List<FinanceLoan> loans;
  final List<FinanceScheduledPayment> scheduledPayments;
  final List<FinancialGoal> financialGoals;
  final List<FinanceBudget> budgets;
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
    List<FinanceScheduledPayment>? scheduledPayments,
    List<FinancialGoal>? financialGoals,
    List<FinanceBudget>? budgets,
    AppThemeMode? themeMode,
  }) =>
      FinanceData(
        transactions: transactions ?? this.transactions,
        categories: categories ?? this.categories,
        loans: loans ?? this.loans,
        scheduledPayments: scheduledPayments ?? this.scheduledPayments,
        financialGoals: financialGoals ?? this.financialGoals,
        budgets: budgets ?? this.budgets,
        themeMode: themeMode ?? this.themeMode,
      );

  Map<String, Object?> toJson() => {
        'transactions':
            transactions.map((transaction) => transaction.toJson()).toList(),
        'categories': categories.map((category) => category.toJson()).toList(),
        'loans': loans.map((loan) => loan.toJson()).toList(),
        'scheduledPayments':
            scheduledPayments.map((payment) => payment.toJson()).toList(),
        'financialGoals': financialGoals.map((goal) => goal.toJson()).toList(),
        'budgets': budgets.map((budget) => budget.toJson()).toList(),
        'themeMode': themeMode.name,
      };

  factory FinanceData.fromJson(Map<String, Object?> json) {
    final rawLoans = json['loans'];
    final rawScheduledPayments = json['scheduledPayments'];
    final rawFinancialGoals = json['financialGoals'];
    final rawBudgets = json['budgets'];
    if (rawScheduledPayments != null &&
        rawScheduledPayments is! List<Object?>) {
      throw const FormatException('Scheduled payments are invalid.');
    }
    if (rawFinancialGoals != null && rawFinancialGoals is! List<Object?>) {
      throw const FormatException('Financial goals are invalid.');
    }
    if (rawBudgets != null && rawBudgets is! List<Object?>) {
      throw const FormatException('Budgets are invalid.');
    }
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
      scheduledPayments: (rawScheduledPayments as List<Object?>? ?? const [])
          .map(
            (item) =>
                FinanceScheduledPayment.fromJson(item! as Map<String, Object?>),
          )
          .toList(),
      financialGoals: (rawFinancialGoals as List<Object?>? ?? const [])
          .map(
            (item) => FinancialGoal.fromJson(item! as Map<String, Object?>),
          )
          .toList(),
      budgets: (rawBudgets as List<Object?>? ?? const [])
          .map(
            (item) => FinanceBudget.fromJson(item! as Map<String, Object?>),
          )
          .toList(),
      themeMode: AppThemeMode.values.firstWhere(
        (mode) => mode.name == json['themeMode'],
        orElse: () => AppThemeMode.system,
      ),
    );
  }
}
