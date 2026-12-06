import 'dart:convert';

class PaymentRecord {
  final double amount;
  final DateTime date;
  final String notes;

  PaymentRecord({required this.amount, required this.date, required this.notes});

  Map<String, dynamic> toJson() => {
        'amount': amount,
        'date': date.toIso8601String(),
        'notes': notes,
      };

  factory PaymentRecord.fromJson(Map<String, dynamic> json) => PaymentRecord(
        amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
        date: json['date'] != null ? DateTime.parse(json['date']) : DateTime.now(),
        notes: json['notes'] ?? '',
      );
}

class CreditRecord {
  final String id;
  final String orderNumber;
  final String debtorName;
  final String debtorPhone;
  final String debtorAddress;
  final String? debtorEmail;
  final double totalAmount;
  final double amountPaid;
  final DateTime expectedDate;
  final DateTime createdAt;
  final bool isSettled;
  final List<PaymentRecord> paymentHistory;
  final String? notes;
  final String? cashierName;
  final List<Map<String, dynamic>> products;

  CreditRecord({
    required this.id,
    required this.orderNumber,
    required this.debtorName,
    required this.debtorPhone,
    required this.debtorAddress,
    this.debtorEmail,
    required this.totalAmount,
    this.amountPaid = 0.0,
    required this.expectedDate,
    required this.createdAt,
    this.isSettled = false,
    this.paymentHistory = const [],
    this.notes,
    this.cashierName,
    this.products = const [],
  });

  double get balance => totalAmount - amountPaid;

  Map<String, dynamic> toJson() => {
        'id': id,
        'orderNumber': orderNumber,
        'debtorName': debtorName,
        'debtorPhone': debtorPhone,
        'debtorAddress': debtorAddress,
        'debtorEmail': debtorEmail,
        'totalAmount': totalAmount,
        'amountPaid': amountPaid,
        'expectedDate': expectedDate.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'isSettled': isSettled,
        'paymentHistory': paymentHistory.map((p) => p.toJson()).toList(),
        'notes': notes,
        'cashierName': cashierName,
        'products': products,
      };

  factory CreditRecord.fromJson(Map<String, dynamic> json) {
    // BACKWARD COMPATIBILITY: Check for 'totalAmount' first, fall back to 'amount'
    final double parsedTotalAmount = (json['totalAmount'] ?? json['amount'] ?? 0.0).toDouble();
    final double parsedAmountPaid = (json['amountPaid'] ?? 0.0).toDouble();

    return CreditRecord(
      id: json['id'] ?? 'unknown_id',
      orderNumber: json['orderNumber'] ?? '',
      debtorName: json['debtorName'] ?? 'Unknown',
      debtorPhone: json['debtorPhone'] ?? '',
      debtorAddress: json['debtorAddress'] ?? '',
      debtorEmail: json['debtorEmail'],
      totalAmount: parsedTotalAmount,
      amountPaid: parsedAmountPaid,
      expectedDate: json['expectedDate'] != null ? DateTime.parse(json['expectedDate']) : DateTime.now(),
      createdAt: json['createdAt'] != null ? DateTime.parse(json['createdAt']) : DateTime.now(),
      isSettled: json['isSettled'] ?? (parsedAmountPaid >= parsedTotalAmount),
      paymentHistory: (json['paymentHistory'] as List<dynamic>?)
              ?.map((p) => PaymentRecord.fromJson(p))
              .toList() ??
          [],
      notes: json['notes'],
      cashierName: json['cashierName'],
      products: (json['products'] as List<dynamic>?)?.cast<Map<String, dynamic>>() ?? [],
    );
  }
}