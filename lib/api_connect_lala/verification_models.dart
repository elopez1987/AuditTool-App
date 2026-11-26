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

/// Vale obtenido de POST /v1/verification/search-voucher (data.Voucher).
class VoucherInfo {
  final String asnId;
  final String voucherId;
  final String route;
  final String operator;
  final String centerId;
  final String warehouseId;
  final String statusId; // IP = en proceso (descargando)
  final String statusName;
  final List<VoucherProduct> products;

  // AsnData: solo viene cuando la verificación ya fue iniciada.
  final bool hasAsnData;
  final double? asnTemperature;
  final double? asnProductTemperature; // AsnData.TemperatureProd
  final String door; // ubicación / puerta
  final DateTime? startTime;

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
    this.hasAsnData = false,
    this.asnTemperature,
    this.asnProductTemperature,
    this.door = '',
    this.startTime,
  });

  int get productCount => products.length;

  /// La verificación ya fue iniciada: hay AsnData o el estatus es IP.
  bool get isStarted {
    final hasTemperature =
        asnTemperature != null || asnProductTemperature != null;
    final hasDoor = door.trim().isNotEmpty;
    final hasStartTime = startTime != null;

    return hasTemperature || hasDoor || hasStartTime;
  }

  factory VoucherInfo.fromJson(Map<String, dynamic> j) {
    final asn = j['AsnData'];

    final asnMap = asn is Map
        ? Map<String, dynamic>.from(asn)
        : <String, dynamic>{};

    final tempRaw = asnMap['Temperature']?.toString().trim() ?? '';
    final doorRaw = asnMap['Door']?.toString().trim() ?? '';
    final startRaw = asnMap['StartTime']?.toString().trim() ?? '';

    final temperature = tempRaw.isEmpty
        ? null
        : double.tryParse(tempRaw.replaceAll(',', '.'));

    final start = startRaw.isEmpty ? null : DateTime.tryParse(startRaw);

    final tempProdRaw = asnMap['TemperatureProd']?.toString().trim() ?? '';
    final temperatureProd = tempProdRaw.isEmpty
        ? null
        : double.tryParse(tempProdRaw.replaceAll(',', '.'));

    final hasRealAsnData =
        temperature != null ||
        temperatureProd != null ||
        doorRaw.isNotEmpty ||
        start != null;

    // ExpectedTotal por línea: clave "Source|ExpectedLineId".
    final totals = <String, double>{};
    for (final l in ((j['ExpectedLines'] as List?) ?? []).whereType<Map>()) {
      final m = Map<String, dynamic>.from(l);
      totals['${m['Source']}|${m['ExpectedLineId']}'] = _toDouble(
        m['ExpectedTotal'],
      );
    }

    // ExpectedLines por línea: clave "Source|ExpectedLineId".
    final expectedLines = <String, Map<String, dynamic>>{};

    for (final l in ((j['ExpectedLines'] as List?) ?? []).whereType<Map>()) {
      final m = Map<String, dynamic>.from(l);

      final key = '${m['Source']}|${m['ExpectedLineId']}';
      expectedLines[key] = m;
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

        final key = '${m['Source']}|${m['ExpectedLineId']}';
        final line = expectedLines[key] ?? {};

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
      hasAsnData: hasRealAsnData,
      asnTemperature: temperature,
      asnProductTemperature: temperatureProd,
      door: doorRaw,
      startTime: start,
    );
  }
}
