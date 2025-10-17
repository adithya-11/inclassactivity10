// lib/main.dart
import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:path_provider/path_provider.dart';

// Desktop FFI package
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize sqflite FFI on desktop platforms BEFORE using openDatabase.
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    // Initialize ffi implementation
    sqfliteFfiInit();
    // Use the ffi database factory (global for openDatabase)
    databaseFactory = databaseFactoryFfi;
  }

  // If NOT web, initialize DB (sqflite is not supported on the web).
  if (!kIsWeb) {
    await DatabaseHelper.instance.init();
  }

  runApp(MyApp(isWeb: kIsWeb));
}

class MyApp extends StatelessWidget {
  final bool isWeb;
  MyApp({required this.isWeb});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SQLite Demo',
      theme: ThemeData(primarySwatch: Colors.indigo),
      home: isWeb ? UnsupportedWebPage() : DatabaseHomePage(),
    );
  }
}

class UnsupportedWebPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Platform not supported (web)')),
      body: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 72, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'sqflite is not supported on the web.\n\n'
              'Run on a supported platform instead:\n'
              '- Android emulator/device\n'
              '- Windows / macOS / Linux desktop\n\n'
              'Examples:\n'
              '  flutter run -d windows\n'
              '  flutter run -d <android-device-id>',
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 20),
            ElevatedButton.icon(
              icon: Icon(Icons.help_outline),
              label: Text('Show run command'),
              onPressed: () {
                final snack = 'Run on Windows: flutter run -d windows\n'
                    'Run on Android emulator: flutter devices (then flutter run -d <id>)';
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(snack)));
              },
            ),
          ]),
        ),
      ),
    );
  }
}

/// ---------- DatabaseHelper ----------
class DatabaseHelper {
  DatabaseHelper._privateConstructor();
  static final DatabaseHelper instance = DatabaseHelper._privateConstructor();

  static const _databaseName = "MyDatabase.db";
  static const _databaseVersion = 1;

  static const table = 'my_table';
  static const columnId = '_id';
  static const columnName = 'name';
  static const columnAge = 'age';
  static const columnImagePath = 'image_path';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    await init();
    return _db!;
  }

  Future<void> init() async {
    if (_db != null) return;
    Directory documentsDirectory = await getApplicationDocumentsDirectory();
    String path = p.join(documentsDirectory.path, _databaseName);
    _db = await openDatabase(
      path,
      version: _databaseVersion,
      onCreate: _onCreate,
    );
  }

  FutureOr<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $table (
        $columnId INTEGER PRIMARY KEY AUTOINCREMENT,
        $columnName TEXT NOT NULL,
        $columnAge INTEGER NOT NULL,
        $columnImagePath TEXT
      )
    ''');
  }

  Future<int> insert(Map<String, dynamic> row) async {
    final db = await database;
    return await db.insert(table, row);
  }

  Future<List<Map<String, dynamic>>> queryAllRows() async {
    final db = await database;
    return await db.query(table, orderBy: '$columnId DESC');
  }

  Future<int> update(int id, Map<String, dynamic> row) async {
    final db = await database;
    return await db.update(table, row, where: '$columnId = ?', whereArgs: [id]);
  }

  Future<int> delete(int id) async {
    final db = await database;
    return await db.delete(table, where: '$columnId = ?', whereArgs: [id]);
  }

  Future<void> close() async {
    final db = _db;
    if (db != null) {
      await db.close();
      _db = null;
    }
  }
}

/// ---------- UI ----------
class DatabaseHomePage extends StatefulWidget {
  @override
  _DatabaseHomePageState createState() => _DatabaseHomePageState();
}

class _DatabaseHomePageState extends State<DatabaseHomePage> {
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _imagePathController = TextEditingController();

  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  int? _selectedId;

  @override
  void initState() {
    super.initState();
    _refreshList();
  }

  Future<void> _refreshList() async {
    setState(() => _loading = true);
    final rows = await DatabaseHelper.instance.queryAllRows();
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _clearForm() {
    _nameController.clear();
    _ageController.clear();
    _imagePathController.clear();
    _selectedId = null;
  }

  Future<void> _addRow() async {
    final name = _nameController.text.trim();
    final age = int.tryParse(_ageController.text.trim());
    final imagePath = _imagePathController.text.trim().isEmpty ? null : _imagePathController.text.trim();

    if (name.isEmpty || age == null) {
      _showSnack('Please provide a valid name and age.');
      return;
    }

    await DatabaseHelper.instance.insert({
      DatabaseHelper.columnName: name,
      DatabaseHelper.columnAge: age,
      DatabaseHelper.columnImagePath: imagePath,
    });

    _clearForm();
    await _refreshList();
  }

  Future<void> _updateRow() async {
    if (_selectedId == null) {
      _showSnack('Tap an item to select it for update.');
      return;
    }
    final name = _nameController.text.trim();
    final age = int.tryParse(_ageController.text.trim());
    final imagePath = _imagePathController.text.trim().isEmpty ? null : _imagePathController.text.trim();

    if (name.isEmpty || age == null) {
      _showSnack('Please provide a valid name and age.');
      return;
    }

    await DatabaseHelper.instance.update(_selectedId!, {
      DatabaseHelper.columnName: name,
      DatabaseHelper.columnAge: age,
      DatabaseHelper.columnImagePath: imagePath,
    });

    _clearForm();
    await _refreshList();
  }

  Future<void> _deleteRow(int id) async {
    await DatabaseHelper.instance.delete(id);
    if (_selectedId == id) _clearForm();
    await _refreshList();
  }

  void _onSelectRow(Map<String, dynamic> row) {
    setState(() {
      _selectedId = row[DatabaseHelper.columnId] as int?;
      _nameController.text = row[DatabaseHelper.columnName] ?? '';
      _ageController.text = (row[DatabaseHelper.columnAge]?.toString()) ?? '';
      _imagePathController.text = row[DatabaseHelper.columnImagePath] ?? '';
    });
  }

  void _confirmDelete(int id) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete record?'),
        content: Text('Are you sure you want to delete this record?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel')),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _deleteRow(id);
            },
            child: Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return Container(
      padding: EdgeInsets.all(12),
      margin: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Column(
        children: [
          TextField(
            controller: _nameController,
            decoration: InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
          ),
          SizedBox(height: 8),
          TextField(
            controller: _ageController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'Age', border: OutlineInputBorder()),
          ),
          SizedBox(height: 8),
          TextField(
            controller: _imagePathController,
            decoration: InputDecoration(
              labelText: 'Image file path (optional)',
              border: OutlineInputBorder(),
              hintText: '/storage/emulated/0/Download/pic.jpg',
            ),
          ),
          SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  icon: Icon(Icons.add),
                  label: Text('Add'),
                  onPressed: _addRow,
                ),
              ),
              SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  icon: Icon(Icons.update),
                  label: Text('Update'),
                  onPressed: _updateRow,
                ),
              ),
              SizedBox(width: 8),
              ElevatedButton(
                onPressed: () {
                  _clearForm();
                  _refreshList();
                },
                child: Icon(Icons.refresh),
                style: ElevatedButton.styleFrom(shape: CircleBorder(), padding: EdgeInsets.all(12)),
              )
            ],
          )
        ],
      ),
    );
  }

  Widget _buildListTile(Map<String, dynamic> row) {
    final id = row[DatabaseHelper.columnId] as int;
    final name = row[DatabaseHelper.columnName] ?? '';
    final age = row[DatabaseHelper.columnAge]?.toString() ?? '';
    final imagePath = row[DatabaseHelper.columnImagePath] as String?;

    final leading = (imagePath != null && imagePath.isNotEmpty && File(imagePath).existsSync())
        ? ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.file(File(imagePath), width: 56, height: 56, fit: BoxFit.cover),
          )
        : CircleAvatar(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?'));

    return Card(
      margin: EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: ListTile(
        contentPadding: EdgeInsets.all(12),
        leading: leading,
        title: Text(name, style: TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('Age: $age'),
        trailing: IconButton(
          icon: Icon(Icons.delete, color: Colors.red.shade400),
          onPressed: () => _confirmDelete(id),
        ),
        onTap: () => _onSelectRow(row),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final listArea = _loading
        ? Center(child: CircularProgressIndicator())
        : _rows.isEmpty
            ? Center(child: Text('No records. Add one!'))
            : ListView.builder(
                itemCount: _rows.length,
                itemBuilder: (_, i) => _buildListTile(_rows[i]),
              );

    return Scaffold(
      appBar: AppBar(title: Text('Local SQLite Demo')),
      body: Column(children: [_buildForm(), SizedBox(height: 6), Expanded(child: Container(margin: EdgeInsets.symmetric(horizontal: 8), child: listArea))]),
      floatingActionButton: FloatingActionButton(onPressed: _refreshList, tooltip: 'Refresh', child: Icon(Icons.sync)),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _imagePathController.dispose();
    super.dispose();
  }
}
