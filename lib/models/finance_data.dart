import 'package:uuid/uuid.dart';

enum TransactionKind { expense, income }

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
    this.isCustom = false,
  }) : subcategories = List.unmodifiable(subcategories);

  final String id;
  final String name;
  final TransactionKind kind;
  final List<String> subcategories;
  final bool isCustom;

  FinanceCategory withSubcategory(String name) {
    if (subcategories.any((item) => item.toLowerCase() == name.toLowerCase())) {
      return this;
    }
    return FinanceCategory(
      id: id,
      name: this.name,
      kind: kind,
      subcategories: [...subcategories, name],
      isCustom: isCustom,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'subcategories': subcategories,
        'isCustom': isCustom,
      };

  factory FinanceCategory.fromJson(Map<String, Object?> json) {
    return FinanceCategory(
      id: json['id']! as String,
      name: json['name']! as String,
      kind: TransactionKindLabel.fromJson(json['kind']),
      subcategories: (json['subcategories']! as List<Object?>).cast<String>(),
      isCustom: json['isCustom'] as bool? ?? false,
    );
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
  }) : attachments = List.unmodifiable(attachments);

  final String id;
  final TransactionKind kind;
  final double amount;
  final String categoryId;
  final String subcategory;
  final String description;
  final DateTime occurredAt;
  final List<AttachmentRef> attachments;

  factory FinanceTransaction.create({
    String? id,
    required TransactionKind kind,
    required double amount,
    required String categoryId,
    required String subcategory,
    required String description,
    required DateTime occurredAt,
    required List<AttachmentRef> attachments,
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
    );
  }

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
      };

  factory FinanceTransaction.fromJson(Map<String, Object?> json) {
    return FinanceTransaction(
      id: json['id']! as String,
      kind: TransactionKindLabel.fromJson(json['kind']),
      amount: (json['amount']! as num).toDouble(),
      categoryId: json['categoryId']! as String,
      subcategory: json['subcategory']! as String,
      description: json['description']! as String,
      occurredAt: DateTime.parse(json['occurredAt']! as String),
      attachments: (json['attachments']! as List<Object?>)
          .map((item) => AttachmentRef.fromJson(item! as Map<String, Object?>))
          .toList(),
    );
  }
}

class FinanceData {
  FinanceData({
    required List<FinanceTransaction> transactions,
    required List<FinanceCategory> categories,
  })  : transactions = List.unmodifiable(transactions),
        categories = List.unmodifiable(categories);

  final List<FinanceTransaction> transactions;
  final List<FinanceCategory> categories;

  static FinanceData initial() =>
      FinanceData(transactions: const [], categories: defaultCategories());

  static List<FinanceCategory> defaultCategories() => [
        FinanceCategory(
          id: 'expense_food',
          name: 'Food & dining',
          kind: TransactionKind.expense,
          subcategories: ['Groceries', 'Restaurants', 'Coffee'],
        ),
        FinanceCategory(
          id: 'expense_home',
          name: 'Home',
          kind: TransactionKind.expense,
          subcategories: ['Rent', 'Utilities', 'Supplies'],
        ),
        FinanceCategory(
          id: 'expense_transport',
          name: 'Transport',
          kind: TransactionKind.expense,
          subcategories: ['Fuel', 'Public transit', 'Taxi'],
        ),
        FinanceCategory(
          id: 'expense_health',
          name: 'Health',
          kind: TransactionKind.expense,
          subcategories: ['Doctor', 'Pharmacy', 'Fitness'],
        ),
        FinanceCategory(
          id: 'expense_lifestyle',
          name: 'Lifestyle',
          kind: TransactionKind.expense,
          subcategories: ['Shopping', 'Entertainment', 'Personal care'],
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
        ),
        FinanceCategory(
          id: 'income_investments',
          name: 'Investments',
          kind: TransactionKind.income,
          subcategories: ['Interest', 'Dividends', 'Returns'],
        ),
        FinanceCategory(
          id: 'income_other',
          name: 'Other',
          kind: TransactionKind.income,
          subcategories: ['Gift', 'Refund', 'Miscellaneous'],
        ),
      ];

  FinanceData copyWith({
    List<FinanceTransaction>? transactions,
    List<FinanceCategory>? categories,
  }) =>
      FinanceData(
        transactions: transactions ?? this.transactions,
        categories: categories ?? this.categories,
      );

  Map<String, Object?> toJson() => {
        'transactions':
            transactions.map((transaction) => transaction.toJson()).toList(),
        'categories': categories.map((category) => category.toJson()).toList(),
      };

  factory FinanceData.fromJson(Map<String, Object?> json) => FinanceData(
        transactions: (json['transactions']! as List<Object?>)
            .map(
              (item) =>
                  FinanceTransaction.fromJson(item! as Map<String, Object?>),
            )
            .toList(),
        categories: (json['categories']! as List<Object?>)
            .map((item) =>
                FinanceCategory.fromJson(item! as Map<String, Object?>))
            .toList(),
      );
}
