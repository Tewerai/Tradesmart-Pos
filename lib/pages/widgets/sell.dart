class Product {
  final String name;
  final String code;
  final double price;
  final double quantity;
  double? discountAmount; // Add discount per product
  double? discountPercentage; // Add discount percentage per product

  Product({
    required this.name,
    required this.code,
    required this.price,
    required this.quantity,
    this.discountAmount,
    this.discountPercentage,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'code': code,
        'price': price,
        'quantity': quantity,
        'discountAmount': discountAmount,
        'discountPercentage': discountPercentage,
      };

  factory Product.fromJson(Map<String, dynamic> json) => Product(
        name: json['name'],
        code: json['code'],
        price: (json['price'] as num).toDouble(),
        quantity: (json['quantity'] as num).toDouble(),
        discountAmount: json['discountAmount'] != null ? (json['discountAmount'] as num).toDouble() : null,
        discountPercentage: json['discountPercentage'] != null ? (json['discountPercentage'] as num).toDouble() : null,
      );
  
  // Calculate discounted price for this product
  double getDiscountedPrice() {
    if (discountAmount != null) {
      return price - discountAmount!;
    } else if (discountPercentage != null) {
      return price * (1 - discountPercentage! / 100);
    }
    return price;
  }
  
  // Calculate total with discount
  double getTotalWithDiscount() {
    return getDiscountedPrice() * quantity;
  }
}

class Order {
  final String orderNumber;
  final List<Product> products;
  double total;
  final DateTime timestamp;
  final String customerName;
  final String cashierName;
  bool isRefunded;
  double refundAmount;
  Discount? appliedDiscount;
  double? discountAmount;
  double? originalTotal;

  // --- NEW CREDITOR FIELDS ---
  final String paymentMethod;
  final String? debtorName;
  final String? debtorPhone;
  final String? debtorAddress;
  final String? debtorEmail;
  final String? expectedDate;
  final String? notes;

  Order({
    required this.orderNumber,
    required this.products,
    required this.total,
    required this.timestamp,
    required this.customerName,
    required this.cashierName,
    this.isRefunded = false,
    this.refundAmount = 0.0,
    this.appliedDiscount,
    this.discountAmount,
    this.originalTotal,
    this.paymentMethod = 'cash', // Default to cash
    this.debtorName,
    this.debtorPhone,
    this.debtorAddress,
    this.debtorEmail,
    this.expectedDate,
    this.notes,
  });

  Map<String, dynamic> toJson() => {
        'orderNumber': orderNumber,
        'products': products.map((product) => product.toJson()).toList(),
        'total': total,
        'timestamp': timestamp.toIso8601String(),
        'customerName': customerName,
        'cashierName': cashierName,
        'isRefunded': isRefunded,
        'refundAmount': refundAmount,
        'appliedDiscount': appliedDiscount?.toJson(),
        'has_discount': appliedDiscount != null || (products.any((p) => 
            (p.discountAmount != null && p.discountAmount! > 0) || 
            (p.discountPercentage != null && p.discountPercentage! > 0))),
        'discount': _calculateDiscountAmount(),
        'original_total': _calculateOriginalTotal(),
        // --- NEW CREDITOR FIELDS IN JSON ---
        'paymentMethod': paymentMethod,
        'debtorName': debtorName,
        'debtorPhone': debtorPhone,
        'debtorAddress': debtorAddress,
        'debtorEmail': debtorEmail,
        'expectedDate': expectedDate,
        'notes': notes,
      };

  factory Order.fromJson(Map<String, dynamic> json) => Order(
        orderNumber: json['orderNumber'],
        products: List<Product>.from(
            json['products'].map((product) => Product.fromJson(product))),
        total: (json['total'] as num).toDouble(),
        timestamp: DateTime.parse(json['timestamp']),
        customerName: json['customerName'] ?? '',
        cashierName: json['cashierName'] ?? '',
        isRefunded: json['isRefunded'] ?? false,
        refundAmount: json['refundAmount'] != null ? (json['refundAmount'] as num).toDouble() : 0.0,
        appliedDiscount: json['appliedDiscount'] != null 
            ? Discount.fromJson(json['appliedDiscount']) 
            : null,
        discountAmount: json['discount'] != null ? (json['discount'] as num).toDouble() : null,
        originalTotal: json['original_total'] != null ? (json['original_total'] as num).toDouble() : null,
        // --- PARSE NEW CREDITOR FIELDS ---
        paymentMethod: json['paymentMethod'] ?? 'cash',
        debtorName: json['debtorName'],
        debtorPhone: json['debtorPhone'],
        debtorAddress: json['debtorAddress'],
        debtorEmail: json['debtorEmail'],
        expectedDate: json['expectedDate'],
        notes: json['notes'],
      );
  
  double _calculateDiscountAmount() {
    if (appliedDiscount != null) {
      if (appliedDiscount!.type == DiscountType.Percentage) {
        double originalTotal = _calculateOriginalTotal();
        return originalTotal * (appliedDiscount!.value / 100);
      } else {
        return appliedDiscount!.value;
      }
    }
    return 0.0;
  }
  
  double _calculateOriginalTotal() {
    double total = 0;
    for (var product in products) {
      total += product.price * product.quantity;
    }
    return total;
  }
}

/* DISCOUNT PART*/
class Discount {
  final double value;
  final DiscountType type;

  Discount({required this.value, required this.type});

  Map<String, dynamic> toJson() => {
        'value': value,
        'type': type.index, // Store the index of the DiscountType enum
      };

  factory Discount.fromJson(Map<String, dynamic> json) => Discount(
        value: (json['value'] as num).toDouble(),
        type: DiscountType.values[json['type']], // Retrieve enum from index
      );
}

// Define an enum for the discount type
enum DiscountType {
  Percentage,
  Price,
}