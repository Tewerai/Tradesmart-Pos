import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;
import 'update_stock_page.dart';

// Import your pages
import 'addstock.dart';
import 'guards.dart';
import 'online/online.dart';
import 'online/zimra-backoffice.dart';
import 'settings.dart';
import '../history.dart';
import 'cashup.dart';
import 'expensepage.dart';
import 'products.dart';
import 'sell_page.dart';
import 'storeinfo.dart';
import 'testprinter.dart';
import 'customers.dart';
import 'invoice.dart';
import '../fiscal_day_page.dart';
import 'login.dart';
import 'analytics_page.dart';
import 'debtors_page.dart';

// ---------------------------------------------------------------------------
// Models (unchanged)
// ---------------------------------------------------------------------------
class Order {
  final List<Product> products;
  final double total;
  final DateTime timestamp;
  String? cashierName;
  bool isRefunded;
  double refundAmount;
  final String orderNumber;

  Order({
    required this.products,
    required this.total,
    required this.timestamp,
    this.cashierName,
    this.isRefunded = false,
    this.refundAmount = 0.0,
    required this.orderNumber,
  });

  Map<String, dynamic> toJson() => {
        'products': products.map((p) => p.toJson()).toList(),
        'total': total,
        'timestamp': timestamp.toIso8601String(),
        'cashierName': cashierName,
        'isRefunded': isRefunded,
        'refundAmount': refundAmount,
        'orderNumber': orderNumber,
      };

  factory Order.fromJson(Map<String, dynamic> json) => Order(
        products: List<Product>.from(
            json["products"].map((x) => Product.fromJson(x))),
        total: json["total"].toDouble(),
        timestamp: DateTime.parse(json["timestamp"]),
        cashierName: json['cashierName'],
        isRefunded: json['isRefunded'] ?? false,
        refundAmount: json['refundAmount'] ?? 0.0,
        orderNumber: json['orderNumber'],
      );
}

class Product {
  final String name;
  final String code;
  final double price;
  final double quantity;

  Product({
    required this.name,
    required this.code,
    required this.price,
    required this.quantity,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'code': code,
        'price': price,
        'quantity': quantity,
      };

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      name: json['name'],
      code: json['code'],
      price: json['price'].toDouble(),
      quantity: json['quantity'].toDouble(),
    );
  }
}

// ---------------------------------------------------------------------------
// Design tokens
// ---------------------------------------------------------------------------
class _Palette {
  static const ink = Color(0xFF0B2A24); // deep green-black, hero background
  static const inkSoft = Color(0xFF145244);
  static const mint = Color(0xFF7CF0C0); // accent on dark
  static const sales = Color(0xFF0E9F6E);
  static const stock = Color(0xFFE08A1E);
  static const money = Color(0xFF2F6FED);
  static const business = Color(0xFF7A5AF8);
  static const device = Color(0xFF5B6B7A);
  static const danger = Color(0xFFD64545);

  static const lightBg = Color(0xFFF4F6F5);
  static const darkBg = Color(0xFF0E1412);
}

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  ThemeData _theme(Brightness b) {
    final dark = b == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: _Palette.sales,
      brightness: b,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? _Palette.darkBg : _Palette.lightBg,
      splashFactory: InkSparkle.splashFactory,
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _getThemePreference(),
      builder: (context, snapshot) {
        final isDarkMode = snapshot.data ?? false;
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _theme(isDarkMode ? Brightness.dark : Brightness.light),
          home: HomePage(),
        );
      },
    );
  }

  Future<bool> _getThemePreference() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('isDarkMode') ?? false;
  }
}

// ---------------------------------------------------------------------------
// Navigation model: one source of truth for the grid AND the drawer
// ---------------------------------------------------------------------------
class _Action {
  final IconData icon;
  final String label;
  final Widget Function() page;
  const _Action(this.icon, this.label, this.page);
}

class _Section {
  final String title;
  final Color color;
  final List<_Action> actions;
  const _Section(this.title, this.color, this.actions);
}

// ---------------------------------------------------------------------------
// Home page
// ---------------------------------------------------------------------------
class HomePage extends StatefulWidget {
  @override
  _HomePageState createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static bool _permissionSettingsDialogShown = false;
  static bool _permissionSnackShown = false;

  int totalOrders = 0;
  double totalRevenue = 0.0;
  String shopname = '';
  String shopId = '';
  String password = '';
  bool isLoading = false;
  bool useHamburgerDisplay = false;
  String currencySymbol = '\$';
  bool zimraEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadCurrencySymbol();
    _loadOrders();
    _checkHamburgerSetting();
    _loadZimraStatus();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestAllPermissions();
    });
  }

  // ----------------------------- Permissions -------------------------------
  Future<void> _requestAllPermissions() async {
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;

    final permissions = <Permission>[
      Permission.microphone,
      Permission.camera,
      Permission.notification,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ];

    Map<Permission, PermissionStatus> statuses;
    try {
      statuses = await permissions.request();
    } catch (e) {
      debugPrint('Permission request failed: $e');
      return;
    }

    if (!mounted) return;

    final permanentlyDenied = <String>[];
    final denied = <String>[];

    statuses.forEach((permission, status) {
      if (status.isGranted || status.isLimited) return;
      final label = _permissionLabel(permission);
      if (status.isPermanentlyDenied) {
        permanentlyDenied.add(label);
      } else if (status.isDenied) {
        denied.add(label);
      }
    });

    if (permanentlyDenied.isNotEmpty && !_permissionSettingsDialogShown) {
      _permissionSettingsDialogShown = true;
      final open = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.lock_outline_rounded, size: 32),
          title: const Text('Allow access in Settings'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'These permissions were turned off permanently. '
                'Turn them on so the app works fully:',
              ),
              const SizedBox(height: 12),
              ...permanentlyDenied.map((p) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 6, right: 10),
                          child: Icon(Icons.circle, size: 6),
                        ),
                        Expanded(child: Text(p)),
                      ],
                    ),
                  )),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Later'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Open Settings'),
            ),
          ],
        ),
      );
      if (open == true) {
        await openAppSettings();
      }
    } else if (denied.isNotEmpty && !_permissionSnackShown) {
      _permissionSnackShown = true;
      _snack(
        'Some permissions were denied. '
        'Voice, receipt scanning, and printer features may not work.',
        error: true,
      );
    }
  }

  String _permissionLabel(Permission p) {
    if (p == Permission.microphone) return 'Microphone (voice commands)';
    if (p == Permission.camera) return 'Camera (receipt scanning)';
    if (p == Permission.notification) return 'Notifications';
    if (p == Permission.bluetoothScan) return 'Bluetooth scan (printers)';
    if (p == Permission.bluetoothConnect) {
      return 'Bluetooth connect (printers)';
    }
    if (p == Permission.locationWhenInUse) {
      return 'Location (Bluetooth helper on older Android)';
    }
    return p.toString().split('.').last;
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? _Palette.danger : null,
      duration: const Duration(seconds: 4),
    ));
  }

  // ----------------------------- Data loading ------------------------------
  Future<void> _loadCurrencySymbol() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      currencySymbol = prefs.getString('currencySymbol') ?? '\$';
    });
  }

  Future<void> _checkHamburgerSetting() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      useHamburgerDisplay = prefs.getBool('useHamburgerDisplay') ?? false;
    });
  }

  Future<void> _loadZimraStatus() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      zimraEnabled = prefs.getBool('zimraEnabled') ?? false;
    });
    debugPrint('ZIMRA Enabled: $zimraEnabled');
  }

  Future<void> _loadOrders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> ordersJson = prefs.getStringList('orders') ?? [];
      shopname = prefs.getString('fullname') ?? '';
      shopId = prefs.getString('username') ?? '';
      password = prefs.getString('password') ?? '';

      bool hideTotal = prefs.getBool('hideTotalOnHomepage') ?? false;

      List<Order> loadedOrders =
          ordersJson.map((str) => Order.fromJson(json.decode(str))).toList();

      if (!mounted) return;
      setState(() {
        totalOrders = loadedOrders.length;
        totalRevenue = hideTotal
            ? -1
            : loadedOrders.fold(0.0, (sum, order) => sum + order.total);
      });
    } catch (e) {
      _snack('Could not load orders: $e', error: true);
    }
  }

  Future<void> _refreshData() async {
    await _loadOrders();
    if (!mounted) return;
    setState(() => isLoading = true);

    var connectivityResult = await Connectivity().checkConnectivity();
    if (connectivityResult != ConnectivityResult.none) {
      try {
        var response = await http.post(
          Uri.parse('https://blueichor.org/log2.php'),
          body: {'username': shopId, 'password': password},
        );

        if (response.statusCode == 200) {
          var jsondata = json.decode(response.body);
          if (jsondata["success"]) {
            final prefs = await SharedPreferences.getInstance();
            prefs.setString('categories', json.encode(jsondata['categories']));
            prefs.setString('products', json.encode(jsondata["products"]));
            prefs.setString('prices', json.encode(jsondata["prices"]));
            prefs.setString('codes', json.encode(jsondata["codes"]));
            prefs.setString('measure', json.encode(jsondata["measure"]));
            prefs.setString('quantities', json.encode(jsondata["quantities"]));

            if (jsondata['zimra_enabled'] != null) {
              int zimraEnabledInt = jsondata['zimra_enabled'];
              prefs.setInt('zimra_enabled', zimraEnabledInt);
              prefs.setBool('zimraEnabled', zimraEnabledInt == 1);
              if (mounted) {
                setState(() => zimraEnabled = zimraEnabledInt == 1);
              }
            }
          }
        }
      } catch (e) {
        _snack('Could not refresh. Check your internet connection.',
            error: true);
      }
    } else {
      _snack('No internet connection');
    }

    if (!mounted) return;
    setState(() => isLoading = false);
  }

  Future<void> _logout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.logout_rounded, color: _Palette.danger),
        title: const Text('Log out?'),
        content: const Text(
            'You will need to sign in again to use this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _Palette.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );

    if (shouldLogout != true) return;

    final prefs = await SharedPreferences.getInstance();

    const keysToClear = [
      'username',
      'password',
      'fullname',
      'shopName',
      'address',
      'tel',
      'products',
      'prices',
      'measure',
      'codes',
      'quantities',
      'categories',
      'zimra_enabled',
      'zimraEnabled',
      'zimra_status',
      'zimra_device_id',
      'zimra_fiscal_day_status',
    ];
    for (final key in keysToClear) {
      await prefs.remove(key);
    }

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => LoginPage()),
      (route) => false,
    );
  }

  // ----------------------------- Navigation --------------------------------
  void _open(Widget Function() page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page()));
  }

  List<_Section> get _sections => [
        _Section('Sales', _Palette.sales, [
          _Action(Icons.receipt_long_rounded, 'Invoice', () => InvoicePage1()),
          _Action(Icons.groups_rounded, 'Customers',
              () => const CustomerListPage()),
          _Action(Icons.account_balance_rounded, 'Debtors',
              () => const DebtorsPage()),
          _Action(Icons.cloud_upload_rounded, 'Upload sales',
              () => ViewHistoryPage()),
        ]),
        _Section('Stock', _Palette.stock, [
          _Action(Icons.category_rounded, 'Products', () => ProductListPage()),
          _Action(Icons.add_box_rounded, 'Add stock', () => AddStockPage()),
          _Action(Icons.edit_note_rounded, 'Update stock',
              () => const UpdateStockPage()),
        ]),
        _Section('Money', _Palette.money, [
          _Action(Icons.insights_rounded, 'Analytics',
              () => const AnalyticsPage()),
          _Action(Icons.payments_rounded, 'Expenses', () => ExpensePage()),
          _Action(Icons.savings_rounded, 'Cash up', () => CashoutPage()),
        ]),
        _Section('Business', _Palette.business, [
          _Action(Icons.dashboard_customize_rounded, 'Back office',
              () => MyOnlineApp()),
          _Action(Icons.storefront_rounded, 'Store info',
              () => StoreInfoPage()),
          if (zimraEnabled)
            _Action(Icons.event_available_rounded, 'Fiscal day',
                () => const FiscalDayPage()),
          _Action(Icons.shield_rounded, 'Guards', () => GuardApp()),
        ]),
        _Section('Device', _Palette.device, [
          _Action(Icons.print_rounded, 'Printer', () => PrinterPage()),
          _Action(Icons.settings_rounded, 'Settings', () => SettingsPage()),
        ]),
      ];

  // ------------------------------- Build -----------------------------------
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      drawer: useHamburgerDisplay ? _buildDrawer(cs) : null,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeader(cs),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: isLoading ? 3 : 0,
              child: isLoading
                  ? const LinearProgressIndicator(minHeight: 3)
                  : null,
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refreshData,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    _buildHeroCard(),
                    const SizedBox(height: 14),
                    _buildSellButton(),
                    const SizedBox(height: 8),
                    if (useHamburgerDisplay)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Column(
                          children: [
                            Icon(Icons.menu_rounded,
                                size: 28, color: cs.onSurfaceVariant),
                            const SizedBox(height: 10),
                            Text(
                              'Open the menu to see everything else',
                              style: TextStyle(
                                  fontSize: 15, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      for (final s in _sections) _buildSection(s, cs),
                      const SizedBox(height: 20),
                      _buildLogoutRow(cs),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------- Header ----------------------------------
  Widget _buildHeader(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Row(
        children: [
          if (useHamburgerDisplay)
            Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Menu',
                icon: const Icon(Icons.menu_rounded),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            )
          else
            const SizedBox(width: 12),
          Expanded(
            child: Text(
              shopname.isEmpty ? 'Your shop' : shopname,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Sync data',
            onPressed: isLoading ? null : _refreshData,
            icon: const Icon(Icons.sync_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  // ------------------------------ Hero card --------------------------------
  Widget _buildHeroCard() {
    final hidden = totalRevenue == -1;

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_Palette.ink, _Palette.inkSoft],
        ),
        boxShadow: [
          BoxShadow(
            color: _Palette.ink.withAlpha(70),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total revenue',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Colors.white.withAlpha(170),
            ),
          ),
          const SizedBox(height: 6),
          if (hidden)
            const Text(
              '••••••',
              style: TextStyle(
                fontSize: 40,
                height: 1.1,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 2,
              ),
            )
          else
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: totalRevenue),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '$currencySymbol${value.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 42,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -1.2,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              _pill(Icons.shopping_bag_rounded,
                  '$totalOrders ${totalOrders == 1 ? 'order' : 'orders'}'),
              if (zimraEnabled)
                _pill(Icons.verified_rounded, 'ZIMRA connected',
                    accent: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(IconData icon, String text, {bool accent = false}) {
    final fg = accent ? _Palette.mint : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(accent ? 22 : 28),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }

  // ----------------------------- Sell button -------------------------------
  Widget _buildSellButton() {
    return SizedBox(
      height: 64,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: _Palette.sales,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20)),
          textStyle: const TextStyle(
              fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.2),
        ),
        onPressed: () => _open(() => SellPage1()),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.point_of_sale_rounded, size: 26),
            SizedBox(width: 12),
            Text('New sale'),
          ],
        ),
      ),
    );
  }

  // ------------------------------ Sections ---------------------------------
  Widget _buildSection(_Section section, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 12),
            child: Text(
              section.title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: cs.onSurface,
              ),
            ),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.98,
            ),
            itemCount: section.actions.length,
            itemBuilder: (context, i) =>
                _buildTile(section.actions[i], section.color, cs),
          ),
        ],
      ),
    );
  }

  Widget _buildTile(_Action action, Color color, ColorScheme cs) {
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(action.page),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outlineVariant.withAlpha(120)),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withAlpha(34),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(action.icon, size: 23, color: color),
              ),
              Text(
                action.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogoutRow(ColorScheme cs) {
    return Material(
      color: _Palette.danger.withAlpha(20),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _logout,
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.logout_rounded, size: 20, color: _Palette.danger),
              SizedBox(width: 10),
              Text(
                'Log out',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _Palette.danger,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------- Drawer ----------------------------------
  Widget _buildDrawer(ColorScheme cs) {
    return Drawer(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          children: [
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_Palette.ink, _Palette.inkSoft],
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(30),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.storefront_rounded,
                        color: _Palette.mint),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      shopname.isEmpty ? 'Your shop' : shopname,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _drawerItem(Icons.point_of_sale_rounded, 'New sale',
                _Palette.sales, () => SellPage1()),
            for (final s in _sections) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
                child: Text(
                  s.title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
              for (final a in s.actions)
                _drawerItem(a.icon, a.label, s.color, a.page),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),
            ListTile(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
              leading: const Icon(Icons.logout_rounded,
                  color: _Palette.danger),
              title: const Text('Log out',
                  style: TextStyle(
                      color: _Palette.danger, fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(context);
                _logout();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerItem(
      IconData icon, String text, Color color, Widget Function() page) {
    return ListTile(
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withAlpha(34),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, size: 20, color: color),
      ),
      title: Text(text,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      onTap: () {
        Navigator.pop(context);
        _open(page);
      },
    );
  }
}