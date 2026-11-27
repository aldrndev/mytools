import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/payroll_models.dart';

class SalarySlipRepository {
  SalarySlipRepository._();

  static final SalarySlipRepository instance = SalarySlipRepository._();

  static const _dbName = 'mytools_offline.db';
  static const _dbVersion = 1;
  static const _uuid = Uuid();

  Database? _db;

  /// Inject an in-memory `sqflite_common_ffi` database during automated tests.
  void useDatabaseForTesting(Database db) {
    _db = db;
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbDir = await getDatabasesPath();
    final fullPath = p.join(dbDir, _dbName);
    _db = await openDatabase(
      fullPath,
      version: _dbVersion,
      onCreate: configureSchema,
    );
    return _db!;
  }

  static Future<void> configureSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE salary_slips (
        id TEXT PRIMARY KEY,
        company_name TEXT NOT NULL,
        employee_name TEXT NOT NULL,
        employee_id TEXT NOT NULL,
        period_month INTEGER NOT NULL,
        period_year INTEGER NOT NULL,
        template_id TEXT NOT NULL,
        theme TEXT NOT NULL,
        gross_salary INTEGER NOT NULL,
        net_salary INTEGER NOT NULL,
        data_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_salary_slips_period ON salary_slips(period_year DESC, period_month DESC)',
    );
    await db.execute('''
      CREATE TABLE app_defaults (
        key TEXT PRIMARY KEY,
        value_json TEXT NOT NULL
      )
    ''');
  }

  Future<CompanyInfo> loadSavedCompanyDefaults() async {
    final db = await database;
    final rows = await db.query(
      'app_defaults',
      where: 'key = ?',
      whereArgs: ['company_info'],
      limit: 1,
    );
    if (rows.isEmpty) return const CompanyInfo();
    final decoded =
        jsonDecode(rows.first['value_json'] as String) as Map<String, dynamic>;
    return CompanyInfo.fromJson(decoded);
  }

  Future<void> saveCompanyDefaults(CompanyInfo company) async {
    final db = await database;
    await db.insert(
      'app_defaults',
      {
        'key': 'company_info',
        'value_json': jsonEncode(company.toJson()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<SavedSalarySlip>> listSlips({
    String? search,
    int? month,
    int? year,
  }) async {
    final db = await database;
    final whereClauses = <String>[];
    final whereArgs = <Object?>[];

    if (month != null) {
      whereClauses.add('period_month = ?');
      whereArgs.add(month);
    }
    if (year != null) {
      whereClauses.add('period_year = ?');
      whereArgs.add(year);
    }
    final q = search?.trim();
    if (q != null && q.isNotEmpty) {
      final like = '%$q%';
      whereClauses.add(
        '(employee_name LIKE ? OR employee_id LIKE ? OR company_name LIKE ?)',
      );
      whereArgs.addAll([like, like, like]);
    }

    final rows = await db.query(
      'salary_slips',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'created_at DESC',
    );

    return rows.map(_rowToSavedSlip).toList();
  }

  Future<SavedSalarySlip> saveOrUpdateSlip({
    String? existingId,
    required SalarySlipData data,
    required SlipTemplateId templateId,
    String theme = 'default',
  }) async {
    final db = await database;
    final now = DateTime.now().toUtc().toIso8601String();

    if (existingId != null) {
      final existingRows = await db.query(
        'salary_slips',
        where: 'id = ?',
        whereArgs: [existingId],
        limit: 1,
      );
      final createdAt = existingRows.isNotEmpty
          ? existingRows.first['created_at'] as String
          : now;

      final updated = SavedSalarySlip(
        id: existingId,
        companyName: data.company.name,
        employeeName: data.employee.name,
        employeeId: data.employee.employeeId,
        periodMonth: data.period.month,
        periodYear: data.period.year,
        templateId: templateId,
        theme: theme,
        grossSalary: data.grossSalary,
        netSalary: data.netSalary,
        data: data,
        createdAt: createdAt,
        updatedAt: now,
      );

      await db.insert(
        'salary_slips',
        _savedSlipToRow(updated),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return updated;
    }

    final record = SavedSalarySlip(
      id: _uuid.v4(),
      companyName: data.company.name,
      employeeName: data.employee.name,
      employeeId: data.employee.employeeId,
      periodMonth: data.period.month,
      periodYear: data.period.year,
      templateId: templateId,
      theme: theme,
      grossSalary: data.grossSalary,
      netSalary: data.netSalary,
      data: data,
      createdAt: now,
      updatedAt: now,
    );

    await db.insert('salary_slips', _savedSlipToRow(record));
    return record;
  }

  Future<void> deleteSlip(String id) async {
    final db = await database;
    await db.delete('salary_slips', where: 'id = ?', whereArgs: [id]);
  }

  /// Exports JSON backup compatible with `apps/web` (`{ version: 1, exportedAt, records }`).
  Future<String> exportBackupJson() async {
    final slips = await listSlips();
    final payload = {
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'records': slips.map((s) => s.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Imports JSON backup generated by either Mobile or Web.
  Future<int> importBackupJson(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    final List<dynamic> rawList;
    if (decoded is List<dynamic>) {
      rawList = decoded;
    } else if (decoded is Map<String, dynamic> &&
        decoded['records'] is List<dynamic>) {
      rawList = decoded['records'] as List<dynamic>;
    } else {
      throw const FormatException('Struktur file backup JSON tidak valid');
    }

    final db = await database;
    var imported = 0;
    await db.transaction((txn) async {
      for (final item in rawList) {
        if (item is! Map<String, dynamic>) continue;
        final slip = SavedSalarySlip.fromJson(item);
        await txn.insert(
          'salary_slips',
          _savedSlipToRow(slip),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        imported++;
      }
    });
    return imported;
  }

  SavedSalarySlip _rowToSavedSlip(Map<String, Object?> row) {
    final dataMap =
        jsonDecode(row['data_json'] as String) as Map<String, dynamic>;
    return SavedSalarySlip(
      id: row['id'] as String,
      companyName: row['company_name'] as String,
      employeeName: row['employee_name'] as String,
      employeeId: row['employee_id'] as String,
      periodMonth: (row['period_month'] as num).toInt(),
      periodYear: (row['period_year'] as num).toInt(),
      templateId: SlipTemplateId.fromId(row['template_id'] as String),
      theme: row['theme'] as String,
      grossSalary: (row['gross_salary'] as num).round(),
      netSalary: (row['net_salary'] as num).round(),
      data: SalarySlipData.fromJson(dataMap),
      createdAt: row['created_at'] as String,
      updatedAt: row['updated_at'] as String,
    );
  }

  Map<String, Object?> _savedSlipToRow(SavedSalarySlip slip) => {
        'id': slip.id,
        'company_name': slip.companyName,
        'employee_name': slip.employeeName,
        'employee_id': slip.employeeId,
        'period_month': slip.periodMonth,
        'period_year': slip.periodYear,
        'template_id': slip.templateId.id,
        'theme': slip.theme,
        'gross_salary': slip.grossSalary,
        'net_salary': slip.netSalary,
        'data_json': jsonEncode(slip.data.toJson()),
        'created_at': slip.createdAt,
        'updated_at': slip.updatedAt,
      };
}
