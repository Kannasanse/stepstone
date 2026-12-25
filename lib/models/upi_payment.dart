import 'dart:convert';

enum UpiPaymentStatus { pending, success, failed }

enum UpiStatusSource { upiApp, user, system }

enum UpiConfirmation { yes, no, notSure }

class UpiQrData {
  const UpiQrData({
    required this.raw,
    required this.parameters,
    required this.hasAmountParameter,
  });

  final String raw;
  final Map<String, String> parameters;
  final bool hasAmountParameter;

  String? get payeeVpa => parameters['pa'];
  String? get payeeName => parameters['pn'];
  String? get merchantCode => parameters['mc'];
  String? get transactionReference => parameters['tr'];
  double? get amount {
    final value = double.tryParse(parameters['am'] ?? '');
    return value != null && value > 0 && value.isFinite ? value : null;
  }

  factory UpiQrData.parse(String raw) {
    final value = raw.trim();
    if (!RegExp(r'^upi://pay(?:\?|$)', caseSensitive: false).hasMatch(value)) {
      throw const FormatException('This is not a UPI payment QR code.');
    }

    final queryStart = value.indexOf('?');
    final query =
        queryStart < 0 ? '' : value.substring(queryStart + 1).split('#').first;
    final parameters = <String, String>{};
    for (final part in query.split('&')) {
      if (part.isEmpty) continue;
      final separator = part.indexOf('=');
      final key = separator < 0 ? part : part.substring(0, separator);
      final parameterValue = separator < 0 ? '' : part.substring(separator + 1);
      try {
        parameters[Uri.decodeQueryComponent(key).toLowerCase()] =
            Uri.decodeQueryComponent(parameterValue);
      } on FormatException {
        continue;
      }
    }

    return UpiQrData(
      raw: raw,
      parameters: Map.unmodifiable(parameters),
      hasAmountParameter: parameters.containsKey('am'),
    );
  }

  String uriForPayment({required double amount}) {
    if (hasAmountParameter) return raw;
    final fragmentIndex = raw.indexOf('#');
    final base = fragmentIndex < 0 ? raw : raw.substring(0, fragmentIndex);
    final fragment = fragmentIndex < 0 ? '' : raw.substring(fragmentIndex);
    final separator = !base.contains('?')
        ? '?'
        : base.endsWith('?') || base.endsWith('&')
            ? ''
            : '&';
    return '$base${separator}am=${amount.toStringAsFixed(2)}$fragment';
  }
}

class UpiNativeResult {
  const UpiNativeResult({
    required this.resultCode,
    required this.response,
    required this.extras,
  });

  final int? resultCode;
  final String? response;
  final Map<String, Object?> extras;

  String get fullRawResponse {
    final parts = <String>[];
    if (resultCode != null) parts.add('resultCode: $resultCode');
    if (response != null && response!.isNotEmpty) {
      parts.add('response: $response');
    }
    if (extras.isNotEmpty) {
      parts.add('extras: ${jsonEncode(_jsonSafe(extras))}');
    }
    return parts.join('\n');
  }

  static Object? _jsonSafe(Object? value) {
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }
    if (value is Map) {
      return {
        for (final entry in value.entries)
          '${entry.key}': _jsonSafe(entry.value),
      };
    }
    if (value is Iterable) return value.map(_jsonSafe).toList();
    return value.toString();
  }
}

class UpiParsedResponse {
  const UpiParsedResponse({
    required this.status,
    required this.upiReference,
  });

  final UpiPaymentStatus status;
  final String? upiReference;
}

class UpiResponseParser {
  static UpiParsedResponse parse(UpiNativeResult result) {
    final fields = <String, String>{};
    for (final entry in result.extras.entries) {
      fields[entry.key.toLowerCase()] = '${entry.value ?? ''}';
    }
    fields.addAll(_parseFields(result.response ?? ''));

    final rawStatus = fields['status']?.trim().toUpperCase();
    final status = switch (rawStatus) {
      'SUCCESS' => UpiPaymentStatus.success,
      'FAILURE' => UpiPaymentStatus.failed,
      _ => UpiPaymentStatus.pending,
    };
    final reference = fields['txnref'] ??
        fields['approvalrefno'] ??
        fields['txn_id'] ??
        fields['txnid'] ??
        fields['referenceid'] ??
        fields['refid'];
    return UpiParsedResponse(
      status: status,
      upiReference: reference?.trim().isEmpty == true ? null : reference,
    );
  }

  static Map<String, String> _parseFields(String response) {
    final fields = <String, String>{};
    try {
      final decoded = jsonDecode(response);
      if (decoded is Map) {
        for (final entry in decoded.entries) {
          fields['${entry.key}'.toLowerCase()] = '${entry.value ?? ''}';
        }
        return fields;
      }
    } on FormatException {
      // The UPI response is usually a query string, not JSON.
    }
    final query = response.startsWith('?') ? response.substring(1) : response;
    for (final part in query.split('&')) {
      if (part.isEmpty) continue;
      final separator = part.indexOf('=');
      if (separator < 0) continue;
      try {
        final key = Uri.decodeQueryComponent(part.substring(0, separator))
            .toLowerCase();
        final value = Uri.decodeQueryComponent(part.substring(separator + 1));
        fields[key] = value;
      } on FormatException {
        continue;
      }
    }
    return fields;
  }
}

class UpiPaymentAttempt {
  const UpiPaymentAttempt({
    required this.id,
    required this.createdAt,
    required this.rawQr,
    required this.amount,
    required this.categoryId,
    required this.category,
    required this.subcategory,
    required this.amountAppended,
    required this.status,
    this.payeeVpa,
    this.payeeName,
    this.merchantCode,
    this.qrTransactionReference,
    this.upiApp,
    this.resultCode,
    this.rawResponse,
    this.statusSource,
    this.upiReference,
    this.note,
  });

  final String id;
  final DateTime createdAt;
  final String rawQr;
  final String? payeeVpa;
  final String? payeeName;
  final String? merchantCode;
  final String? qrTransactionReference;
  final double amount;
  final String categoryId;
  final String category;
  final String subcategory;
  final bool amountAppended;
  final String? upiApp;
  final int? resultCode;
  final String? rawResponse;
  final UpiPaymentStatus status;
  final UpiStatusSource? statusSource;
  final String? upiReference;
  final String? note;

  UpiPaymentAttempt copyWith({
    UpiPaymentStatus? status,
    UpiStatusSource? statusSource,
    String? upiApp,
    bool clearUpiApp = false,
    String? note,
    bool clearNote = false,
    int? resultCode,
    bool clearResultCode = false,
    String? rawResponse,
    bool clearRawResponse = false,
    String? upiReference,
    bool clearUpiReference = false,
  }) =>
      UpiPaymentAttempt(
        id: id,
        createdAt: createdAt,
        rawQr: rawQr,
        payeeVpa: payeeVpa,
        payeeName: payeeName,
        merchantCode: merchantCode,
        qrTransactionReference: qrTransactionReference,
        amount: amount,
        categoryId: categoryId,
        category: category,
        subcategory: subcategory,
        amountAppended: amountAppended,
        upiApp: clearUpiApp ? null : upiApp ?? this.upiApp,
        resultCode: clearResultCode ? null : resultCode ?? this.resultCode,
        rawResponse: clearRawResponse ? null : rawResponse ?? this.rawResponse,
        status: status ?? this.status,
        statusSource: statusSource ?? this.statusSource,
        upiReference:
            clearUpiReference ? null : upiReference ?? this.upiReference,
        note: clearNote ? null : note ?? this.note,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'created_at': createdAt.toIso8601String(),
        'raw_qr': rawQr,
        'payee_vpa': payeeVpa,
        'payee_name': payeeName,
        'merchant_code': merchantCode,
        'qr_transaction_ref': qrTransactionReference,
        'amount': amount,
        'category_id': categoryId,
        'category': category,
        'subcategory': subcategory,
        'amount_appended': amountAppended ? 1 : 0,
        'upi_app': upiApp,
        'result_code': resultCode,
        'raw_response': rawResponse,
        'status': status.name.toUpperCase(),
        'status_source': statusSource?.name.toUpperCase(),
        'upi_ref': upiReference,
        'note': note,
      };

  factory UpiPaymentAttempt.fromMap(Map<String, Object?> map) =>
      UpiPaymentAttempt(
        id: map['id']! as String,
        createdAt: DateTime.parse(map['created_at']! as String),
        rawQr: map['raw_qr']! as String,
        payeeVpa: map['payee_vpa'] as String?,
        payeeName: map['payee_name'] as String?,
        merchantCode: map['merchant_code'] as String?,
        qrTransactionReference: map['qr_transaction_ref'] as String?,
        amount: (map['amount']! as num).toDouble(),
        categoryId: map['category_id']! as String,
        category: map['category']! as String,
        subcategory: map['subcategory']! as String,
        amountAppended: (map['amount_appended']! as num) != 0,
        upiApp: map['upi_app'] as String?,
        resultCode: map['result_code'] as int?,
        rawResponse: map['raw_response'] as String?,
        status: UpiPaymentStatus.values.firstWhere(
          (value) => value.name.toUpperCase() == map['status'],
          orElse: () => UpiPaymentStatus.pending,
        ),
        statusSource: switch (map['status_source']) {
          'UPIAPP' => UpiStatusSource.upiApp,
          'USER' => UpiStatusSource.user,
          'SYSTEM' => UpiStatusSource.system,
          _ => null,
        },
        upiReference: map['upi_ref'] as String?,
        note: map['note'] as String?,
      );
}
