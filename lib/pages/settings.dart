import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http; // <-- ADDED

class SettingsPage extends StatefulWidget {
  @override
  _SettingsPageState createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String _selectedLanguage = 'English';
  bool _receiveNotifications = true;
  bool _checkForUpdates = true;
  String _selectedDisplayOption = 'Clear Selling';

  bool _printLogo = true;
  bool _printReceiptId = true;
  String _additionalNotes = '';
  String _printPosition = 'below';
  bool _hideTotalOnHomepage = false;
  bool _allowSellOutOfStock = false;
  bool _allowAutomaticUpload = false;

  bool _addPasswordForStock = false;
  bool _addPasswordForStoreInfo = false;
  bool _addPasswordForSettings = false;
  bool _addPasswordForUploadStock = false;
  bool _addPasswordForUpdateStock = false;
  bool _addPasswordForFinance = false;
  bool _fiscalize = false;
  bool _useHamburgerDisplay = false;
  
  String _selectedCurrencySymbol = '';
  final TextEditingController _currencyController = TextEditingController();
  final FocusNode _currencyFocusNode = FocusNode(); // <-- ADDED for manual entry focus

  // --- NEW: Currency API State ---
  Map<String, String> _availableCurrencies = {};
  bool _isLoadingCurrencies = false;
  String _currencyFetchError = '';

  bool _settingsUnlocked = false;
  bool _loadingSettings = true;

  @override
  void initState() {
    super.initState();
    _checkAndLoadSettings();
    _fetchCurrencies(); // <-- Fetch currencies in background on init
  }

  @override
  void dispose() {
    _currencyController.dispose();
    _currencyFocusNode.dispose(); // <-- ADDED
    super.dispose();
  }

  // --- NEW: Fetch free currency list ---
  Future<void> _fetchCurrencies() async {
    if (_availableCurrencies.isNotEmpty) return; // Already loaded
    
    setState(() {
      _isLoadingCurrencies = true;
      _currencyFetchError = '';
    });

    try {
      // Free, no-key, CORS-enabled CDN API returning { "usd": "us dollar", "zar": "south african rand", ... }
      final response = await http.get(
        Uri.parse('https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies.json'),
      );
      
      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        setState(() {
          _availableCurrencies = Map<String, String>.from(data);
          _isLoadingCurrencies = false;
        });
      } else {
        setState(() {
          _currencyFetchError = 'Failed to load currencies';
          _isLoadingCurrencies = false;
        });
      }
    } catch (e) {
      setState(() {
        _currencyFetchError = 'Network error. Use manual entry.';
        _isLoadingCurrencies = false;
      });
    }
  }

  // --- NEW: Searchable Currency Dialog ---
  Future<void> _showCurrencySelector() async {
    String searchQuery = '';

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            // Filter currencies by code or name
            final filtered = _availableCurrencies.entries.where((e) {
              final query = searchQuery.toLowerCase();
              return e.key.toLowerCase().contains(query) || 
                     e.value.toLowerCase().contains(query);
            }).toList();

            return AlertDialog(
              title: const Text('Select Currency'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'Search (e.g., USD, Dollar, Rand)',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (val) => setDialogState(() => searchQuery = val),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: _isLoadingCurrencies
                          ? const Center(child: CircularProgressIndicator())
                          : _currencyFetchError.isNotEmpty
                              ? Center(
                                  child: Text(
                                    _currencyFetchError,
                                    style: const TextStyle(color: Colors.red),
                                    textAlign: TextAlign.center,
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: filtered.length + 1, // +1 for Manual Entry option
                                  itemBuilder: (context, index) {
                                    // First item is always "Manual Entry"
                                    if (index == 0) {
                                      return ListTile(
                                        leading: const Icon(Icons.edit, color: Colors.blue),
                                        title: const Text(
                                          'Manual Entry (Type your own)',
                                          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue),
                                        ),
                                        subtitle: const Text('Use this if your currency is not listed'),
                                        onTap: () {
                                          Navigator.pop(context);
                                          // Focus the text field after dialog closes
                                          Future.delayed(const Duration(milliseconds: 100), () {
                                            _currencyFocusNode.requestFocus();
                                          });
                                        },
                                      );
                                    }

                                    // Subsequent items are filtered currencies
                                    final entry = filtered[index - 1];
                                    return ListTile(
                                      leading: const Icon(Icons.attach_money, color: Colors.grey),
                                      title: Text(entry.value.toUpperCase()),
                                      subtitle: Text(entry.key.toUpperCase()),
                                      onTap: () {
                                        setState(() {
                                          // Save the currency code (e.g., "USD") as the symbol
                                          _selectedCurrencySymbol = entry.key.toUpperCase();
                                          _currencyController.text = entry.key.toUpperCase();
                                        });
                                        _saveSettings();
                                        Navigator.pop(context);
                                      },
                                    );
                                  },
                                ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _checkAndLoadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final requirePassword = prefs.getBool('addPasswordForSettings') ?? false;

    if (!requirePassword) {
      await _loadSettings();
      if (mounted) {
        setState(() {
          _settingsUnlocked = true;
          _loadingSettings = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() => _loadingSettings = false);
    }

    await _showPasswordDialog((isCorrect) {
      if (isCorrect) {
        if (mounted) {
          setState(() => _settingsUnlocked = true);
        }
        _loadSettings();
      } else {
        if (mounted) {
          Navigator.of(context).pop();
        }
      }
    });
  }

  Future<void> _loadSettings() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      _selectedDisplayOption = prefs.getString('ui') ?? _selectedDisplayOption;
      _printLogo = prefs.getBool('printLogo') ?? _printLogo;
      _printReceiptId = prefs.getBool('printReceiptId') ?? _printReceiptId;
      _additionalNotes = prefs.getString('additionalNotes') ?? _additionalNotes;
      _printPosition = prefs.getString('printPosition') ?? _printPosition;
      _addPasswordForStock = prefs.getBool('addPasswordForStock') ?? _addPasswordForStock;
      _addPasswordForStoreInfo = prefs.getBool('addPasswordForStoreInfo') ?? _addPasswordForStoreInfo;
      _addPasswordForSettings = prefs.getBool('addPasswordForSettings') ?? _addPasswordForSettings;
      _addPasswordForUploadStock = prefs.getBool('addPasswordForUploadStock') ?? _addPasswordForUploadStock;
      _addPasswordForUpdateStock = prefs.getBool('addPasswordForUpdateStock') ?? _addPasswordForUpdateStock;
      _addPasswordForFinance = prefs.getBool('addPasswordForFinance') ?? _addPasswordForFinance;
      _fiscalize = prefs.getBool('fiscalize') ?? _fiscalize;
      _useHamburgerDisplay = prefs.getBool('useHamburgerDisplay') ?? false;
      
      _selectedCurrencySymbol = prefs.getString('currencySymbol') ?? '';
      _currencyController.text = _selectedCurrencySymbol;
      
      _hideTotalOnHomepage = prefs.getBool('hideTotalOnHomepage') ?? _hideTotalOnHomepage;
      _allowSellOutOfStock = prefs.getBool('allowSellOutOfStock') ?? _allowSellOutOfStock;
      _allowAutomaticUpload = prefs.getBool('automaticUpload') ?? _allowAutomaticUpload;
    });
  }

  Future<void> _saveSettings() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString('ui', _selectedDisplayOption);
    await prefs.setBool('printLogo', _printLogo);
    await prefs.setBool('printReceiptId', _printReceiptId);
    await prefs.setString('additionalNotes', _additionalNotes);
    await prefs.setString('printPosition', _printPosition);
    await prefs.setBool('addPasswordForStock', _addPasswordForStock);
    await prefs.setBool('addPasswordForStoreInfo', _addPasswordForStoreInfo);
    await prefs.setBool('addPasswordForSettings', _addPasswordForSettings);
    await prefs.setBool('addPasswordForUploadStock', _addPasswordForUploadStock);
    await prefs.setBool('addPasswordForUpdateStock', _addPasswordForUpdateStock);
    await prefs.setBool('addPasswordForFinance', _addPasswordForFinance);
    await prefs.setBool('fiscalize', _fiscalize);
    await prefs.setBool('useHamburgerDisplay', _useHamburgerDisplay);
    
    await prefs.setString('currencySymbol', _currencyController.text);
    
    await prefs.setBool('hideTotalOnHomepage', _hideTotalOnHomepage);
    await prefs.setBool('allowSellOutOfStock', _allowSellOutOfStock);
    await prefs.setBool('automaticUpload', _allowAutomaticUpload);
  }

  Future<void> _showPasswordDialog(Function(bool) onPasswordCorrect) async {
    TextEditingController passwordController = TextEditingController();
    int _passwordAttempts = 0;
    bool passwordMatched = false;

    while (_passwordAttempts < 3 && !passwordMatched) {
      passwordMatched = await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            builder: (BuildContext context) {
              return AlertDialog(
                title: const Text('Enter Password'),
                content: StatefulBuilder(
                  builder: (BuildContext context, StateSetter setState) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(
                          controller: passwordController,
                          obscureText: true,
                          autofocus: true,
                          decoration: const InputDecoration(hintText: 'Password'),
                        ),
                        if (_passwordAttempts > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Text(
                              'Wrong password, ${3 - _passwordAttempts} attempt(s) remaining',
                              style: const TextStyle(color: Colors.red),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                actions: <Widget>[
                  TextButton(
                    child: const Text('Cancel'),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                  TextButton(
                    child: const Text('Submit'),
                    onPressed: () async {
                      SharedPreferences prefs = await SharedPreferences.getInstance();
                      String savedPassword = prefs.getString('password') ?? '';
                      if (passwordController.text == savedPassword) {
                        Navigator.of(context).pop(true);
                      } else {
                        setState(() => _passwordAttempts++);
                        if (_passwordAttempts >= 3) {
                          Navigator.of(context).pop(false);
                        }
                      }
                    },
                  ),
                ],
              );
            },
          ) ??
          false;

      if (passwordMatched == false) {
        break;
      }
    }

    if (passwordMatched) {
      onPasswordCorrect(true);
    } else {
      onPasswordCorrect(false);
    }
  }

  Widget _buildLockedScreen() {
    return Container(
      color: Colors.black87,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lock, color: Colors.white, size: 64),
          SizedBox(height: 16),
          Text(
            'Settings Locked',
            style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 12),
          Text(
            'This area is restricted to the shop owner.\nEnter the manager PIN to continue.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        automaticallyImplyLeading: false,
        actions: [
          if (_settingsUnlocked && _addPasswordForSettings)
            IconButton(
              icon: const Icon(Icons.lock_outline),
              tooltip: 'Lock settings',
              onPressed: () {
                setState(() {
                  _settingsUnlocked = false;
                  _loadingSettings = false;
                });
                _checkAndLoadSettings();
              },
            ),
        ],
      ),
      body: !_settingsUnlocked
          ? _buildLockedScreen()
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 20),
                    const Text('Language', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    DropdownButton<String?>(
                      value: _selectedLanguage,
                      onChanged: (String? newValue) {
                        setState(() => _selectedLanguage = newValue ?? '');
                      },
                      items: const ['English', 'Spanish', 'French', 'German']
                          .map<DropdownMenuItem<String?>>((String value) {
                        return DropdownMenuItem<String?>(value: value, child: Text(value));
                      }).toList(),
                    ),

                    const SizedBox(height: 20),
                    const Text('Notifications', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    CheckboxListTile(
                      title: const Text('Receive Notifications'),
                      value: _receiveNotifications,
                      onChanged: (value) => setState(() => _receiveNotifications = value!),
                    ),

                    const SizedBox(height: 20),
                    const Text('Receipt Customization', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    CheckboxListTile(
                      title: const Text('Print Logo'),
                      value: _printLogo,
                      onChanged: (value) {
                        setState(() { _printLogo = value!; _saveSettings(); });
                      },
                    ),
                    CheckboxListTile(
                      title: const Text('Print Receipt ID'),
                      value: _printReceiptId,
                      onChanged: (value) {
                        setState(() { _printReceiptId = value!; _saveSettings(); });
                      },
                    ),
                    
                    const SizedBox(height: 20),
                    const Text('Additional Notes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    TextFormField(
                      initialValue: _additionalNotes,
                      decoration: const InputDecoration(hintText: 'Enter additional notes here', border: OutlineInputBorder()),
                      onChanged: (value) {
                        setState(() { _additionalNotes = value; _saveSettings(); });
                      },
                    ),
                    
                    const SizedBox(height: 20),
                    const Text('Print Position', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    DropdownButton<String>(
                      value: _printPosition,
                      onChanged: (String? newValue) {
                        setState(() { _printPosition = newValue ?? _printPosition; _saveSettings(); });
                      },
                      items: const ['above', 'below'].map<DropdownMenuItem<String>>((String value) {
                        return DropdownMenuItem<String>(value: value, child: Text(value));
                      }).toList(),
                    ),

                    const SizedBox(height: 20),
                    const Text('Password Management', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    CheckboxListTile(
                      title: const Text('Add Password for Stock'),
                      value: _addPasswordForStock,
                      onChanged: (value) async {
                        if (value != _addPasswordForStock) {
                          await _showPasswordDialog((isCorrect) {
                            if (isCorrect) {
                              setState(() { _addPasswordForStock = !_addPasswordForStock; _saveSettings(); });
                            }
                          });
                        }
                      },
                    ),
                    // ... (Other password checkboxes remain identical, abbreviated for brevity) ...
                    CheckboxListTile(
                      title: const Text('Add Password for Upload Stock'),
                      value: _addPasswordForUploadStock,
                      onChanged: (value) async {
                        if (value != _addPasswordForUploadStock) {
                          await _showPasswordDialog((isCorrect) {
                            if (isCorrect) {
                              setState(() { _addPasswordForUploadStock = !_addPasswordForUploadStock; _saveSettings(); });
                            }
                          });
                        }
                      },
                    ),
                    CheckboxListTile(
                      title: const Text('Add Password for Stock Updating'),
                      value: _addPasswordForUpdateStock,
                      onChanged: (value) async {
                        if (value != _addPasswordForUpdateStock) {
                          await _showPasswordDialog((isCorrect) {
                            if (isCorrect) {
                              setState(() { _addPasswordForUpdateStock = !_addPasswordForUpdateStock; _saveSettings(); });
                            }
                          });
                        }
                      },
                    ),
                    CheckboxListTile(
                      title: const Text('Add Password for Statics'),
                      value: _addPasswordForFinance,
                      onChanged: (value) async {
                        if (value != _addPasswordForFinance) {
                          await _showPasswordDialog((isCorrect) {
                            if (isCorrect) {
                              setState(() { _addPasswordForFinance = !_addPasswordForFinance; _saveSettings(); });
                            }
                          });
                        }
                      },
                    ),
                    CheckboxListTile(
                      title: const Text('Enable Zimra'),
                      value: _fiscalize,
                      onChanged: (value) async {
                        if (value != _fiscalize) {
                          await _showPasswordDialog((isCorrect) {
                            if (isCorrect) {
                              setState(() { _fiscalize = !_fiscalize; _saveSettings(); });
                            }
                          });
                        }
                      },
                    ),
                    CheckboxListTile(
                      title: const Text('Add Password for Settings'),
                      value: _addPasswordForSettings,
                      onChanged: (value) async {
                        if (value != _addPasswordForSettings) {
                          await _showPasswordDialog((isCorrect) {
                            if (isCorrect) {
                              setState(() { _addPasswordForSettings = !_addPasswordForSettings; _saveSettings(); });
                            }
                          });
                        }
                      },
                    ),
                    CheckboxListTile(
                      title: const Text('Add Password for Store Info'),
                      value: _addPasswordForStoreInfo,
                      onChanged: (value) async {
                        if (value != _addPasswordForStoreInfo) {
                          await _showPasswordDialog((isCorrect) {
                            if (isCorrect) {
                              setState(() { _addPasswordForStoreInfo = !_addPasswordForStoreInfo; _saveSettings(); });
                            }
                          });
                        }
                      },
                    ),

                    // ============================================================
                    // NEW: IMPROVED CURRENCY SETTINGS SECTION
                    // ============================================================
                    const SizedBox(height: 20),
                    const Text('Currency Settings', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    
                    // Button to open searchable API list
                    OutlinedButton.icon(
                      icon: const Icon(Icons.search),
                      label: const Text('Search Global Currencies'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        side: const BorderSide(color: Colors.blue),
                      ),
                      onPressed: _showCurrencySelector,
                    ),
                    
                    const SizedBox(height: 12),
                    const Text(
                      'Or enter manually (Symbol or Code):',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 4),
                    
                    // Manual entry field (also updated when API selection is made)
                    TextFormField(
                      controller: _currencyController,
                      focusNode: _currencyFocusNode,
                      decoration: const InputDecoration(
                        hintText: 'e.g., \$, €, R, USD, ZAR',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(Icons.edit, size: 20, color: Colors.grey),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _selectedCurrencySymbol = value;
                          _saveSettings();
                        });
                      },
                    ),

                    // Display Settings Section
                    const SizedBox(height: 20),
                    const Text('Display Settings', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    CheckboxListTile(
                      title: const Text('Use Hamburger Display'),
                      value: _useHamburgerDisplay,
                      onChanged: (value) {
                        setState(() { _useHamburgerDisplay = value!; _saveSettings(); });
                      },
                    ),
                    CheckboxListTile(
                      title: const Text('Hide Total on Homepage'),
                      value: _hideTotalOnHomepage,
                      onChanged: (value) {
                        setState(() { _hideTotalOnHomepage = value!; _saveSettings(); });
                      },
                    ),


                    // Inventory Settings Section
                    const SizedBox(height: 20),
                    const Text('Inventory Settings', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange[200]!),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.warning_amber, color: Colors.orange, size: 20),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Warning: Enabling this may allow negative stock levels',
                              style: TextStyle(fontSize: 12, color: Colors.orange, fontStyle: FontStyle.italic),
                            ),
                          ),
                        ],
                      ),
                    ),
                    CheckboxListTile(
                      title: const Text('Allow Selling Out of Stock Items'),
                      subtitle: const Text(
                        'When enabled, items with zero or negative stock can still be sold',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: _allowSellOutOfStock,
                      onChanged: (value) {
                        setState(() { _allowSellOutOfStock = value!; _saveSettings(); });
                      },
                    ),
                    CheckboxListTile(
                      title: const Text('Automatically Upload Sales'),
                      value: _allowAutomaticUpload,
                      onChanged: (value) {
                        setState(() { _allowAutomaticUpload = value!; _saveSettings(); });
                      },
                    ),

                    // Save Button
                    const SizedBox(height: 30),
                    ElevatedButton(
                      onPressed: () {
                        _saveSettings();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Settings saved successfully'),
                            backgroundColor: Colors.green,
                            duration: Duration(seconds: 2),
                          ),
                        );
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Save Settings', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
    );
  }
}