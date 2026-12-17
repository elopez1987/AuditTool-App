import 'dart:async';

import 'package:audit_tool/AppHeaderScreen.dart';
import 'package:audit_tool/api_connect_lala/VoucherReclassificationScreen.dart';
import 'package:audit_tool/api_connect_lala/coupon_change.dart'
    show card, toast;
import 'package:audit_tool/api_connect_lala/verification_models.dart';
import 'package:audit_tool/core/theme/app_theme.dart';
import 'package:audit_tool/models/VerifiedCountLine.dart';
import 'package:audit_tool/services/verification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

class VoucherRotaryReceiptScreen extends StatefulWidget {
  final VoucherInfo voucher;

  const VoucherRotaryReceiptScreen({super.key, required this.voucher});

  @override
  State<VoucherRotaryReceiptScreen> createState() =>
      _VoucherRotaryReceiptScreenState();
}

class _VoucherRotaryReceiptScreenState
    extends State<VoucherRotaryReceiptScreen> {
  final _uuid = const Uuid();

  bool _loading = true;
  String? _loadError;

  bool _refreshing = false;
  // 0 = Por validar, 1 = Validados
  int _tab = 0;

  // ---------------------------------------------------------
  // FILTROS POR ESTADO
  // ---------------------------------------------------------

  bool _isPendingLine(VerifiedCountLine line) {
    final d = _decisions[_lineKey(line)] ?? line.validationStatus.trim();
    return d != 'Confirmed' && d != 'ReviewRequired';
  }

  List<VerifiedCountLine> get _pendingStock =>
      _stockRoute.where(_isPendingLine).toList();

  List<VerifiedCountLine> get _pendingCredit =>
      _creditNote.where(_isPendingLine).toList();

  List<VerifiedCountLine> get _doneStock =>
      _stockRoute.where((l) => !_isPendingLine(l)).toList();

  List<VerifiedCountLine> get _doneCredit =>
      _creditNote.where((l) => !_isPendingLine(l)).toList();

  void _checkCompletion() {
    if (!mounted) return;

    if (_totalProducts > 0 &&
        _pending == 0 &&
        _reviewRequired == 0 &&
        !_loading &&
        !_refreshing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        Navigator.popUntil(
          context,
          (route) => route.settings.name == '/voucherStart' || route.isFirst,
        );
      });
    }
  }

  Future<void> _openReclassificationScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VoucherReclassificationScreen(asnId: _v.asnId),
      ),
    );

    // Actualizar los conteos cuando regrese de reclasificación.
    if (mounted) {
      _loadVerifiedCounts();
    }
  }

  List<VerifiedCountLine> _stockRoute = [];
  List<VerifiedCountLine> _creditNote = [];

  // Operaciones que están siendo enviadas.
  final Set<String> _savingLines = {};

  // Decisiones registradas en esta sesión.
  final Map<String, String> _decisions = {};

  // Identificadores persistentes durante la vida de esta pantalla.
  // Una operación fallida conserva el mismo ID al reintentar.
  final Map<String, String> _operationIds = {};

  VoucherInfo get _v => widget.voucher;

  // ---------------------------------------------------------
  // IDENTIFICACIÓN DE PRODUCTOS
  // ---------------------------------------------------------

  String _lineKey(VerifiedCountLine line) {
    return '${line.source}_${line.expectedLineId}';
  }

  String _operationKey(VerifiedCountLine line, String action) {
    return '${_lineKey(line)}_$action';
  }

  String _operationId(VerifiedCountLine line, String action) {
    return _operationIds.putIfAbsent(
      _operationKey(line, action),
      () => _uuid.v4(),
    );
  }

  // ---------------------------------------------------------
  // INDICADORES
  // ---------------------------------------------------------

  List<VerifiedCountLine> get _allLines => [..._stockRoute, ..._creditNote];

  int get _totalProducts => _allLines.length;

  int get _confirmed => _allLines.where((line) {
    return _decisions[_lineKey(line)] == 'Confirmed';
  }).length;

  int get _reviewRequired => _allLines.where((line) {
    return _decisions[_lineKey(line)] == 'ReviewRequired';
  }).length;

  int get _pending => _totalProducts - _confirmed - _reviewRequired;

  double get _progress =>
      _totalProducts == 0 ? 0 : (_confirmed + _reviewRequired) / _totalProducts;

  // ---------------------------------------------------------
  // CICLO DE VIDA
  // ---------------------------------------------------------

  @override
  void initState() {
    print('VoucherRotaryReceiptScreen con los valores de ${{widget.voucher}}');
    super.initState();
    _loadVerifiedCounts();
  }

  // ---------------------------------------------------------
  // CONSULTAR PRODUCTOS
  // ---------------------------------------------------------

  Future<void> _loadVerifiedCounts() async {
    if (_refreshing) return;

    setState(() {
      _loading = true;
      _refreshing = true;
      _loadError = null;
    });

    try {
      final result = await VerificationService().getVerifiedCounts(
        asnId: _v.asnId,
      );

      if (!mounted) return;

      if (result['success'] != true) {
        setState(() {
          _loadError =
              result['message']?.toString() ??
              'No fue posible consultar los productos.';
          _loading = false;
          _refreshing = false;
        });
        return;
      }

      final data = Map<String, dynamic>.from(result['data'] ?? {});

      final stock = (data['StockRoute'] as List? ?? [])
          .map((e) => VerifiedCountLine.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      final credit = (data['CreditNote'] as List? ?? [])
          .map((e) => VerifiedCountLine.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      final decisions = <String, String>{};

      for (final line in [...stock, ...credit]) {
        final status = line.validationStatus.trim();

        if (status == 'Confirmed' || status == 'ReviewRequired') {
          decisions[_lineKey(line)] = status;
        }
      }

      setState(() {
        _stockRoute = stock;
        _creditNote = credit;

        // Los estados del servidor prevalecen.
        _decisions.addAll(decisions);

        _loading = false;
        _refreshing = false;
      });
      _checkCompletion();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadError = 'Error al consultar los conteos.';
        _loading = false;
        _refreshing = false;
      });
    }
  }

  // ---------------------------------------------------------
  // GUARDAR DECISIÓN
  // ---------------------------------------------------------

  Future<bool> _saveDecision(VerifiedCountLine line, String action) async {
    final key = _lineKey(line);

    if (_savingLines.contains(key)) return false;

    if (_decisions.containsKey(key)) return false;

    final operationId = _operationId(line, action);

    setState(() {
      _savingLines.add(key);
    });

    try {
      final result = await VerificationService().saveCountValidation(
        asnId: _v.asnId,
        source: line.source,
        expectedLineId: line.expectedLineId,
        typeId: line.typeId,
        action: action,
        clientOperationId: operationId,
      );

      if (!mounted) return false;

      if (result['success'] == true) {
        setState(() {
          _decisions[key] = action;
          if (action == 'Confirmed') {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _checkCompletion();
              }
            });
          }
        });

        toast(
          context,
          action == 'Confirmed'
              ? 'Conteo confirmado'
              : 'Producto enviado a revisión',
          line.description,
          action == 'Confirmed'
              ? Icons.check_circle_outline
              : Icons.rate_review_outlined,
          action == 'Confirmed' ? AppColors.pass : AppColors.pending,
        );

        return true;
      }

      toast(
        context,
        'No se pudo guardar',
        result['message']?.toString() ?? 'Intenta nuevamente.',
        Icons.error_outline,
        AppColors.red,
      );

      return false;
    } catch (e) {
      if (!mounted) return false;

      toast(
        context,
        'Error de conexión',
        'No se pudo registrar el conteo. Puedes reintentar.',
        Icons.wifi_off,
        AppColors.red,
      );

      return false;
    } finally {
      if (mounted) {
        setState(() {
          _savingLines.remove(key);
        });
      }
    }
  }

  // ---------------------------------------------------------
  // UTILIDADES
  // ---------------------------------------------------------

  String _n(double value) {
    return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  // ---------------------------------------------------------
  // RESUMEN SUPERIOR
  // ---------------------------------------------------------

  Widget _summaryCard() {
    return card(
      accent: true,
      pad: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'RESUMEN DE VALIDACIÓN',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .7,
                  color: AppColors.grayText,
                ),
              ),
              Text(
                '${(_progress * 100).toStringAsFixed(0)}%',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.blue,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Row(
            children: [
              _summaryItem('TOTAL', _totalProducts, AppColors.blue),
              _summaryItem('CONFIRMADOS', _confirmed, AppColors.pass),
              _summaryItem('EN REVISIÓN', _reviewRequired, AppColors.pending),
              _summaryItem('PENDIENTES', _pending, AppColors.grayText),
            ],
          ),

          const SizedBox(height: 12),

          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: _progress,
              minHeight: 7,
              backgroundColor: AppColors.graySoft,
              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.blue),
            ),
          ),
        ],
      ),
    );
  }
  // ---------------------------------------------------------
  // SELECTOR POR VALIDAR / VALIDADOS
  // ---------------------------------------------------------

  Widget _tabSelector() {
    Widget item(int index, String label, int count) {
      final selected = _tab == index;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _tab = index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? AppColors.blue : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$label ($count)',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : AppColors.grayText,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.graySoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          item(0, 'POR VALIDAR', _pending),
          item(1, 'VALIDADOS', _confirmed + _reviewRequired),
        ],
      ),
    );
  }

  ///nueva tarjeta de solo lectura para mostrar los datos del vale de verificación
  Widget _sourceSection(
    String title,
    List<VerifiedCountLine> lines,
    IconData icon, {
    String emptyText = 'No hay productos.',
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(title, lines.length, icon),
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              emptyText,
              style: const TextStyle(fontSize: 11, color: AppColors.grayText),
            ),
          )
        else
          ...lines.map(_countTile),
      ],
    );
  }

  ///
  Widget _summaryItem(String title, int value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w700,
              color: AppColors.grayText,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // DATOS DEL VALE
  // ---------------------------------------------------------

  Widget _voucherHeader() {
    return card(
      accent: true,
      pad: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.blueLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              color: AppColors.blue,
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'VALE DE VERIFICACIÓN',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: AppColors.grayText,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _v.voucherId,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.grayDeep,
                  ),
                ),
              ],
            ),
          ),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.blueLight,
              borderRadius: BorderRadius.circular(7),
            ),
            child: const Text(
              'VALIDACIÓN',
              style: TextStyle(
                color: AppColors.blue,
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // ENCABEZADO DE CATEGORÍA
  // ---------------------------------------------------------

  Widget _sectionHeader(String title, int count, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.blue),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: AppColors.grayDeep,
                letterSpacing: .6,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.graySoft,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count productos',
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: AppColors.grayText,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // CANTIDADES
  // ---------------------------------------------------------

  Widget _quantity(String title, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w700,
              color: AppColors.grayText,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: AppColors.grayDeep,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // ESTADO DEL PRODUCTO
  // ---------------------------------------------------------

  Widget _statusWidget(VerifiedCountLine line) {
    final key = _lineKey(line);

    final decision = _decisions[key] ?? line.validationStatus;

    if (_savingLines.contains(key)) {
      return const Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 7),
          Text(
            'Guardando decisión...',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.blue,
            ),
          ),
        ],
      );
    }

    if (decision == 'Confirmed') {
      return _statusBadge('CONFIRMADO', AppColors.pass, Icons.check_circle);
    }

    if (decision == 'ReviewRequired') {
      return _statusBadge(
        'REQUIERE REVISIÓN',
        AppColors.pending,
        Icons.rate_review,
      );
    }

    return const Text(
      'DESLIZA PARA VALIDAR',
      style: TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        color: AppColors.grayText,
      ),
    );
  }

  Widget _statusBadge(String text, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // TARJETA DEL PRODUCTO
  // ---------------------------------------------------------

  Widget _countTile(VerifiedCountLine line) {
    final key = _lineKey(line);

    final decision = _decisions[key] ?? line.validationStatus;

    final isPending = decision != 'Confirmed' && decision != 'ReviewRequired';

    final saving = _savingLines.contains(key);

    return Dismissible(
      key: ValueKey(key),

      direction: isPending && !saving
          ? DismissDirection.horizontal
          : DismissDirection.none,

      dismissThresholds: const {
        DismissDirection.startToEnd: .30,
        DismissDirection.endToStart: .30,
      },

      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await _saveDecision(line, 'Confirmed');
        } else if (direction == DismissDirection.endToStart) {
          await _saveDecision(line, 'ReviewRequired');
        }

        // Nunca eliminar el producto del listado.
        return false;
      },

      background: _swipeBackground(
        alignment: Alignment.centerLeft,
        color: AppColors.pass,
        icon: Icons.check_circle_outline,
        title: 'CONFIRMAR',
      ),

      secondaryBackground: _swipeBackground(
        alignment: Alignment.centerRight,
        color: AppColors.pending,
        icon: Icons.rate_review_outlined,
        title: 'REVISAR',
      ),

      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                line.description,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: AppColors.grayDeep,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                'SKU ${line.partNumberCode} · UPC ${line.barCode}',
                style: const TextStyle(fontSize: 10, color: AppColors.grayText),
              ),

              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.graySoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    _quantity(
                      'VERIFICADO',
                      '${_n(line.verifiedQuantity)} ${line.uomBase}',
                    ),
                    /*  Container(width: 1, height: 30, color: AppColors.border),
                    const SizedBox(width: 10),
                    _quantity(
                      'ESPERADO',
                      '${_n(line.expectedTotal)} ${line.uomBase}',
                    ), */
                  ],
                ),
              ),

              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(child: _statusWidget(line)),

                  if (isPending && !saving)
                    const Icon(
                      Icons.swipe,
                      size: 17,
                      color: AppColors.grayText,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _swipeBackground({
    required Alignment alignment,
    required Color color,
    required IconData icon,
    required String title,
  }) {
    return Container(
      alignment: alignment,
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: alignment == Alignment.centerLeft
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          Icon(icon, color: Colors.white, size: 28),
          const SizedBox(height: 5),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // SECCIONES
  // ---------------------------------------------------------

  /*  Widget _sourceSection(
    String title,
    List<VerifiedCountLine> lines,
    IconData icon,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(title, lines.length, icon),

        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'No hay productos en $title.',
              style: const TextStyle(fontSize: 11, color: AppColors.grayText),
            ),
          )
        else
          ...lines.map(_countTile),
      ],
    );
  } */

  // ---------------------------------------------------------
  // ESTADO SIN PRODUCTOS
  // ---------------------------------------------------------

  Widget _emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 45,
              color: AppColors.grayMedium,
            ),
            const SizedBox(height: 12),
            const Text(
              'Sin productos por validar',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: AppColors.grayDeep,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'El servicio no devolvió productos para este vale.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppColors.grayText),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            const AppHeader(),

            Expanded(
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 5, 14, 5),
                      child: Row(
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(
                              Icons.arrow_back,
                              color: AppColors.grayDeep,
                            ),
                          ),

                          const Expanded(
                            child: Text(
                              'Validación de conteos',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: AppColors.grayDeep,
                              ),
                            ),
                          ),

                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Reclasificar productos
                              if (_reviewRequired > 0)
                                IconButton(
                                  onPressed: _loading
                                      ? null
                                      : _openReclassificationScreen,
                                  tooltip: 'Reclasificar productos',
                                  icon: Badge(
                                    label: Text('$_reviewRequired'),
                                    child: const Icon(
                                      Icons.swap_horiz,
                                      color: AppColors.pending,
                                    ),
                                  ),
                                ),

                              // Actualizar productos
                              IconButton(
                                onPressed: _loading
                                    ? null
                                    : _loadVerifiedCounts,
                                tooltip: 'Actualizar productos',
                                icon: const Icon(
                                  Icons.refresh,
                                  color: AppColors.blue,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    Expanded(
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : _loadError != null
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(25),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.error_outline,
                                      size: 40,
                                      color: AppColors.red,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      _loadError!,
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 15),
                                    FilledButton.icon(
                                      onPressed: _loadVerifiedCounts,
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('REINTENTAR'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : _totalProducts == 0
                          ? _emptyState()
                          : RefreshIndicator(
                              onRefresh: _loadVerifiedCounts,
                              child: ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  5,
                                  14,
                                  25,
                                ),
                                /*  children: [
                                  _voucherHeader(),

                                  const SizedBox(height: 10),

                                  _summaryCard(),

                                  const SizedBox(height: 8),

                                  _sourceSection(
                                    'Stock Route',
                                    _stockRoute,
                                    Icons.local_shipping_outlined,
                                  ),

                                  _sourceSection(
                                    'Credit Note',
                                    _creditNote,
                                    Icons.receipt_long_outlined,
                                  ),

                                  const SizedBox(height: 15),

                                  if (_pending == 0)
                                    _statusBadge(
                                      'TODOS LOS PRODUCTOS PROCESADOS',
                                      AppColors.pass,
                                      Icons.check_circle,
                                    )
                                  else
                                    const Text(
                                      'Desliza cada producto a la derecha para confirmar o a la izquierda para solicitar revisión.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: AppColors.grayText,
                                      ),
                                    ),
                                ], */

                                children: [
                                  _voucherHeader(),
                                  const SizedBox(height: 10),
                                  _summaryCard(),
                                  const SizedBox(height: 10),
                                  _tabSelector(),
                                  const SizedBox(height: 8),

                                  if (_tab == 0) ...[
                                    _sourceSection(
                                      'Stock Route',
                                      _pendingStock,
                                      Icons.local_shipping_outlined,
                                      emptyText: 'Sin productos pendientes en Stock Route.',
                                    ),
                                    _sourceSection(
                                      'Credit Note',
                                      _pendingCredit,
                                      Icons.receipt_long_outlined,
                                      emptyText: 'Sin productos pendientes en Credit Note.',
                                    ),
                                  ] else ...[
                                    _sourceSection(
                                      'Stock Route',
                                      _doneStock,
                                      Icons.local_shipping_outlined,
                                      emptyText: 'Aún no hay productos validados en Stock Route.',
                                    ),
                                    _sourceSection(
                                      'Credit Note',
                                      _doneCredit,
                                      Icons.receipt_long_outlined,
                                      emptyText: 'Aún no hay productos validados en Credit Note.',
                                    ),
                                  ],

                                  const SizedBox(height: 15),

                                  if (_pending == 0)
                                    _statusBadge(
                                      'TODOS LOS PRODUCTOS PROCESADOS',
                                      AppColors.pass,
                                      Icons.check_circle,
                                    )
                                  else if (_tab == 0)
                                    const Text(
                                      'Desliza cada producto a la derecha para confirmar o a la izquierda para solicitar revisión.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: AppColors.grayText,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
