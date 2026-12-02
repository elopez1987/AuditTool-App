String _normalize(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ü', 'u')
    .replaceAll('ñ', 'n')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

double _toDouble(dynamic v) => v is num
    ? v.toDouble()
    : double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0;

/// Producto de data.Voucher.Products con sus cantidades esperadas.
class VoucherProduct {
  final String Source; // 'StockRoute' | 'CreditNote'
  final int ExpectedLineId;
  final String partNumberId;
  final String partNumberCode; // SKU
  final String description;
  final String barCode; // UPC
  final double rotary; // esperado ROTATIVA (puede traer decimales, ej. 3.5)
  final double definitive; // esperado DEFINITIVA

  /// Total esperado de la línea (viene de ExpectedLines). En los productos de
  /// Nota de Crédito es el único dato esperado, porque Rotary/Definitive = 0.
  final double expectedTotal;

  /// Cantidades esperadas y verificadas que vienen de ExpectedLines.
  final double expectedRotary;
  final double expectedDefinitive;
  final double verifiedRotary;
  final double verifiedDefinitive;
  final double verifiedTotal;
  final bool isUnplanned; // true = producto fuera del vale

  const VoucherProduct({
    required this.Source,
    required this.ExpectedLineId,
    required this.partNumberId,
    required this.partNumberCode,
    required this.description,
    required this.barCode,
    required this.rotary,
    required this.definitive,
    this.expectedTotal = 0,
    this.expectedRotary = 0,
    this.expectedDefinitive = 0,
    this.verifiedRotary = 0,
    this.verifiedDefinitive = 0,
    this.verifiedTotal = 0,

    this.isUnplanned = false,
  });

  /// [expectedTotal] se cruza desde ExpectedLines (Source + ExpectedLineId).
  /// Si no viene, se usa rotary + definitive.
  factory VoucherProduct.fromJson(
    Map<String, dynamic> j, {
    double? expectedTotal,
    double? expectedRotary,
    double? expectedDefinitive,
    double verifiedRotary = 0,
    double verifiedDefinitive = 0,
    double verifiedTotal = 0,
  }) {
    final rot = _toDouble(j['Rotary']);
    final def = _toDouble(j['Definitive']);

    return VoucherProduct(
      Source: (j['Source'] ?? '').toString(),
      ExpectedLineId: (j['ExpectedLineId'] ?? 0).toInt(),
      partNumberId: (j['PartNumberId'] ?? '').toString(),
      partNumberCode: (j['PartNumberCode'] ?? '').toString(),
      description: (j['Description'] ?? '').toString(),
      barCode: (j['BarCode'] ?? '').toString(),

      rotary: rot,
      definitive: def,

      expectedTotal: expectedTotal ?? (rot + def),
      expectedRotary: expectedRotary ?? rot,
      expectedDefinitive: expectedDefinitive ?? def,

      verifiedRotary: verifiedRotary,
      verifiedDefinitive: verifiedDefinitive,
      verifiedTotal: verifiedTotal,
    );
  }

  factory VoucherProduct.unplanned(String code) => VoucherProduct(
    Source: '',
    ExpectedLineId: 0,
    partNumberId: '',
    partNumberCode: code,
    description: 'Producto no planeado ($code)',
    barCode: code,
    rotary: 0,
    definitive: 0,
    expectedTotal: 0,
    isUnplanned: true,
  );

  /// Pertenece a una Nota de Crédito.
  bool get isCreditNote => Source.trim().toLowerCase() == 'creditnote';

  double expectedFor(String mode) => mode == 'ROTATIVA' ? rotary : definitive;

  /// Coincidencia exacta por código de barras (UPC) o SKU.
  bool matches(String code) {
    final v = code.trim().toUpperCase();
    return v.isNotEmpty &&
        (barCode.toUpperCase() == v || partNumberCode.toUpperCase() == v);
  }

  /// Búsqueda por texto libre: todas las palabras deben aparecer en la
  /// descripción, SKU o UPC (ignora mayúsculas y acentos).
  bool matchesText(String query) {
    final q = _normalize(query);
    if (q.isEmpty) return false;
    final hay = _normalize('$description $partNumberCode $barCode');
    return q.split(' ').every(hay.contains);
  }
}

/// Línea de data.Voucher.ExpectedLines (esperado vs. verificado).
class ExpectedLine {
  final String source; // 'StockRoute' | 'CreditNote'
  final int expectedLineId;
  final String partNumberCode;
  final String description;
  final String barCode;
  final String uom; // UoMBase (PZ, KG...)
  final double expectedTotal;
  final double verifiedTotal;
  final double remainingTotal;
  final double expectedRotary;
  final double expectedDefinitive;
  final double verifiedRotary;
  final double verifiedDefinitive;
  final double rotaryVariance;
  final double definitiveVariance;
  final bool canReceive;
  final bool breakdownMismatch; // ExpectedBreakdownMismatch
  final bool requiresReconciliation;

  const ExpectedLine({
    required this.source,
    required this.expectedLineId,
    required this.partNumberCode,
    required this.description,
    required this.barCode,
    required this.uom,
    required this.expectedTotal,
    required this.verifiedTotal,
    required this.remainingTotal,
    required this.expectedRotary,
    required this.expectedDefinitive,
    required this.verifiedRotary,
    required this.verifiedDefinitive,
    required this.rotaryVariance,
    required this.definitiveVariance,
    required this.canReceive,
    required this.breakdownMismatch,
    required this.requiresReconciliation,
  });

  bool get isCreditNote => source.trim().toLowerCase() == 'creditnote';

  /// Diferencia total (verificado - esperado).
  double get totalVariance => verifiedTotal - expectedTotal;

  static bool _toBool(dynamic v) =>
      v == true || '$v'.trim().toLowerCase() == 'true';

  factory ExpectedLine.fromJson(Map<String, dynamic> m) => ExpectedLine(
    source: (m['Source'] ?? '').toString(),
    expectedLineId: _toDouble(m['ExpectedLineId']).toInt(),
    partNumberCode: (m['PartNumberCode'] ?? '').toString(),
    description: (m['Description'] ?? '').toString(),
    barCode: (m['BarCode'] ?? '').toString(),
    uom: (m['UoMBase'] ?? '').toString(),
    expectedTotal: _toDouble(m['ExpectedTotal']),
    verifiedTotal: _toDouble(m['VerifiedTotal']),
    remainingTotal: _toDouble(m['RemainingTotal']),
    expectedRotary: _toDouble(m['ExpectedRotary']),
    expectedDefinitive: _toDouble(m['ExpectedDefinitive']),
    verifiedRotary: _toDouble(m['VerifiedRotary']),
    verifiedDefinitive: _toDouble(m['VerifiedDefinitive']),
    rotaryVariance: _toDouble(m['RotaryVariance']),
    definitiveVariance: _toDouble(m['DefinitiveVariance']),
    canReceive: _toBool(m['CanReceive']),
    breakdownMismatch: _toBool(m['ExpectedBreakdownMismatch']),
    requiresReconciliation: _toBool(m['RequiresReconciliation']),
  );
}

/// Vale obtenido de POST /v1/verification/search-voucher (data.Voucher).
class VoucherInfo {
  final String asnId;
  final String voucherId;
  final String route;
  final String operator;
  final String centerId;
  final String warehouseId;
  final String statusId; // IP = DESCARGANDO | PR | PG | TR | CA
  final String statusName;
  final List<VoucherProduct> products;
  final List<ExpectedLine> expectedLines;

  // AsnData: solo viene cuando la verificación ya fue iniciada.
  final bool hasAsnData;
  final double? asnTemperature;
  final double? asnProductTemperature; // AsnData.TemperatureProd
  final String door; // ubicación / puerta
  final DateTime? startTime;

  /// Fin de la verificación (AsnData.EndTime). Solo existe si el backend lo
  /// devuelve; ver [_endKeys].
  final DateTime? endTime;

  const VoucherInfo({
    required this.asnId,
    required this.voucherId,
    required this.route,
    required this.operator,
    this.centerId = '',
    this.warehouseId = '',
    this.statusId = '',
    this.statusName = '',
    this.products = const [],
    this.expectedLines = const [],
    this.hasAsnData = false,
    this.asnTemperature,
    this.asnProductTemperature,
    this.door = '',
    this.startTime,
    this.endTime,
  });

  int get productCount => products.length;

  /// Posibles nombres del campo de fin dentro de AsnData (confirmar con
  /// backend cuál es el real).
  static const _endKeys = [
    'EndTime',
    'FinishTime',
    'EndDate',
    'FinishedAt',
    'CloseTime',
  ];

  /// DESCARGANDO: únicos estatus que permiten generar/continuar la verificación.
  bool get isInProgress => ['IP', 'PG'].contains(statusId.trim().toUpperCase());
  bool get canVerify => isInProgress;

  /// Duración real de la verificación (null si falta inicio o fin).
  Duration? get verificationDuration {
    if (startTime == null || endTime == null) return null;
    final d = endTime!.difference(startTime!);
    return d.isNegative ? Duration.zero : d;
  }

  /// Líneas que todavía tienen cantidades pendientes.
  List<ExpectedLine> get pendingLines {
    return expectedLines.where((line) => line.remainingTotal > 0.0001).toList();
  }

  /// Cantidad de líneas pendientes.
  int get pendingLineCount => pendingLines.length;

  /// Indica si todas las líneas fueron verificadas.
  bool get allLinesVerified => pendingLineCount == 0;

  /// Ya existen datos de inicio de verificación (AsnData con información).
  bool get isStarted {
    final hasTemperature =
        asnTemperature != null || asnProductTemperature != null;
    final hasDoor = door.trim().isNotEmpty;
    final hasStartTime = startTime != null;

    return hasTemperature || hasDoor || hasStartTime;
  }

  static double? _parseTemp(dynamic v) {
    final raw = v?.toString().trim() ?? '';
    return raw.isEmpty ? null : double.tryParse(raw.replaceAll(',', '.'));
  }

  factory VoucherInfo.fromJson(Map<String, dynamic> j) {
    final asn = j['AsnData'];
    final asnMap = asn is Map
        ? Map<String, dynamic>.from(asn)
        : <String, dynamic>{};

    final temperature = _parseTemp(asnMap['Temperature']);
    final temperatureProd = _parseTemp(asnMap['TemperatureProd']);
    final doorRaw = asnMap['Door']?.toString().trim() ?? '';
    final startRaw = asnMap['StartTime']?.toString().trim() ?? '';
    final start = startRaw.isEmpty ? null : DateTime.tryParse(startRaw);

    DateTime? end;
    for (final k in _endKeys) {
      final raw = asnMap[k]?.toString().trim() ?? '';
      if (raw.isNotEmpty) {
        end = DateTime.tryParse(raw);
        if (end != null) break;
      }
    }

    final hasRealAsnData =
        temperature != null ||
        temperatureProd != null ||
        doorRaw.isNotEmpty ||
        start != null;

    // ExpectedLines (se parsean una sola vez).
    final lines = ((j['ExpectedLines'] as List?) ?? [])
        .whereType<Map>()
        .map((l) => ExpectedLine.fromJson(Map<String, dynamic>.from(l)))
        .toList();

    // Clave "Source|ExpectedLineId" para cruzar con Products.
    final byKey = <String, Map<String, dynamic>>{};
    for (final l in ((j['ExpectedLines'] as List?) ?? []).whereType<Map>()) {
      final m = Map<String, dynamic>.from(l);
      byKey['${m['Source']}|${m['ExpectedLineId']}'] = m;
    }

    return VoucherInfo(
      asnId: (j['AsnId'] ?? j['ASNId'] ?? j['asnId'] ?? '').toString(),
      voucherId: (j['VoucherId'] ?? '-').toString(),
      route: (j['RouteName'] ?? '-').toString(),
      operator: (j['OperatorName'] ?? '-').toString(),
      centerId: (j['CenterId'] ?? '').toString(),
      warehouseId: (j['WarehouseId'] ?? '').toString(),
      statusId: (j['StatusId'] ?? '').toString(),
      statusName: (j['StatusName'] ?? '').toString(),
      products: ((j['Products'] as List?) ?? []).whereType<Map>().map((item) {
        final m = Map<String, dynamic>.from(item);
        final line = byKey['${m['Source']}|${m['ExpectedLineId']}'] ?? {};

        return VoucherProduct.fromJson(
          m,
          expectedTotal: line.containsKey('ExpectedTotal')
              ? _toDouble(line['ExpectedTotal'])
              : null,
          expectedRotary: line.containsKey('ExpectedRotary')
              ? _toDouble(line['ExpectedRotary'])
              : null,
          expectedDefinitive: line.containsKey('ExpectedDefinitive')
              ? _toDouble(line['ExpectedDefinitive'])
              : null,
          verifiedRotary: _toDouble(line['VerifiedRotary']),
          verifiedDefinitive: _toDouble(line['VerifiedDefinitive']),
          verifiedTotal: _toDouble(line['VerifiedTotal']),
        );
      }).toList(),
      expectedLines: lines,
      hasAsnData: hasRealAsnData,
      asnTemperature: temperature,
      asnProductTemperature: temperatureProd,
      door: doorRaw,
      startTime: start,
      endTime: end,
    );
  }
}
