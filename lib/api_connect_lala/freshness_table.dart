import 'package:audit_tool/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

// ════════════════════════════════════════════════════════════════════
//  TABLA DE FRESCURA (presentación "tabla_de_fescura.pptx")
//  - Diapositiva 1: vida de anaquel, mínimo de recibo, retiro y vida en PDV.
//  - Diapositiva 2: semáforo de días restantes por categoría.
// ════════════════════════════════════════════════════════════════════

enum FreshLevel { black, red, orange, yellow, lightGreen, green }

extension FreshLevelX on FreshLevel {
  Color get color {
    switch (this) {
      case FreshLevel.black:
        return const Color(0xFF000000);
      case FreshLevel.red:
        return const Color(0xFFFF0000);
      case FreshLevel.orange:
        return const Color(0xFFFFC000);
      case FreshLevel.yellow:
        return const Color(0xFFFFFF00);
      case FreshLevel.lightGreen:
        return const Color(0xFF92D050);
      case FreshLevel.green:
        return const Color(0xFF00B050);
    }
  }

  Color get textColor =>
      (this == FreshLevel.yellow ||
          this == FreshLevel.orange ||
          this == FreshLevel.lightGreen)
      ? Colors.black87
      : Colors.white;

  // Nombre por color tal como aparece en la tabla. La acción asociada a cada
  // color debe confirmarse con el negocio.
  String get label {
    switch (this) {
      case FreshLevel.black:
        return 'NEGRO';
      case FreshLevel.red:
        return 'ROJO';
      case FreshLevel.orange:
        return 'NARANJA';
      case FreshLevel.yellow:
        return 'AMARILLO';
      case FreshLevel.lightGreen:
        return 'VERDE CLARO';
      case FreshLevel.green:
        return 'VERDE';
    }
  }
}

/// Banda del semáforo: aplica hasta [upTo] días restantes (inclusive).
class _Band {
  final int upTo;
  final FreshLevel level;
  const _Band(this.upTo, this.level);
}

const _open = 9999;

// Leche fresca de línea y Nutrileche pasteurizada (escala 0-10).
const _bandsFresh = [
  _Band(1, FreshLevel.black),
  _Band(2, FreshLevel.red),
  _Band(5, FreshLevel.orange),
  _Band(_open, FreshLevel.green),
];

// Lala 100 (leche fresca).
const _bandsLala100 = [
  _Band(1, FreshLevel.black),
  _Band(2, FreshLevel.red),
  _Band(10, FreshLevel.orange),
  _Band(14, FreshLevel.yellow),
  _Band(16, FreshLevel.lightGreen),
  _Band(_open, FreshLevel.green),
];

// Yogurt, cremas, quesos, postres, bebidas.
const _bandsStd = [
  _Band(4, FreshLevel.black),
  _Band(5, FreshLevel.red),
  _Band(10, FreshLevel.orange),
  _Band(14, FreshLevel.yellow),
  _Band(16, FreshLevel.lightGreen),
  _Band(_open, FreshLevel.green),
];

// Leche UHT y fórmulas.
const _bandsUht = [
  _Band(9, FreshLevel.black),
  _Band(10, FreshLevel.red),
  _Band(15, FreshLevel.yellow),
  _Band(18, FreshLevel.lightGreen),
  _Band(_open, FreshLevel.green),
];

class FreshnessRule {
  final String group; // Leches, Fórmulas, Bebidas, Derivados
  final String category; // Leche fresca, Cremas, Quesos...
  final String product;

  /// Palabras clave (sin acentos, minúsculas) para ligar un producto del vale.
  final List<String> keywords;

  // Diapositiva 1 (null = no viene en la tabla).
  final int? shelfLife; // Días vida de anaquel
  final int? minReceipt; // Días mínimos de recibo en cliente tradicional
  final int? retirePlus; // Días de retiro PDV (columna "+")
  final int? retireMax; // Días de retiro PDV (columna "−")
  final int? pdvCo; // Días de vida en PDV · CO
  final int? pdvTrad; // Días de vida en PDV · Tradicional

  // Diapositiva 2 (null = no viene en el semáforo).
  final List<_Band>? bands;
  final int stripMax;
  final List<int> extraDays;

  const FreshnessRule({
    required this.group,
    required this.category,
    required this.product,
    this.keywords = const [],
    this.shelfLife,
    this.minReceipt,
    this.retirePlus,
    this.retireMax,
    this.pdvCo,
    this.pdvTrad,
    this.bands,
    this.stripMax = 21,
    this.extraDays = const [],
  });

  bool get hasSemaphore => bands != null;

  /// Color del semáforo para los días restantes indicados.
  FreshLevel? levelFor(int daysLeft) {
    final b = bands;
    if (b == null) return null;
    for (final band in b) {
      if (daysLeft <= band.upTo) return band.level;
    }
    return b.last.level;
  }
}

const freshnessRules = <FreshnessRule>[
  // ── Leches ──
  FreshnessRule(
    group: 'Leches',
    category: 'Leche fresca',
    product: 'Fresca de línea',
    keywords: ['fresca de linea', 'fresca linea'],
    shelfLife: 12,
    minReceipt: 7,
    retirePlus: 1,
    retireMax: 12,
    pdvCo: 7,
    pdvTrad: 6,
    bands: _bandsFresh,
    stripMax: 10,
  ),
  FreshnessRule(
    group: 'Leches',
    category: 'Leche fresca',
    product: 'Lala 100 (fresca)',
    keywords: ['lala 100 fresca', 'lala 100'],
    shelfLife: 40,
    minReceipt: 16,
    retirePlus: 1,
    retireMax: 12,
    pdvCo: 18,
    pdvTrad: 15,
    bands: _bandsLala100,
  ),
  FreshnessRule(
    group: 'Leches',
    category: 'Leche UHT',
    product: 'Lala UHT',
    keywords: ['lala uht', 'uht'],
    shelfLife: 201,
    minReceipt: 40,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 50,
    pdvTrad: 38,
    bands: _bandsUht,
    extraDays: [30, 65],
  ),
  FreshnessRule(
    group: 'Leches',
    category: 'Leche UHT',
    product: 'Lala 100 (UHT)',
    keywords: ['lala 100 uht'],
    shelfLife: 90,
    minReceipt: 40,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 50,
    pdvTrad: 38,
    bands: _bandsUht,
    extraDays: [30, 65],
  ),
  // ── Fórmulas ──
  FreshnessRule(
    group: 'Fórmulas',
    category: 'Pasteurizada',
    product: 'Nutrileche (pasteurizada)',
    keywords: ['nutrileche pasteurizada', 'nutrileche'],
    shelfLife: 12,
    minReceipt: 8,
    retirePlus: 1,
    retireMax: 12,
    pdvCo: 7,
    pdvTrad: 7,
    bands: _bandsFresh,
    stripMax: 10,
  ),
  FreshnessRule(
    group: 'Fórmulas',
    category: 'UHT',
    product: 'Boreal plus, Nutrileche, Mileche',
    keywords: ['boreal', 'mileche'],
    shelfLife: 120,
    minReceipt: 40,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 50,
    pdvTrad: 38,
    bands: _bandsUht,
    extraDays: [30, 65],
  ),
  FreshnessRule(
    group: 'Fórmulas',
    category: 'Polvo',
    product: 'Nutrileche (polvo)',
    keywords: ['nutrileche polvo', 'polvo'],
    shelfLife: 365,
    minReceipt: 40,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 50,
    pdvTrad: 38,
    bands: _bandsUht,
    extraDays: [30, 65],
  ),
  // ── Bebidas ──
  FreshnessRule(
    group: 'Bebidas',
    category: 'Jugos',
    product: 'Jugos (envase de cartón)',
    keywords: ['jugo'],
    shelfLife: 35,
    minReceipt: 21,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 16,
    pdvTrad: 19,
    bands: _bandsStd,
  ),
  FreshnessRule(
    group: 'Bebidas',
    category: 'Bebidas',
    product: 'Bebidas (envase cartón y bolsa)',
    keywords: ['bebida'],
    shelfLife: 25,
    minReceipt: 14,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 9,
    pdvTrad: 12,
    bands: _bandsStd,
  ),
  // ── Derivados ──
  FreshnessRule(
    group: 'Derivados',
    category: 'Yogurt',
    product: 'Lala / Nutri',
    keywords: ['yogurt', 'yoghurt'],
    shelfLife: 46,
    minReceipt: 16,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 16,
    pdvTrad: 14,
    bands: _bandsStd,
  ),
  /*   FreshnessRule(
    group: 'Derivados',
    category: 'Yogurt',
    product: 'Chamyto, Nestlé',
    keywords: ['chamyto', 'nestle'],
    bands: _bandsStd,
  ), */
  /*   FreshnessRule(
    group: 'Derivados',
    category: 'Yogurt',
    product: 'Gastro, Semillas bebible',
    keywords: ['gastro', 'semillas'],
    bands: _bandsStd,
  ),
  FreshnessRule(
    group: 'Derivados',
    category: 'Yogurt',
    product: 'Bio4',
    keywords: ['bio4', 'bio 4'],
    bands: _bandsStd,
  ), */
  FreshnessRule(
    group: 'Derivados',
    category: 'Cremas',
    product: 'Crema ácida Lala',
    keywords: ['crema acida'],
    shelfLife: 60,
    minReceipt: 16,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 16,
    pdvTrad: 14,
    bands: _bandsStd,
  ),
  FreshnessRule(
    group: 'Derivados',
    category: 'Cremas',
    product: 'Crema natural, envase cartón',
    keywords: ['crema natural'],
    shelfLife: 25,
    minReceipt: 12,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 9,
    pdvTrad: 10,
    bands: _bandsStd,
  ),
  FreshnessRule(
    group: 'Derivados',
    category: 'Cremas',
    product: 'Media crema',
    keywords: ['media crema'],
    shelfLife: 180,
    minReceipt: 40,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 55,
    pdvTrad: 38,
    bands: _bandsStd,
    extraDays: [30, 65, 90],
  ),
  FreshnessRule(
    group: 'Derivados',
    category: 'Postres',
    product: 'Flan, Gelatina, Natillas',
    keywords: ['flan', 'gelatina', 'natilla'],
    shelfLife: 39,
    minReceipt: 16,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 16,
    pdvTrad: 14,
    bands: _bandsStd,
  ),
  // Mantequilla / Margarina: está en la diapositiva 1 pero NO en el semáforo.
  FreshnessRule(
    group: 'Derivados',
    category: 'Mantequilla / Margarina',
    product: 'Lala',
    keywords: ['mantequilla', 'margarina'],
    shelfLife: 180,
    minReceipt: 40,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 55,
    pdvTrad: 38,
  ),
  FreshnessRule(
    group: 'Derivados',
    category: 'Quesos',
    product: 'Fresco, Panela',
    keywords: ['queso fresco', 'panela'],
    shelfLife: 36,
    minReceipt: 16,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 16,
    pdvTrad: 14,
    bands: _bandsStd,
  ),
  FreshnessRule(
    group: 'Derivados',
    category: 'Quesos',
    product: 'Manchego, Americano',
    keywords: ['manchego', 'americano'],
    shelfLife: 120,
    minReceipt: 40,
    retirePlus: 2,
    retireMax: 12,
    pdvCo: 55,
    pdvTrad: 38,
    bands: _bandsStd,
    extraDays: [30, 65],
  ),
];

String _norm(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ñ', 'n');

/// Busca la regla de frescura que corresponde al nombre de un producto del vale.
/// Se prefiere la palabra clave más larga (más específica). Devuelve null si
/// no hay coincidencia, para que la app pida elegir manualmente.
FreshnessRule? findFreshnessRule(String productName) {
  final name = _norm(productName);
  FreshnessRule? best;
  var bestLen = 0;
  for (final rule in freshnessRules) {
    for (final k in rule.keywords) {
      if (name.contains(k) && k.length > bestLen) {
        best = rule;
        bestLen = k.length;
      }
    }
  }
  return best;
}

// ════════════════════════════════════════════════════════════════════
//  UI: hoja inferior con la tabla y el semáforo
// ════════════════════════════════════════════════════════════════════

/// [focus]: política del producto que se está capturando; se muestra
/// resaltada al inicio de la tabla y preseleccionada en el semáforo.
Future<void> showFreshnessSheet(BuildContext context, {FreshnessRule? focus}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      minChildSize: .5,
      maxChildSize: .95,
      builder: (ctx, scroll) => _FreshnessSheet(scroll: scroll, focus: focus),
    ),
  );
}

class _FreshnessSheet extends StatelessWidget {
  final ScrollController scroll;
  final FreshnessRule? focus;
  const _FreshnessSheet({required this.scroll, this.focus});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.grayMedium,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'TABLA DE FRESCURA · TRADICIONAL',
                style: TextStyle(
                  color: AppColors.blue,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .5,
                ),
              ),
            ),
          ),
          const TabBar(
            labelColor: AppColors.blue,
            indicatorColor: AppColors.blue,
            tabs: [
              Tab(text: 'TABLA'),
              Tab(text: 'SEMÁFORO'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _TableTab(scroll: scroll, focus: focus),
                _SemaphoreTab(focus: focus),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
//  REEMPLAZA la clase `_TableTab` completa en freshness_table.dart
//  (desde "class _TableTab extends StatelessWidget" hasta antes de
//  "class _SemaphoreTab"). No cambia imports ni el resto del archivo.
// ════════════════════════════════════════════════════════════════════

class _TableTab extends StatelessWidget {
  final ScrollController scroll;
  final FreshnessRule? focus;
  const _TableTab({required this.scroll, this.focus});

  // Anchos fijos de las columnas numéricas; "Producto" ocupa el resto.
  static const double _wNum = 48;
  static const double _wRet = 42;

  // Colores tomados de la imagen de la tabla.
  static const Color _blueHead = Color(0xFF2E69A8);
  static const Color _grayHead = Color(0xFF6F6F6F);
  static const Color _redBanner = Color(0xFFFF1F1F);
  static const Color _greenBanner = Color(0xFF92D050);
  static const Color _recibo = Color(0xFFE5E7EB);

  String _v(int? n) => n == null ? '—' : '$n';

  Widget _header(String t) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 6),
    child: Text(
      t.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: AppColors.grayText,
        letterSpacing: .8,
      ),
    ),
  );

  // ── Encabezado ──
  Widget _banner(String t, Color bg, double w, {Color fg = Colors.white}) =>
      Container(
        width: w,
        height: 22,
        alignment: Alignment.center,
        color: bg,
        child: Text(
          t,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: fg,
          ),
        ),
      );

  Widget _head(String t, double w, Color bg) => Container(
    width: w,
    color: bg,
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(
      t,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 8.5,
        fontWeight: FontWeight.w700,
        color: Colors.white,
        height: 1.15,
      ),
    ),
  );

  Widget _tableHead() => Column(
    children: [
      Row(
        children: [
          const Expanded(child: SizedBox(height: 22)),
          const SizedBox(width: _wNum),
          _banner('TRADICIONAL', _redBanner, _wNum + _wRet * 2),
          _banner('VIDA PDV', _greenBanner, _wNum, fg: Colors.black87),
        ],
      ),
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                color: _blueHead,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: const Text(
                  'CATEGORÍA / PRODUCTO',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: .3,
                  ),
                ),
              ),
            ),
            _head('DÍAS VIDA\nANAQUEL', _wNum, _blueHead),
            _head('MÍN.\nRECIBO', _wNum, _grayHead),
            _head('RETIRO\nPDV +', _wRet, _grayHead),
            _head('RETIRO\nPDV −', _wRet, _grayHead),
            _head('TRADI-\nCIONAL', _wNum, _blueHead),
          ],
        ),
      ),
    ],
  );

  // ── Celdas ──
  Widget _cell(String t, double w, {Color? bg, bool strong = false}) =>
      Container(
        width: w,
        alignment: Alignment.center,
        color: bg,
        child: Text(
          t,
          style: TextStyle(
            fontSize: strong ? 14 : 12,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
            color: AppColors.grayDeep,
          ),
        ),
      );

  Widget _retCell(IconData icon, Color color, int? v) => Container(
    width: _wRet,
    alignment: Alignment.center,
    child: v == null
        ? const Text(
            '—',
            style: TextStyle(fontSize: 12, color: AppColors.grayText),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 11, color: color),
              const SizedBox(width: 2),
              Text(
                '$v',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.grayDeep,
                ),
              ),
            ],
          ),
  );

  Widget _group(String g) => Container(
    width: double.infinity,
    color: const Color(0xFFEFF3F8),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    child: Text(
      g.toUpperCase(),
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w800,
        color: AppColors.blue,
        letterSpacing: .6,
      ),
    ),
  );

  Widget _row(FreshnessRule r, {bool highlight = false}) => Container(
    decoration: BoxDecoration(
      color: highlight ? AppColors.blueLight : Colors.white,
      border: Border(
        bottom: BorderSide(
          color: highlight ? AppColors.blue : AppColors.border,
          width: highlight ? 2 : 1,
        ),
      ),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.product,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.grayDeep,
                    ),
                  ),
                  Text(
                    r.category,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.grayText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _cell(_v(r.shelfLife), _wNum),
          _cell(_v(r.minReceipt), _wNum, bg: _recibo, strong: true),
          _retCell(Icons.add, AppColors.blue, r.retirePlus),
          _retCell(Icons.remove, AppColors.red, r.retireMax),
          _cell(_v(r.pdvTrad), _wNum, strong: true),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final groups = <String>[];
    for (final r in freshnessRules) {
      if (!groups.contains(r.group)) groups.add(r.group);
    }

    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 24),
      children: [
        if (focus != null) ...[
          _header('Producto en captura'),
          _tableHead(),
          _row(focus!, highlight: true),
          const SizedBox(height: 14),
          _header('Tabla completa'),
        ],
        _tableHead(),
        for (final g in groups) ...[
          _group(g),
          for (final r in freshnessRules.where((r) => r.group == g))
            _row(r, highlight: identical(r, focus)),
        ],
      ],
    );
  }
}

class _SemaphoreTab extends StatefulWidget {
  final FreshnessRule? focus;
  const _SemaphoreTab({this.focus});

  @override
  State<_SemaphoreTab> createState() => _SemaphoreTabState();
}

class _SemaphoreTabState extends State<_SemaphoreTab> {
  final _rules = freshnessRules.where((r) => r.hasSemaphore).toList();
  late FreshnessRule _rule =
      (widget.focus != null && widget.focus!.hasSemaphore)
      ? widget.focus!
      : _rules.first;
  final _days = TextEditingController();

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  Widget _cell(int d, {bool selected = false}) {
    final lvl = _rule.levelFor(d)!;
    return Container(
      width: 30,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: lvl.color,
        border: selected ? Border.all(color: AppColors.blue, width: 3) : null,
      ),
      child: Text(
        '$d',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: lvl.textColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = int.tryParse(_days.text.trim());
    final lvl = d == null ? null : _rule.levelFor(d);
    final cells = [
      for (var i = 0; i <= _rule.stripMax; i++) i,
      ..._rule.extraDays,
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'PRODUCTO',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<FreshnessRule>(
          value: _rule,
          isExpanded: true,
          decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: _rules
              .map(
                (r) => DropdownMenuItem(
                  value: r,
                  child: Text(
                    '${r.category} · ${r.product}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (r) => setState(() => _rule = r ?? _rule),
        ),
        const SizedBox(height: 14),
        const Text(
          'DÍAS RESTANTES DE VIDA',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _days,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
            hintText: 'Ej. 8',
          ),
        ),
        const SizedBox(height: 14),
        if (lvl != null)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: lvl.color,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$d días · ${lvl.label}',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: lvl.textColor,
              ),
            ),
          ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 2,
          runSpacing: 2,
          children: [for (final c in cells) _cell(c, selected: c == d)],
        ),
      ],
    );
  }
}
