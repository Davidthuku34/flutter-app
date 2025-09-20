import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart'; // For currency formatting
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:fl_chart/fl_chart.dart';

void main() async {
  // Ensure Flutter is initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Show splash screen while initializing
  runApp(const SplashScreen());

  // Initialize product list from storage
  try {
    await ProductList.init();
    runApp(const InventoryApp());
  } catch (e) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: Colors.red, size: 64),
                const SizedBox(height: 16),
                Text('Error initializing app: $e'),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => main(),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 24),
              Text(
                'Inventory Manager',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text('Loading...'),
            ],
          ),
        ),
      ),
    );
  }
}

class InventoryApp extends StatelessWidget {
  const InventoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Inventory Manager',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: const DashboardScreen(),
    );
  }
}

class Product {
  final String id;
  final String name;
  int stock;
  final double price;
  final String category;

  Product({
    required this.id,
    required this.name,
    required this.stock,
    required this.price,
    required this.category,
  });

  // Convert Product to a Map
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'stock': stock,
      'price': price,
      'category': category,
    };
  }

  // Create a Product from a Map
  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'],
      name: json['name'],
      stock: json['stock'],
      price: (json['price'] is int)
          ? (json['price'] as int).toDouble()
          : json['price'],
      category: json['category'],
    );
  }
}

class ProductList {
  static final _currencyFormat = NumberFormat.currency(
    symbol: 'Ksh ',
    decimalDigits: 2,
  );

  static List<Product> _products = [];
  static const String _storageKey = 'inventory_products';

  static List<Product> get products => _products;

  // Initialize from storage
  static Future<void> init() async {
    await _loadProducts();
  }

  // Load products from shared preferences
  static Future<void> _loadProducts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? productsJson = prefs.getString(_storageKey);

      if (productsJson != null && productsJson.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(productsJson);
        _products = decoded.map((item) => Product.fromJson(item)).toList();
      } else {
        // Default data if no saved data exists
        _products = [
          Product(
            id: '1',
            name: 'iPhone 15',
            stock: 5,
            price: 159999.0,
            category: 'Phones',
          ),
          Product(
            id: '2',
            name: 'Samsung Galaxy S24',
            stock: 2,
            price: 144999.0,
            category: 'Phones',
          ),
          Product(
            id: '3',
            name: 'MacBook Pro',
            stock: 8,
            price: 199999.0,
            category: 'Laptops',
          ),
          Product(
            id: '4',
            name: 'iPad Air',
            stock: 1,
            price: 89999.0,
            category: 'Tablets',
          ),
          Product(
            id: '5',
            name: 'AirPods Pro',
            stock: 15,
            price: 39999.0,
            category: 'Accessories',
          ),
        ];
        await _saveProducts();
      }
    } catch (e) {
      debugPrint('Error loading products: $e');
      // Initialize with empty list if there's an error
      _products = [];
    }
  }

  // Save products to shared preferences
  static Future<void> _saveProducts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String encodedData = jsonEncode(
        _products.map((product) => product.toJson()).toList(),
      );
      await prefs.setString(_storageKey, encodedData);
    } catch (e) {
      debugPrint('Error saving products: $e');
    }
  }

  // Add a new product
  static Future<void> addProduct(Product product) async {
    _products.add(product);
    await _saveProducts();
  }

  // Update an existing product
  static Future<void> updateProduct(Product updatedProduct) async {
    final index = _products.indexWhere((p) => p.id == updatedProduct.id);
    if (index != -1) {
      _products[index] = updatedProduct;
      await _saveProducts();
    }
  }

  // Remove a product
  static Future<void> removeProduct(String productId) async {
    _products.removeWhere((p) => p.id == productId);
    await _saveProducts();
  }

  static String formatPrice(double price) {
    return _currencyFormat.format(price);
  }

  static double get totalValue {
    return _products.fold(
      0,
      (sum, product) => sum + (product.price * product.stock),
    );
  }

  static List<Product> get lowStockItems {
    return _products.where((product) => product.stock <= 2).toList();
  }

  // Export products as CSV and return the saved file path
  static Future<String> exportToCsv() async {
    // Prepare CSV header
    const headers = ['ID', 'Name', 'Stock', 'Price', 'Category'];

    String escape(String value) {
      // Escape quotes by doubling them and wrap in quotes if contains comma/quote/newline
      final needsQuoting = value.contains(',') || value.contains('"') || value.contains('\n');
      final escaped = value.replaceAll('"', '""');
      return needsQuoting ? '"$escaped"' : escaped;
    }

    final rows = <List<String>>[];
    rows.add(headers);
    for (final p in _products) {
      rows.add([
        escape(p.id),
        escape(p.name),
        p.stock.toString(),
        p.price.toStringAsFixed(2),
        escape(p.category),
      ]);
    }

    final csv = rows.map((r) => r.join(',')).join('\n');

    // Choose a directory (Downloads if available, otherwise Documents)
    Directory? baseDir;
    try {
      baseDir = await getDownloadsDirectory();
    } catch (_) {
      // Some platforms may throw; we'll fallback below
    }
    baseDir ??= await getApplicationDocumentsDirectory();

    // Ensure export folder
    final exportDir = Directory('${baseDir.path}${Platform.pathSeparator}InventoryExports');
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }

    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final filePath = '${exportDir.path}${Platform.pathSeparator}inventory_$timestamp.csv';
    final file = File(filePath);
    await file.writeAsString(csv, encoding: const Utf8Codec());
    return filePath;
  }

  // Export products as PDF table and return the saved file path
  static Future<String> exportToPdf() async {
    // Create PDF document
    final doc = pw.Document();

    // Build table data
    final headers = ['ID', 'Name', 'Stock', 'Price', 'Category'];
    final dataRows = _products.map((p) => [
          p.id,
          p.name,
          p.stock.toString(),
          NumberFormat.currency(symbol: 'Ksh ', decimalDigits: 2).format(p.price),
          p.category,
        ]).toList();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Text('Inventory Export', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Text('Generated: ${DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now())}'),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: dataRows,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellAlignment: pw.Alignment.centerLeft,
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            border: null,
            cellPadding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          ),
          pw.SizedBox(height: 16),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Total inventory value: ${NumberFormat.currency(symbol: 'Ksh ', decimalDigits: 2).format(totalValue)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    // Choose directory as with CSV
    Directory? baseDir;
    try {
      baseDir = await getDownloadsDirectory();
    } catch (_) {}
    baseDir ??= await getApplicationDocumentsDirectory();

    final exportDir = Directory('${baseDir.path}${Platform.pathSeparator}InventoryExports');
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }

    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final filePath = '${exportDir.path}${Platform.pathSeparator}inventory_$timestamp.pdf';
    final file = File(filePath);
    await file.writeAsBytes(await doc.save());
    return filePath;
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  final List<Widget> _screens = [
    const InventoryOverview(),
    const ProductListScreen(),
    const LowStockScreen(),
  ];

  final List<String> _appBarTitles = [
    'Dashboard',
    'All Products',
    'Low Stock Alert',
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
    // Close the drawer if it's open
    if (_scaffoldKey.currentState!.isDrawerOpen) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: Text(_appBarTitles[_selectedIndex]),
        leading: IconButton(
          icon: const Icon(Icons.menu),
          onPressed: () => _scaffoldKey.currentState!.openDrawer(),
        ),
      ),
      drawer: _buildDrawer(context),
      body: _screens[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Theme.of(context).primaryColor,
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.inventory_2_outlined),
            label: 'Products',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.warning_amber_rounded),
            label: 'Low Stock',
          ),
        ],
      ),
      floatingActionButton: _selectedIndex == 1
          ? FloatingActionButton(
              onPressed: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const AddProductScreen(),
                  ),
                );
                if (result == true && mounted) {
                  setState(() {});
                }
              },
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  Widget _buildDrawer(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DrawerHeader(
            decoration: BoxDecoration(color: Theme.of(context).primaryColor),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.white,
                  child: Icon(Icons.inventory_2, size: 40, color: Colors.blue),
                ),
                const SizedBox(height: 10),
                Text(
                  'Inventory Manager',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${ProductList.products.length} products',
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          ...ListTile.divideTiles(
            context: context,
            tiles: [
              _buildDrawerItem(
                context,
                icon: Icons.dashboard,
                title: 'Dashboard',
                index: 0,
              ),
              _buildDrawerItem(
                context,
                icon: Icons.inventory_2_outlined,
                title: 'All Products',
                index: 1,
              ),
              _buildDrawerItem(
                context,
                icon: Icons.warning_amber_rounded,
                title: 'Low Stock',
                index: 2,
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: const Text('Add Product'),
                onTap: () async {
                  Navigator.pop(context);
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const AddProductScreen(),
                    ),
                  );
                  if (result == true && mounted) {
                    setState(() {
                      _selectedIndex = 1; // Go to Products tab
                    });
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.update),
                title: const Text('Update Stock'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const StockUpdateScreen(),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.analytics_outlined),
                title: const Text('Reports'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ReportsScreen(),
                    ),
                  );
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.settings),
                title: const Text('Settings'),
                onTap: () {
                  // TODO: Implement settings screen
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Settings screen coming soon!'),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.help_outline),
                title: const Text('Help & Support'),
                onTap: () {
                  // TODO: Implement help & support
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Help & support coming soon!'),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDrawerItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required int index,
  }) {
    final bool isSelected = _selectedIndex == index;
    return ListTile(
      leading: Icon(
        icon,
        color: isSelected ? Theme.of(context).primaryColor : null,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: isSelected ? FontWeight.bold : null,
          color: isSelected ? Theme.of(context).primaryColor : null,
        ),
      ),
      selected: isSelected,
      onTap: () => _onItemTapped(index),
    );
  }
}

class InventoryOverview extends StatelessWidget {
  const InventoryOverview({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Section
            _buildTopSection(context),
            const SizedBox(height: 24),

            // Middle Section
            Text(
              'Quick Actions',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            _buildActionButtons(context),

            const SizedBox(height: 24),
            // Bottom Section with Recent Activities
            _buildRecentActivities(context),
          ],
        ),
      ),
    );
  }

  Widget _buildTopSection(BuildContext context) {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildStatsCard(
                    context,
                    'Total Products',
                    ProductList.products.length.toString(),
                    Icons.inventory,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildStatsCard(
                    context,
                    'Low Stock Items',
                    ProductList.lowStockItems.length.toString(),
                    Icons.warning,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildStatsCard(
              context,
              'Total Value',
              ProductList.formatPrice(ProductList.totalValue),
              Icons.monetization_on,
              color: Colors.green,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      children: [
        _buildActionButton(
          context,
          'Add Product',
          Icons.add_circle_outline,
          Colors.blue,
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const AddProductScreen()),
          ),
        ),
        _buildActionButton(
          context,
          'Update Stock',
          Icons.inventory_2,
          Colors.orange,
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const StockUpdateScreen()),
          ),
        ),
        _buildActionButton(
          context,
          'View Reports',
          Icons.assessment,
          Colors.green,
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const ReportsScreen()),
          ),
        ),
        _buildActionButton(
          context,
          'Export Data',
          Icons.file_download,
          Colors.purple,
          () => _exportData(context),
        ),
      ],
    );
  }

  Widget _buildActionButton(
    BuildContext context,
    String label,
    IconData icon,
    Color color,
    VoidCallback onPressed,
  ) {
    return Material(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 40, color: color),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatsCard(
    BuildContext context,
    String title,
    String value,
    IconData icon, {
    Color color = Colors.blue,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 8),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildRecentActivities(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recent Activities',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            // Add your recent activities list here
            const Text('No recent activities'),
          ],
        ),
      ),
    );
  }

  Future<void> _exportData(BuildContext context) async {
    // Ask user which format to export
    final format = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.table_chart),
                title: const Text('Export as CSV'),
                onTap: () => Navigator.pop(ctx, 'csv'),
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf),
                title: const Text('Export as PDF'),
                onTap: () => Navigator.pop(ctx, 'pdf'),
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Export as Word (.docx)'),
                onTap: () => Navigator.pop(ctx, 'word'),
              ),
            ],
          ),
        );
      },
    );

    if (!context.mounted || format == null) return;

    try {
      String filePath;
      if (format == 'csv') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Exporting to CSV...')),
        );
        filePath = await ProductList.exportToCsv();
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported CSV to:\n$filePath'), duration: const Duration(seconds: 5)),
        );
      } else if (format == 'pdf') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Exporting to PDF...')),
        );
        filePath = await ProductList.exportToPdf();
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exported PDF to:\n$filePath'), duration: const Duration(seconds: 5)),
        );
      } else if (format == 'word') {
        // Stub for Word export
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Word export coming soon')), 
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export failed: $e'), backgroundColor: Colors.red),
      );
    }
  }
}

class ProductListScreen extends StatefulWidget {
  const ProductListScreen({super.key});

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  final GlobalKey<RefreshIndicatorState> _refreshIndicatorKey =
      GlobalKey<RefreshIndicatorState>();

  Future<void> _refreshProducts() async {
    // In a real app, you might fetch fresh data from an API here
    // For now, we'll just rebuild the UI with the current data
    setState(() {});
  }

  Future<void> _deleteProduct(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Product'),
        content: Text('Are you sure you want to delete ${product.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ProductList.removeProduct(product.id);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Product deleted successfully'),
          backgroundColor: Colors.green,
        ),
      );

      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ProductList.products.isEmpty) {
      return const Center(
        child: Text('No products available. Add some products to get started!'),
      );
    }

    return RefreshIndicator(
      key: _refreshIndicatorKey,
      onRefresh: _refreshProducts,
      child: ListView.builder(
        itemCount: ProductList.products.length,
        itemBuilder: (context, index) {
          final product = ProductList.products[index];
          return Dismissible(
            key: Key(product.id),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20.0),
              color: Colors.red,
              child: const Icon(Icons.delete, color: Colors.white),
            ),
            confirmDismiss: (direction) async {
              if (direction == DismissDirection.endToStart) {
                await _deleteProduct(product);
                return false; // We've already handled the deletion
              }
              return false;
            },
            child: Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: ListTile(
                title: Text(
                  product.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(product.category),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          ProductList.formatPrice(product.price),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'Stock: ${product.stock}',
                          style: TextStyle(
                            color: product.stock <= 2 ? Colors.red : null,
                            fontWeight: product.stock <= 2 ? FontWeight.bold : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      tooltip: 'Remove product',
                      icon: const Icon(Icons.close, color: Colors.red),
                      onPressed: () async {
                        await _deleteProduct(product);
                      },
                    ),
                  ],
                ),
                onTap: () {
                  // In a real app, you might navigate to an edit screen
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Selected: ${product.name}'),
                      duration: const Duration(seconds: 1),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class LowStockScreen extends StatefulWidget {
  const LowStockScreen({super.key});

  @override
  State<LowStockScreen> createState() => _LowStockScreenState();
}

class _LowStockScreenState extends State<LowStockScreen> {
  final GlobalKey<RefreshIndicatorState> _refreshIndicatorKey =
      GlobalKey<RefreshIndicatorState>();

  Future<void> _refreshProducts() async {
    // In a real app, you might fetch fresh data from an API here
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final lowStockItems = ProductList.lowStockItems;

    if (lowStockItems.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'No low stock items',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'All products have sufficient stock',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      key: _refreshIndicatorKey,
      onRefresh: _refreshProducts,
      child: ListView.builder(
        itemCount: lowStockItems.length,
        itemBuilder: (context, index) {
          final product = lowStockItems[index];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            elevation: 2,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: CircleAvatar(
                backgroundColor: Colors.red.shade50,
                child: Icon(
                  _getCategoryIcon(product.category),
                  color: Colors.red,
                ),
              ),
              title: Text(
                product.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Category: ${product.category}'),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: product.stock / 3, // Assuming 3 is the threshold
                      backgroundColor: Colors.grey[200],
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Colors.red,
                      ),
                      minHeight: 6,
                    ),
                  ),
                ],
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    ProductList.formatPrice(product.price),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${product.stock} left',
                      style: const TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              onTap: () {
                // Navigate to update stock screen
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const StockUpdateScreen(),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Phones':
        return Icons.phone_android;
      case 'Laptops':
        return Icons.laptop;
      case 'Tablets':
        return Icons.tablet_android;
      case 'Accessories':
        return Icons.headphones;
      default:
        return Icons.category;
    }
  }
}

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _stockController = TextEditingController();
  final _categoryController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (_formKey.currentState!.validate()) {
      final enteredCategory = _categoryController.text.trim();
      final category = enteredCategory.isEmpty ? 'Uncategorized' : enteredCategory;
      final newProduct = Product(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: _nameController.text,
        stock: int.parse(_stockController.text),
        price: double.parse(_priceController.text),
        category: category,
      );

      await ProductList.addProduct(newProduct);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Product added successfully!'),
          backgroundColor: Colors.green,
        ),
      );

      if (!mounted) return;
      Navigator.pop(context, true); // Return true to indicate success
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Product')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Product Name',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a product name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _categoryController,
                decoration: const InputDecoration(
                  labelText: 'Category (optional)',
                  hintText: 'e.g. Vegetables, Electronics, Office Supplies',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _priceController,
                decoration: const InputDecoration(
                  labelText: 'Price (Ksh)',
                  border: OutlineInputBorder(),
                  prefixText: 'Ksh ',
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a price';
                  }
                  if (double.tryParse(value) == null) {
                    return 'Please enter a valid number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _stockController,
                decoration: const InputDecoration(
                  labelText: 'Stock Quantity',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter stock quantity';
                  }
                  if (int.tryParse(value) == null) {
                    return 'Please enter a valid whole number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _submitForm,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: const Text('Add Product'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StockUpdateScreen extends StatefulWidget {
  const StockUpdateScreen({super.key});

  @override
  State<StockUpdateScreen> createState() => _StockUpdateScreenState();
}

class _StockUpdateScreenState extends State<StockUpdateScreen> {
  final _formKey = GlobalKey<FormState>();
  Product? _selectedProduct;
  final _quantityController = TextEditingController();
  bool _isAdding = true;

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  Future<void> _updateStock() async {
    if (_formKey.currentState!.validate() && _selectedProduct != null) {
      // Create an updated product with the new stock value
      final updatedProduct = Product(
        id: _selectedProduct!.id,
        name: _selectedProduct!.name,
        stock: _isAdding
            ? _selectedProduct!.stock + int.parse(_quantityController.text)
            : _selectedProduct!.stock - int.parse(_quantityController.text),
        price: _selectedProduct!.price,
        category: _selectedProduct!.category,
      );

      // Ensure stock doesn't go below 0
      if (updatedProduct.stock < 0) {
        updatedProduct.stock = 0;
      }

      // Update the product in the list and storage
      await ProductList.updateProduct(updatedProduct);

      if (!mounted) return;

      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Stock ${_isAdding ? 'added' : 'removed'} successfully!',
          ),
          backgroundColor: Colors.green,
        ),
      );

      // Reset form
      _quantityController.clear();
      _formKey.currentState!.reset();

      // Update the UI
      setState(() {
        _selectedProduct = updatedProduct;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Update Stock')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Product Dropdown
              DropdownButtonFormField<Product>(
                decoration: const InputDecoration(
                  labelText: 'Select Product',
                  border: OutlineInputBorder(),
                ),
                value: _selectedProduct,
                items: ProductList.products.map((product) {
                  return DropdownMenuItem<Product>(
                    value: product,
                    child: Text(
                      '${product.name} - Stock: ${product.stock}',
                    ),
                  );
                }).toList(),
                onChanged: (Product? newValue) {
                  setState(() {
                    _selectedProduct = newValue;
                  });
                },
                validator: (value) =>
                    value == null ? 'Please select a product' : null,
              ),
              const SizedBox(height: 20),

              // Add/Remove Toggle
              ToggleButtons(
                isSelected: [_isAdding, !_isAdding],
                onPressed: (index) {
                  setState(() {
                    _isAdding = index == 0;
                  });
                },
                children: const [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Icon(Icons.add, color: Colors.green),
                        SizedBox(width: 8),
                        Text('Add Stock'),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        Icon(Icons.remove, color: Colors.red),
                        SizedBox(width: 8),
                        Text('Remove Stock'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Quantity Input
              TextFormField(
                controller: _quantityController,
                decoration: const InputDecoration(
                  labelText: 'Quantity',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter a quantity';
                  }
                  final quantity = int.tryParse(value);
                  if (quantity == null || quantity <= 0) {
                    return 'Please enter a valid positive number';
                  }
                  if (!_isAdding &&
                      _selectedProduct != null &&
                      quantity > _selectedProduct!.stock) {
                    return 'Cannot remove more than available stock';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // Update Button
              ElevatedButton(
                onPressed: _selectedProduct == null ? null : _updateStock,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: _isAdding ? Colors.green : Colors.red,
                ),
                child: Text(
                  _isAdding ? 'Add to Stock' : 'Remove from Stock',
                  style: const TextStyle(fontSize: 16),
                ),
              ),

              // Current Stock Info
              if (_selectedProduct != null) ...[
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        const Text(
                          'Current Stock',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${_selectedProduct!.name}: ${_selectedProduct!.stock} units',
                          style: const TextStyle(fontSize: 18),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  Map<String, double> _getCategoryDistribution() {
    final Map<String, double> categoryValues = {};

    for (var product in ProductList.products) {
      final value = product.price * product.stock;
      categoryValues.update(
        product.category,
        (existing) => existing + value,
        ifAbsent: () => value,
      );
    }

    return categoryValues;
  }

  List<Map<String, dynamic>> _getLowStockProducts() {
    return ProductList.products
        .where((p) => p.stock <= 3)
        .map(
          (p) => {
            'name': p.name,
            'stock': p.stock,
            'price': p.price,
            'value': p.price * p.stock,
            'category': p.category,
          },
        )
        .toList();
  }

  List<Map<String, dynamic>> _getTopValuedProducts() {
    final List<Product> sorted = List<Product>.from(ProductList.products)
      ..sort((a, b) => (b.price * b.stock).compareTo(a.price * a.stock));
    return sorted.take(5).map((p) => {
          'name': p.name,
          'stock': p.stock,
          'price': p.price,
          'value': p.price * p.stock,
          'category': p.category,
        }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final categoryValues = _getCategoryDistribution();
    final lowStockProducts = _getLowStockProducts();
    final topValuedProducts = _getTopValuedProducts();
    final totalValue = ProductList.totalValue;
    final totalItems = ProductList.products.fold(0, (sum, p) => sum + p.stock);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventory Reports'),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: () async {
              // Quick PDF export
              final path = await ProductList.exportToPdf();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Exported PDF to:\n$path')),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSummaryCards(context, totalValue, totalItems, lowStockProducts.length),
            const SizedBox(height: 24),
            _buildCategorySection(context, categoryValues, totalValue),
            const SizedBox(height: 24),
            _buildCategoryCharts(context, categoryValues, totalValue),
            const SizedBox(height: 24),
            _buildProductListSection(
              context,
              'Low Stock Alert (≤ 3 items)',
              lowStockProducts,
              (product) => '${product['stock']} left',
              Colors.orange,
            ),
            const SizedBox(height: 24),
            _buildProductListSection(
              context,
              'Top Valued Products',
              topValuedProducts,
              (product) => '${ProductList.formatPrice(product['value'])}',
              Colors.green,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCards(
    BuildContext context,
    double totalValue,
    int totalItems,
    int lowStockCount,
  ) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: MediaQuery.of(context).size.width > 600 ? 3 : 2,
      childAspectRatio: 1.5,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      children: [
        _buildSummaryCard(
          context,
          'Total Inventory Value',
          ProductList.formatPrice(totalValue),
          Icons.attach_money,
          Colors.green,
        ),
        _buildSummaryCard(
          context,
          'Total Items in Stock',
          totalItems.toString(),
          Icons.inventory,
          Colors.blue,
        ),
        _buildSummaryCard(
          context,
          'Low Stock Items',
          lowStockCount.toString(),
          Icons.warning,
          Colors.orange,
        ),
      ],
    );
  }

  Widget _buildSummaryCard(
    BuildContext context,
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: color),
            const SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategorySection(
    BuildContext context,
    Map<String, double> categoryValues,
    double totalValue,
  ) {
    final entries = categoryValues.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Inventory by Category',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            ...entries.map((entry) {
              final percentage = (entry.value / totalValue * 100)
                  .toStringAsFixed(1);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          entry.key,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${ProductList.formatPrice(entry.value)} ($percentage%)',
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: entry.value / totalValue,
                      backgroundColor: Colors.grey[200],
                      valueColor: AlwaysStoppedAnimation<Color>(
                        _getCategoryColor(entry.key),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }

  Widget _buildProductListSection(
    BuildContext context,
    String title,
    List<Map<String, dynamic>> products,
    String Function(Map<String, dynamic>) trailingText,
    Color color,
  ) {
    if (products.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ...products.map((product) {
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: color.withOpacity(0.2),
                  child: Icon(
                    _getCategoryIcon(product['category']),
                    color: color,
                  ),
                ),
                title: Text(product['name']),
                subtitle: Text(product['category']),
                trailing: Text(
                  trailingText(product),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryCharts(
    BuildContext context,
    Map<String, double> categoryValues,
    double totalValue,
  ) {
    if (categoryValues.isEmpty || totalValue <= 0) {
      return const SizedBox.shrink();
    }

    final entries = categoryValues.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final colors = [
      Colors.blue,
      Colors.green,
      Colors.orange,
      Colors.purple,
      Colors.red,
      Colors.teal,
      Colors.amber,
    ];

    final pieSections = <PieChartSectionData>[];
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      final percent = (e.value / totalValue) * 100;
      pieSections.add(
        PieChartSectionData(
          color: colors[i % colors.length],
          value: e.value,
          title: '${percent.toStringAsFixed(1)}%',
          radius: 48,
          titleStyle: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      );
    }

    final barGroups = <BarChartGroupData>[];
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [
            BarChartRodData(
              toY: e.value,
              color: colors[i % colors.length],
              width: 16,
              borderRadius: BorderRadius.circular(4),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Category Distribution (Pie)', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                SizedBox(
                  height: 220,
                  child: Row(
                    children: [
                      Expanded(
                        child: PieChart(
                          PieChartData(
                            sections: pieSections,
                            sectionsSpace: 2,
                            centerSpaceRadius: 40,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < entries.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: colors[i % colors.length],
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(entries[i].key),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 4,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Category Values (Bar)', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),
                SizedBox(
                  height: 240,
                  child: BarChart(
                    BarChartData(
                      barGroups: barGroups,
                      gridData: FlGridData(show: true, drawVerticalLine: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: true, reservedSize: 40),
                        ),
                        rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (value, meta) {
                              final idx = value.toInt();
                              if (idx >= 0 && idx < entries.length) {
                                return Transform.rotate(
                                  angle: -0.6,
                                  child: Text(
                                    entries[idx].key,
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                );
                              }
                              return const SizedBox.shrink();
                            },
                            reservedSize: 60,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Phones':
        return Colors.blue;
      case 'Laptops':
        return Colors.green;
      case 'Tablets':
        return Colors.orange;
      case 'Accessories':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Phones':
        return Icons.phone_android;
      case 'Laptops':
        return Icons.laptop;
      case 'Tablets':
        return Icons.tablet_android;
      case 'Accessories':
        return Icons.headphones;
      default:
        return Icons.category;
    }
  }
}
