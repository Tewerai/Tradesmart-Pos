import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'widgets/credit_model.dart'; // Ensure this points to your updated CreditRecord model
import 'package:http/http.dart' as http; // <--- ADDED THIS LINE

class DebtorsPage extends StatefulWidget {
  const DebtorsPage({Key? key}) : super(key: key);

  @override
  State<DebtorsPage> createState() => _DebtorsPageState();
}

class _DebtorsPageState extends State<DebtorsPage> {
  List<CreditRecord> _allCredits = [];
  List<CreditRecord> _filteredCredits = [];
  String _searchQuery = '';
  bool _isLoading = true;
  String currencySymbol = '\$';

  @override
  void initState() {
    super.initState();
    _loadCredits();
  }

  Future<void> _loadCredits() async {
    setState(() => _isLoading = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      currencySymbol = prefs.getString('currencySymbol') ?? '\$';
      
      final List<String> creditsJson = prefs.getStringList('credits') ?? [];
      final List<CreditRecord> loadedCredits = [];
      
      for (final jsonStr in creditsJson) {
        try {
          final decoded = jsonDecode(jsonStr);
          loadedCredits.add(CreditRecord.fromJson(decoded));
        } catch (e) {
          print('⚠️ Skipping invalid credit record: $e');
        }
      }

      // Sort: Overdue first, then by expected date, then settled at the bottom
      loadedCredits.sort((a, b) {
        if (a.isSettled && !b.isSettled) return 1;
        if (!a.isSettled && b.isSettled) return -1;
        return a.expectedDate.compareTo(b.expectedDate);
      });

      setState(() {
        _allCredits = loadedCredits;
        _filteredCredits = loadedCredits;
        _isLoading = false;
      });
    } catch (e) {
      print('❌ Fatal error loading credits: $e');
      setState(() => _isLoading = false);
    }
  }

  void _filterCredits(String query) {
    setState(() {
      _searchQuery = query;
      if (query.isEmpty) {
        _filteredCredits = _allCredits;
      } else {
        final lowerQuery = query.toLowerCase();
        _filteredCredits = _allCredits.where((credit) {
          return credit.debtorName.toLowerCase().contains(lowerQuery) ||
                 credit.debtorPhone.contains(lowerQuery) ||
                 credit.orderNumber.toLowerCase().contains(lowerQuery);
        }).toList();
      }
    });
  }

  Future<void> _saveCredits() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> creditsJson = _allCredits.map((c) => jsonEncode(c.toJson())).toList();
    await prefs.setStringList('credits', creditsJson);
    _loadCredits(); // Refresh UI
  }

  void _showAddPaymentDialog(CreditRecord credit) {
    final amountController = TextEditingController();
    final notesController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Record Payment', style: TextStyle(fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Debtor: ${credit.debtorName}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('Remaining Balance: $currencySymbol${credit.balance.toStringAsFixed(2)}', 
                       style: TextStyle(color: Colors.red[700], fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Payment Amount',
                      prefixText: currencySymbol,
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) return 'Amount is required';
                      final amount = double.tryParse(value);
                      if (amount == null || amount <= 0) return 'Enter a valid amount';
                      if (amount > credit.balance) return 'Amount exceeds remaining balance';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setDialogState(() => selectedDate = picked);
                      }
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Payment Date',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.calendar_today),
                      ),
                      child: Text(DateFormat('MMM dd, yyyy').format(selectedDate)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: notesController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes (e.g., Cash, Bank Transfer)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (formKey.currentState?.validate() ?? false) {
                  final paymentAmount = double.parse(amountController.text);
                  
                  // 1. Update Local State First (Instant UI feedback)
                  final newAmountPaid = credit.amountPaid + paymentAmount;
                  final isNowSettled = newAmountPaid >= credit.totalAmount;

                  final updatedCredit = CreditRecord(
                    id: credit.id,
                    orderNumber: credit.orderNumber,
                    debtorName: credit.debtorName,
                    debtorPhone: credit.debtorPhone,
                    debtorAddress: credit.debtorAddress,
                    debtorEmail: credit.debtorEmail,
                    totalAmount: credit.totalAmount,
                    amountPaid: newAmountPaid,
                    expectedDate: credit.expectedDate,
                    createdAt: credit.createdAt,
                    isSettled: isNowSettled,
                    paymentHistory: [
                      ...credit.paymentHistory,
                      PaymentRecord(
                        amount: paymentAmount,
                        date: selectedDate,
                        notes: notesController.text.trim(),
                      ),
                    ],
                    notes: credit.notes,
                    cashierName: credit.cashierName,
                    products: credit.products,
                  );

                  final index = _allCredits.indexWhere((c) => c.id == credit.id);
                  if (index != -1) _allCredits[index] = updatedCredit;
                  await _saveCredits();
                  
                  Navigator.pop(context); // Close dialog immediately

                  // 2. Sync to Database in the background
                  _syncPaymentToServer(
                    orderNumber: credit.orderNumber,
                    amount: paymentAmount,
                    date: DateFormat('yyyy-MM-dd').format(selectedDate),
                    notes: notesController.text.trim(),
                  );
                  
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Payment of $currencySymbol${paymentAmount.toStringAsFixed(2)} recorded!'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              },
              child: const Text('Confirm Payment'),
            ),
          ],
        ),
      ),
    );
  }

  // Add this new method to handle the HTTP request
  Future<void> _syncPaymentToServer({
    required String orderNumber,
    required double amount,
    required String date,
    required String notes,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final shopId = prefs.getString('username');
    if (shopId == null) return;

    try {
      final response = await http.post(
        Uri.parse('https://blueichor.org/update_payment.php'), // Update URL if needed
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          'shopid': shopId,
          'order_number': orderNumber,
          'amount': amount,
          'date': date,
          'notes': notes,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] != true) {
          print('Server sync failed: ${data['message']}');
          // Optional: Show a snackbar here to warn the user it didn't sync
        }
      }
    } catch (e) {
      print('Network error syncing payment: $e');
      // It's saved locally, so it will sync next time they open the app or you can add a retry queue
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Debtors & Credits'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadCredits,
            tooltip: 'Refresh List',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: TextField(
                    onChanged: _filterCredits,
                    decoration: InputDecoration(
                      hintText: 'Search by name, phone, or order #...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(icon: const Icon(Icons.clear), onPressed: () => _filterCredits(''))
                          : null,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      filled: true,
                      fillColor: Colors.grey[100],
                    ),
                  ),
                ),
                Expanded(
                  child: _filteredCredits.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.inbox, size: 64, color: Colors.grey[400]),
                              const SizedBox(height: 16),
                              Text(
                                _searchQuery.isEmpty ? 'No credit records found' : 'No matches for "$_searchQuery"',
                                style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _filteredCredits.length,
                          itemBuilder: (context, index) {
                            final credit = _filteredCredits[index];
                            final isOverdue = !credit.isSettled && DateTime.now().isAfter(credit.expectedDate);
                            final progress = credit.totalAmount > 0 ? (credit.amountPaid / credit.totalAmount) : 0.0;

                            return Card(
                              margin: const EdgeInsets.only(bottom: 12),
                              elevation: 2,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _showDebtorDetails(credit),
                                child: Padding(
                                  padding: const EdgeInsets.all(16.0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              credit.debtorName,
                                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: credit.isSettled
                                                  ? Colors.green[100]
                                                  : (isOverdue ? Colors.red[100] : Colors.orange[100]),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              credit.isSettled
                                                  ? 'SETTLED'
                                                  : (isOverdue ? 'OVERDUE' : 'ACTIVE'),
                                              style: TextStyle(
                                                color: credit.isSettled
                                                    ? Colors.green[800]
                                                    : (isOverdue ? Colors.red[800] : Colors.orange[800]),
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text('Phone: ${credit.debtorPhone}', style: TextStyle(color: Colors.grey[700])),
                                      Text('Order: ${credit.orderNumber}', style: TextStyle(color: Colors.grey[600], fontSize: 12)),
                                      const SizedBox(height: 12),
                                      LinearProgressIndicator(
                                        value: progress,
                                        backgroundColor: Colors.grey[300],
                                        valueColor: AlwaysStoppedAnimation<Color>(
                                          credit.isSettled ? Colors.green : Colors.blue,
                                        ),
                                        minHeight: 8,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            'Paid: $currencySymbol${credit.amountPaid.toStringAsFixed(2)}',
                                            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green),
                                          ),
                                          Text(
                                            'Balance: $currencySymbol${credit.balance.toStringAsFixed(2)}',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: credit.isSettled ? Colors.grey : Colors.red[700],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Due: ${DateFormat('MMM dd, yyyy').format(credit.expectedDate)}',
                                        style: TextStyle(fontSize: 12, color: isOverdue ? Colors.red : Colors.grey[600]),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  void _showDebtorDetails(CreditRecord credit) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(credit.debtorName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  ),
                  if (!credit.isSettled)
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _showAddPaymentDialog(credit);
                      },
                      icon: const Icon(Icons.payment, size: 18),
                      label: const Text('Make Payment'),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _detailRow('Total Debt', '$currencySymbol${credit.totalAmount.toStringAsFixed(2)}'),
                    _detailRow('Amount Paid', '$currencySymbol${credit.amountPaid.toStringAsFixed(2)}', color: Colors.green),
                    _detailRow('Remaining Balance', '$currencySymbol${credit.balance.toStringAsFixed(2)}', 
                               color: credit.isSettled ? Colors.grey : Colors.red, isBold: true),
                    _detailRow('Due Date', DateFormat('MMM dd, yyyy').format(credit.expectedDate)),
                    if (credit.notes != null && credit.notes!.isNotEmpty)
                      _detailRow('Notes', credit.notes!),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text('Payment History', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Expanded(
                child: credit.paymentHistory.isEmpty
                    ? Center(child: Text('No payments recorded yet', style: TextStyle(color: Colors.grey[600])))
                    : ListView.builder(
                        controller: scrollController,
                        itemCount: credit.paymentHistory.length,
                        itemBuilder: (context, index) {
                          // Show latest payments first
                          final payment = credit.paymentHistory.reversed.toList()[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Colors.green[100],
                                child: Icon(Icons.arrow_downward, color: Colors.green[700], size: 20),
                              ),
                              title: Text('$currencySymbol${payment.amount.toStringAsFixed(2)}', 
                                         style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(DateFormat('MMM dd, yyyy').format(payment.date)),
                              trailing: payment.notes.isNotEmpty 
                                  ? Text(payment.notes, style: TextStyle(color: Colors.grey[600], fontSize: 12), textAlign: TextAlign.right)
                                  : null,
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, {Color? color, bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Colors.grey[700])),
          Text(value, style: TextStyle(color: color, fontWeight: isBold ? FontWeight.bold : FontWeight.normal)),
        ],
      ),
    );
  }
}