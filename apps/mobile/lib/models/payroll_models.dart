import 'package:intl/intl.dart';

enum PtkpStatus {
  tk0('TK/0', 'TK/0 — Tidak Kawin, 0 Tanggungan'),
  tk1('TK/1', 'TK/1 — Tidak Kawin, 1 Tanggungan'),
  tk2('TK/2', 'TK/2 — Tidak Kawin, 2 Tanggungan'),
  tk3('TK/3', 'TK/3 — Tidak Kawin, 3 Tanggungan'),
  k0('K/0', 'K/0 — Kawin, 0 Tanggungan'),
  k1('K/1', 'K/1 — Kawin, 1 Tanggungan'),
  k2('K/2', 'K/2 — Kawin, 2 Tanggungan'),
  k3('K/3', 'K/3 — Kawin, 3 Tanggungan'),
  ki0('K/I/0', 'K/I/0 — Kawin (Penghasilan Digabung), 0 Tanggungan'),
  ki1('K/I/1', 'K/I/1 — Kawin (Penghasilan Digabung), 1 Tanggungan'),
  ki2('K/I/2', 'K/I/2 — Kawin (Penghasilan Digabung), 2 Tanggungan'),
  ki3('K/I/3', 'K/I/3 — Kawin (Penghasilan Digabung), 3 Tanggungan');

  const PtkpStatus(this.code, this.label);
  final String code;
  final String label;

  static PtkpStatus fromCode(String raw) {
    return PtkpStatus.values.firstWhere(
      (e) => e.code == raw,
      orElse: () => PtkpStatus.tk0,
    );
  }
}

enum SlipTemplateId {
  formalStandar('formal_standar', 'Standar Umum', 'Format dua kolom standar HRD'),
  formalCompact('formal_compact', 'Slip Rahasia', 'Format ringkas & padat'),
  formalCorporate('formal_corporate', 'Korporat', 'Format tegas bergaya enterprise');

  const SlipTemplateId(this.id, this.title, this.subtitle);
  final String id;
  final String title;
  final String subtitle;

  static SlipTemplateId fromId(String raw) {
    return SlipTemplateId.values.firstWhere(
      (e) => e.id == raw,
      orElse: () => SlipTemplateId.formalStandar,
    );
  }
}

enum SlipOrientation {
  portrait('portrait', 'Portrait (Tegak)'),
  landscape('landscape', 'Landscape (Mendatar)');

  const SlipOrientation(this.id, this.label);
  final String id;
  final String label;

  static SlipOrientation fromId(String raw) {
    return raw == 'landscape' ? SlipOrientation.landscape : SlipOrientation.portrait;
  }
}

const List<String> kIndonesianMonths = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

final NumberFormat _rupiahFormatter = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
);

String formatRupiah(num value) =>
    _rupiahFormatter.format(value.round()).replaceAll('\u00A0', ' ');

class CustomAmountItem {
  const CustomAmountItem({required this.name, required this.amount});

  final String name;
  final int amount;

  Map<String, dynamic> toJson() => {'name': name, 'amount': amount};

  factory CustomAmountItem.fromJson(Map<String, dynamic> json) {
    return CustomAmountItem(
      name: (json['name'] as String?) ?? '',
      amount: (json['amount'] as num?)?.round() ?? 0,
    );
  }
}

class CompanyInfo {
  const CompanyInfo({
    this.name = '',
    this.address = '',
    this.logoUrl = '',
    this.logoBase64 = '',
  });

  final String name;
  final String address;
  final String logoUrl;
  final String logoBase64;

  CompanyInfo copyWith({
    String? name,
    String? address,
    String? logoUrl,
    String? logoBase64,
  }) {
    return CompanyInfo(
      name: name ?? this.name,
      address: address ?? this.address,
      logoUrl: logoUrl ?? this.logoUrl,
      logoBase64: logoBase64 ?? this.logoBase64,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'address': address,
        'logoUrl': logoUrl,
        'logoBase64': logoBase64,
      };

  factory CompanyInfo.fromJson(Map<String, dynamic> json) {
    return CompanyInfo(
      name: (json['name'] as String?) ?? '',
      address: (json['address'] as String?) ?? '',
      logoUrl: (json['logoUrl'] as String?) ?? '',
      logoBase64: (json['logoBase64'] as String?) ?? '',
    );
  }
}

class EmployeeInfo {
  const EmployeeInfo({
    this.name = '',
    this.employeeId = '',
    this.position = '',
    this.department = '',
    this.joinDate = '',
    this.npwp = '',
    this.ptkpStatus = PtkpStatus.tk0,
    this.bankName = '',
    this.bankAccount = '',
  });

  final String name;
  final String employeeId;
  final String position;
  final String department;
  final String joinDate;
  final String npwp;
  final PtkpStatus ptkpStatus;
  final String bankName;
  final String bankAccount;

  EmployeeInfo copyWith({
    String? name,
    String? employeeId,
    String? position,
    String? department,
    String? joinDate,
    String? npwp,
    PtkpStatus? ptkpStatus,
    String? bankName,
    String? bankAccount,
  }) {
    return EmployeeInfo(
      name: name ?? this.name,
      employeeId: employeeId ?? this.employeeId,
      position: position ?? this.position,
      department: department ?? this.department,
      joinDate: joinDate ?? this.joinDate,
      npwp: npwp ?? this.npwp,
      ptkpStatus: ptkpStatus ?? this.ptkpStatus,
      bankName: bankName ?? this.bankName,
      bankAccount: bankAccount ?? this.bankAccount,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'employeeId': employeeId,
        'position': position,
        'department': department,
        'joinDate': joinDate,
        'npwp': npwp,
        'ptkpStatus': ptkpStatus.code,
        'bankName': bankName,
        'bankAccount': bankAccount,
      };

  factory EmployeeInfo.fromJson(Map<String, dynamic> json) {
    return EmployeeInfo(
      name: (json['name'] as String?) ?? '',
      employeeId: (json['employeeId'] as String?) ?? '',
      position: (json['position'] as String?) ?? '',
      department: (json['department'] as String?) ?? '',
      joinDate: (json['joinDate'] as String?) ?? '',
      npwp: (json['npwp'] as String?) ?? '',
      ptkpStatus: PtkpStatus.fromCode((json['ptkpStatus'] as String?) ?? 'TK/0'),
      bankName: (json['bankName'] as String?) ?? '',
      bankAccount: (json['bankAccount'] as String?) ?? '',
    );
  }
}

class PayrollPeriod {
  const PayrollPeriod({required this.month, required this.year});

  final int month;
  final int year;

  String get formatted => '${kIndonesianMonths[(month - 1).clamp(0, 11)]} $year';

  Map<String, dynamic> toJson() => {'month': month, 'year': year};

  factory PayrollPeriod.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return PayrollPeriod(
      month: (json['month'] as num?)?.toInt() ?? now.month,
      year: (json['year'] as num?)?.toInt() ?? now.year,
    );
  }
}

class Earnings {
  const Earnings({
    this.basicSalary = 0,
    this.positionAllowance = 0,
    this.transportAllowance = 0,
    this.mealAllowance = 0,
    this.housingAllowance = 0,
    this.communicationAllowance = 0,
    this.overtime = 0,
    this.bonus = 0,
    this.thr = 0,
    this.otherEarnings = const [],
  });

  final int basicSalary;
  final int positionAllowance;
  final int transportAllowance;
  final int mealAllowance;
  final int housingAllowance;
  final int communicationAllowance;
  final int overtime;
  final int bonus;
  final int thr;
  final List<CustomAmountItem> otherEarnings;

  Earnings copyWith({
    int? basicSalary,
    int? positionAllowance,
    int? transportAllowance,
    int? mealAllowance,
    int? housingAllowance,
    int? communicationAllowance,
    int? overtime,
    int? bonus,
    int? thr,
    List<CustomAmountItem>? otherEarnings,
  }) {
    return Earnings(
      basicSalary: basicSalary ?? this.basicSalary,
      positionAllowance: positionAllowance ?? this.positionAllowance,
      transportAllowance: transportAllowance ?? this.transportAllowance,
      mealAllowance: mealAllowance ?? this.mealAllowance,
      housingAllowance: housingAllowance ?? this.housingAllowance,
      communicationAllowance:
          communicationAllowance ?? this.communicationAllowance,
      overtime: overtime ?? this.overtime,
      bonus: bonus ?? this.bonus,
      thr: thr ?? this.thr,
      otherEarnings: otherEarnings ?? this.otherEarnings,
    );
  }

  Map<String, dynamic> toJson() => {
        'basicSalary': basicSalary,
        'positionAllowance': positionAllowance,
        'transportAllowance': transportAllowance,
        'mealAllowance': mealAllowance,
        'housingAllowance': housingAllowance,
        'communicationAllowance': communicationAllowance,
        'overtime': overtime,
        'bonus': bonus,
        'thr': thr,
        'otherEarnings': otherEarnings.map((e) => e.toJson()).toList(),
      };

  factory Earnings.fromJson(Map<String, dynamic> json) {
    final rawOthers = (json['otherEarnings'] as List<dynamic>?) ?? const [];
    return Earnings(
      basicSalary: (json['basicSalary'] as num?)?.round() ?? 0,
      positionAllowance: (json['positionAllowance'] as num?)?.round() ?? 0,
      transportAllowance: (json['transportAllowance'] as num?)?.round() ?? 0,
      mealAllowance: (json['mealAllowance'] as num?)?.round() ?? 0,
      housingAllowance: (json['housingAllowance'] as num?)?.round() ?? 0,
      communicationAllowance:
          (json['communicationAllowance'] as num?)?.round() ?? 0,
      overtime: (json['overtime'] as num?)?.round() ?? 0,
      bonus: (json['bonus'] as num?)?.round() ?? 0,
      thr: (json['thr'] as num?)?.round() ?? 0,
      otherEarnings: rawOthers
          .whereType<Map<String, dynamic>>()
          .map(CustomAmountItem.fromJson)
          .toList(),
    );
  }
}

class DeductionsConfig {
  const DeductionsConfig({
    this.jkkRiskLevel = 'LOW',
    this.includeBpjsKesehatan = true,
    this.includeBpjsKetenagakerjaan = true,
    this.customDeductions = const [],
  });

  final String jkkRiskLevel;
  final bool includeBpjsKesehatan;
  final bool includeBpjsKetenagakerjaan;
  final List<CustomAmountItem> customDeductions;

  DeductionsConfig copyWith({
    String? jkkRiskLevel,
    bool? includeBpjsKesehatan,
    bool? includeBpjsKetenagakerjaan,
    List<CustomAmountItem>? customDeductions,
  }) {
    return DeductionsConfig(
      jkkRiskLevel: jkkRiskLevel ?? this.jkkRiskLevel,
      includeBpjsKesehatan: includeBpjsKesehatan ?? this.includeBpjsKesehatan,
      includeBpjsKetenagakerjaan:
          includeBpjsKetenagakerjaan ?? this.includeBpjsKetenagakerjaan,
      customDeductions: customDeductions ?? this.customDeductions,
    );
  }

  Map<String, dynamic> toJson() => {
        'jkkRiskLevel': jkkRiskLevel,
        'includeBpjsKesehatan': includeBpjsKesehatan,
        'includeBpjsKetenagakerjaan': includeBpjsKetenagakerjaan,
        'customDeductions': customDeductions.map((e) => e.toJson()).toList(),
      };

  factory DeductionsConfig.fromJson(Map<String, dynamic> json) {
    final rawCustom = (json['customDeductions'] as List<dynamic>?) ?? const [];
    return DeductionsConfig(
      jkkRiskLevel: (json['jkkRiskLevel'] as String?) ?? 'LOW',
      includeBpjsKesehatan: (json['includeBpjsKesehatan'] as bool?) ?? true,
      includeBpjsKetenagakerjaan:
          (json['includeBpjsKetenagakerjaan'] as bool?) ?? true,
      customDeductions: rawCustom
          .whereType<Map<String, dynamic>>()
          .map(CustomAmountItem.fromJson)
          .toList(),
    );
  }
}

class CalculatedDeductions {
  const CalculatedDeductions({
    required this.pph21,
    required this.bpjsKesehatanEmployee,
    required this.bpjsKesehatanEmployer,
    required this.bpjsJkkEmployer,
    required this.bpjsJkmEmployer,
    required this.bpjsJhtEmployee,
    required this.bpjsJhtEmployer,
    required this.bpjsJpEmployee,
    required this.bpjsJpEmployer,
    required this.customDeductions,
    required this.totalEmployeeDeductions,
    required this.totalEmployerContributions,
  });

  final int pph21;
  final int bpjsKesehatanEmployee;
  final int bpjsKesehatanEmployer;
  final int bpjsJkkEmployer;
  final int bpjsJkmEmployer;
  final int bpjsJhtEmployee;
  final int bpjsJhtEmployer;
  final int bpjsJpEmployee;
  final int bpjsJpEmployer;
  final List<CustomAmountItem> customDeductions;
  final int totalEmployeeDeductions;
  final int totalEmployerContributions;

  Map<String, dynamic> toJson() => {
        'pph21': pph21,
        'bpjsKesehatanEmployee': bpjsKesehatanEmployee,
        'bpjsKesehatanEmployer': bpjsKesehatanEmployer,
        'bpjsJkkEmployer': bpjsJkkEmployer,
        'bpjsJkmEmployer': bpjsJkmEmployer,
        'bpjsJhtEmployee': bpjsJhtEmployee,
        'bpjsJhtEmployer': bpjsJhtEmployer,
        'bpjsJpEmployee': bpjsJpEmployee,
        'bpjsJpEmployer': bpjsJpEmployer,
        'customDeductions': customDeductions.map((e) => e.toJson()).toList(),
        'totalEmployeeDeductions': totalEmployeeDeductions,
        'totalEmployerContributions': totalEmployerContributions,
      };

  factory CalculatedDeductions.fromJson(Map<String, dynamic> json) {
    final rawCustom = (json['customDeductions'] as List<dynamic>?) ?? const [];
    return CalculatedDeductions(
      pph21: (json['pph21'] as num?)?.round() ?? 0,
      bpjsKesehatanEmployee:
          (json['bpjsKesehatanEmployee'] as num?)?.round() ?? 0,
      bpjsKesehatanEmployer:
          (json['bpjsKesehatanEmployer'] as num?)?.round() ?? 0,
      bpjsJkkEmployer: (json['bpjsJkkEmployer'] as num?)?.round() ?? 0,
      bpjsJkmEmployer: (json['bpjsJkmEmployer'] as num?)?.round() ?? 0,
      bpjsJhtEmployee: (json['bpjsJhtEmployee'] as num?)?.round() ?? 0,
      bpjsJhtEmployer: (json['bpjsJhtEmployer'] as num?)?.round() ?? 0,
      bpjsJpEmployee: (json['bpjsJpEmployee'] as num?)?.round() ?? 0,
      bpjsJpEmployer: (json['bpjsJpEmployer'] as num?)?.round() ?? 0,
      customDeductions: rawCustom
          .whereType<Map<String, dynamic>>()
          .map(CustomAmountItem.fromJson)
          .toList(),
      totalEmployeeDeductions:
          (json['totalEmployeeDeductions'] as num?)?.round() ?? 0,
      totalEmployerContributions:
          (json['totalEmployerContributions'] as num?)?.round() ?? 0,
    );
  }
}

class PayrollCalculationResult {
  const PayrollCalculationResult({
    required this.grossSalary,
    required this.netSalary,
    required this.deductions,
  });

  final int grossSalary;
  final int netSalary;
  final CalculatedDeductions deductions;

  factory PayrollCalculationResult.fromJson(Map<String, dynamic> json) {
    return PayrollCalculationResult(
      grossSalary: (json['grossSalary'] as num).round(),
      netSalary: (json['netSalary'] as num).round(),
      deductions: CalculatedDeductions.fromJson(
        json['deductions'] as Map<String, dynamic>,
      ),
    );
  }
}

class SalarySlipData {
  const SalarySlipData({
    required this.company,
    required this.employee,
    required this.period,
    required this.earnings,
    required this.deductionsConfig,
    required this.calculatedDeductions,
    required this.grossSalary,
    required this.netSalary,
    required this.generatedAt,
    this.orientation = SlipOrientation.portrait,
  });

  final CompanyInfo company;
  final EmployeeInfo employee;
  final PayrollPeriod period;
  final Earnings earnings;
  final DeductionsConfig deductionsConfig;
  final CalculatedDeductions calculatedDeductions;
  final int grossSalary;
  final int netSalary;
  final String generatedAt;
  final SlipOrientation orientation;

  Map<String, dynamic> toJson() => {
        'company': company.toJson(),
        'employee': employee.toJson(),
        'period': period.toJson(),
        'earnings': earnings.toJson(),
        'deductionsConfig': deductionsConfig.toJson(),
        'calculatedDeductions': calculatedDeductions.toJson(),
        'grossSalary': grossSalary,
        'netSalary': netSalary,
        'generatedAt': generatedAt,
        'orientation': orientation.id,
      };

  factory SalarySlipData.fromJson(Map<String, dynamic> json) {
    return SalarySlipData(
      company: CompanyInfo.fromJson(
        (json['company'] as Map<String, dynamic>?) ?? const {},
      ),
      employee: EmployeeInfo.fromJson(
        (json['employee'] as Map<String, dynamic>?) ?? const {},
      ),
      period: PayrollPeriod.fromJson(
        (json['period'] as Map<String, dynamic>?) ?? const {},
      ),
      earnings: Earnings.fromJson(
        (json['earnings'] as Map<String, dynamic>?) ?? const {},
      ),
      deductionsConfig: DeductionsConfig.fromJson(
        (json['deductionsConfig'] as Map<String, dynamic>?) ?? const {},
      ),
      calculatedDeductions: CalculatedDeductions.fromJson(
        (json['calculatedDeductions'] as Map<String, dynamic>?) ?? const {},
      ),
      grossSalary: (json['grossSalary'] as num?)?.round() ?? 0,
      netSalary: (json['netSalary'] as num?)?.round() ?? 0,
      generatedAt:
          (json['generatedAt'] as String?) ?? DateTime.now().toIso8601String(),
      orientation: SlipOrientation.fromId(
        (json['orientation'] as String?) ?? 'portrait',
      ),
    );
  }
}

class SavedSalarySlip {
  const SavedSalarySlip({
    required this.id,
    required this.companyName,
    required this.employeeName,
    required this.employeeId,
    required this.periodMonth,
    required this.periodYear,
    required this.templateId,
    required this.theme,
    required this.grossSalary,
    required this.netSalary,
    required this.data,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String companyName;
  final String employeeName;
  final String employeeId;
  final int periodMonth;
  final int periodYear;
  final SlipTemplateId templateId;
  final String theme;
  final int grossSalary;
  final int netSalary;
  final SalarySlipData data;
  final String createdAt;
  final String updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'companyName': companyName,
        'employeeName': employeeName,
        'employeeId': employeeId,
        'periodMonth': periodMonth,
        'periodYear': periodYear,
        'templateId': templateId.id,
        'theme': theme,
        'grossSalary': grossSalary,
        'netSalary': netSalary,
        'data': data.toJson(),
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory SavedSalarySlip.fromJson(Map<String, dynamic> json) {
    return SavedSalarySlip(
      id: json['id'] as String,
      companyName: (json['companyName'] as String?) ?? '',
      employeeName: (json['employeeName'] as String?) ?? '',
      employeeId: (json['employeeId'] as String?) ?? '',
      periodMonth: (json['periodMonth'] as num).toInt(),
      periodYear: (json['periodYear'] as num).toInt(),
      templateId:
          SlipTemplateId.fromId((json['templateId'] as String?) ?? 'formal_standar'),
      theme: (json['theme'] as String?) ?? 'default',
      grossSalary: (json['grossSalary'] as num).round(),
      netSalary: (json['netSalary'] as num).round(),
      data: SalarySlipData.fromJson(json['data'] as Map<String, dynamic>),
      createdAt: (json['createdAt'] as String?) ?? DateTime.now().toIso8601String(),
      updatedAt: (json['updatedAt'] as String?) ?? DateTime.now().toIso8601String(),
    );
  }
}
