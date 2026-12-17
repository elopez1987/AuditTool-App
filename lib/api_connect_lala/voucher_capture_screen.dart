import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audit_tool/AppHeaderScreen.dart';
import 'package:audit_tool/api_connect_lala/coupon_change.dart'
    show card, label, deco, toast;
import 'package:audit_tool/api_connect_lala/freshness_table.dart';
import 'package:audit_tool/api_connect_lala/verification_models.dart';
import 'package:audit_tool/core/theme/app_theme.dart';
import 'package:audit_tool/models/category_model.dart';
import 'package:audit_tool/services/scanner_service.dart';
import 'package:audit_tool/services/verification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

/// Verificación a ciegas: false = NO se muestran cantidades esperadas ni el
/// resumen del vale durante la captura, para obligar a contar físicamente.
/// Ponlo en true solo para depurar.
const bool kShowExpectedQuantities = false;

/// Captura cruda: lo que el auditor contó físicamente. La comparación contra
/// lo esperado se calcula aparte y no se muestra mientras se captura.
class CaptureRecord {
  final String mode;
  final VoucherProduct product;
  final double qty;
  final String motivo;
  final bool photo;
  final DateTime at;

  CaptureRecord({
    required this.mode,
    required this.product,
    required this.qty,
    this.motivo = '',
    this.photo = false,
  }) : at = DateTime.now();

  bool get isCreditNote => product.isCreditNote;
}

String fmtQty(double v) {
  final r = (v * 100).round() / 100;
  return r == r.roundToDouble()
      ? r.toStringAsFixed(0)
      : r.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
}

/// PANTALLA 3 (versión API): captura de rotativas / definitivas con los
/// esperados del vale, búsqueda por descripción y semáforo de frescura.
class VoucherCaptureScreen extends StatefulWidget {
  final VoucherInfo voucher;
  final String locationName;
  final double? thermoTemp; // Temperature (null si la API no la trae)
  final double? productTemp; // Produc_tempertaure (solo si se inició aquí)
  final DateTime startedAt;

  const VoucherCaptureScreen({
    super.key,
    required this.voucher,
    required this.locationName,
    this.thermoTemp,
    this.productTemp,
    required this.startedAt,
  });

  @override
  State<VoucherCaptureScreen> createState() => _VoucherCaptureScreenState();
}

class _VoucherCaptureScreenState extends State<VoucherCaptureScreen> {
  final _sku = TextEditingController();
  final _qty = TextEditingController();
  final _skuF = FocusNode(), _qtyF = FocusNode();

  final List<CaptureRecord> _records = [];

  String _mode = 'ROTATIVA';
  bool _scanMode = true, _photo = false;
  VoucherProduct? _product;
  String? _eSku, _eQty, _eMotivo;
  File? _photoFile;
  bool _saving = false, _finishing = false;
  Timer? _ticker;
  final _picker = ImagePicker();
  List<AuditCategory> _categories = [];
  bool _loadingCategories = false;
  String? _categoriesError;

  // Encabezado compacto: ruta / operador / ubicación ocultos hasta expandir.
  bool _infoOpen = false;

  // Ahora guardamos el ID seleccionado
  int? _motivo;
  VoucherInfo get _v => widget.voucher;

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _sku.dispose();
    _qty.dispose();
    _skuF.dispose();
    _qtyF.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _loadingCategories = true;
      _categoriesError = null;
    });

    try {
      final result = await VerificationService().getCategories();

      if (!mounted) return;

      if (result['success'] == true) {
        setState(() {
          _categories = List<AuditCategory>.from(result['data'] ?? []);
          _loadingCategories = false;
        });
      } else {
        setState(() {
          _categoriesError =
              result['message'] ?? 'No fue posible cargar las categorías.';
          _loadingCategories = false;
        });
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _categoriesError = 'Error al cargar las categorías.';
        _loadingCategories = false;
      });
    }
  }

  // ── Utilidades ──
  String _tempText(double? v) => v == null ? '—' : '${v.toStringAsFixed(1)} °C';

  String _two(int n) => n.toString().padLeft(2, '0');
  String _dur(Duration d) =>
      '${_two(d.inHours)}:${_two(d.inMinutes.remainder(60))}:${_two(d.inSeconds.remainder(60))}';

  Duration _elapsed() {
    final d = DateTime.now().difference(widget.startedAt);
    return d.isNegative ? Duration.zero : d;
  }

  bool _done(double got, double exp) => got + 0.001 >= exp;

  /// Mismo producto = mismo origen (StockRoute/CreditNote) + línea + SKU.
  /// Así un SKU presente en StockRoute y en CreditNote no mezcla sus conteos.
  bool _same(VoucherProduct a, VoucherProduct b) =>
      a.Source == b.Source &&
      a.ExpectedLineId == b.ExpectedLineId &&
      a.partNumberCode == b.partNumberCode;

  /// Productos que pertenecen a una Nota de Crédito (una o varias).
  List<VoucherProduct> get _creditNoteProducts =>
      _v.products.where((p) => p.isCreditNote).toList();

  /// Suma de lo contado de un producto en un modo (lo que capturó el auditor).
  double _captured(String mode, VoucherProduct p) => _records
      .where((r) => r.mode == mode && _same(r.product, p))
      .fold<double>(0, (sum, r) => sum + r.qty);

  /// Total contado (rotativa + definitiva) de un producto.
  double _capturedTotal(VoucherProduct p) =>
      _captured('ROTATIVA', p) + _captured('DEFINITIVA', p);

  double? get _qtyValue =>
      double.tryParse(_qty.text.trim().replaceAll(',', '.'));

  // ── Validaciones ──
  String? _vSku() => _sku.text.trim().isEmpty
      ? (_scanMode
            ? 'Escanea el UPC o SKU del producto.'
            : 'Digita el SKU, UPC o descripción del producto.')
      : null;

  String? _vQty() {
    if (_qty.text.trim().isEmpty) return 'Ingresa la cantidad.';
    final n = _qtyValue;
    if (n == null || n <= 0) return 'Debe ser un número mayor a 0.';
    if (n > 99999) return 'Cantidad demasiado grande.';
    return null;
  }

  // ── Sugerencias al digitar (por descripción, SKU o UPC) ──
  List<VoucherProduct> get _suggestions {
    if (_scanMode || _product != null) return const [];
    final q = _sku.text.trim();
    if (q.length < 2) return const [];
    return _v.products.where((p) => p.matchesText(q)).take(5).toList();
  }

  void _pick(VoucherProduct p) {
    _sku.text = p.partNumberCode;
    _lookup();
  }

  /// Selecciona directamente un producto (ej. desde el card de Nota de Crédito).
  void _select(VoucherProduct p) {
    _sku.text = p.partNumberCode;
    setState(() {
      _eSku = null;
      _product = p;
    });
    _qtyF.requestFocus();
  }

  /// Busca el producto dentro del vale. Si no pertenece al vale, se rechaza:
  /// `_product` queda en null y no se puede guardar.
  void _lookup() {
    final e = _vSku();
    VoucherProduct? p;
    String? err = e;
    var notInVoucher = false;

    if (e == null) {
      final code = _sku.text.trim().toUpperCase();

      // 1) Coincidencia exacta de UPC / SKU dentro del vale.
      var found = _v.products.where((x) => x.matches(code)).toList();

      // 2) Digitado: búsqueda por descripción.
      if (found.isEmpty && !_scanMode) {
        found = _v.products.where((x) => x.matchesText(code)).toList();
        if (found.length > 1) {
          err = 'Varias coincidencias (${found.length}). Selecciona una.';
          found = const [];
        }
      }

      if (err == null) {
        if (found.isNotEmpty) {
          p = found.first;
          if (!_scanMode) _sku.text = p.partNumberCode;
        } else {
          // Producto fuera del vale: NO se permite verificar.
          err = 'Este producto no pertenece al vale. No se puede verificar.';
          notInVoucher = true;
        }
      }
    }

    setState(() {
      _eSku = err;
      _product = p;
    });

    if (notInVoucher) {
      toast(
        context,
        'Producto no incluido en el vale',
        'No se puede verificar un producto que no pertenece al vale.',
        Icons.block,
        AppColors.red,
      );
      return;
    }

    if (err == null && p != null) {
      if (p.isCreditNote) {
        toast(
          context,
          'Producto de Nota de Crédito',
          'Este producto pertenece a una NC.',
          Icons.receipt_long,
          AppColors.blue,
        );
      } else if (_captured(_mode, p) > 0) {
        toast(
          context,
          'SKU ya registrado',
          'Ya hay ${fmtQty(_captured(_mode, p))} capturadas en $_mode.',
          Icons.warning_amber_rounded,
          AppColors.pending,
        );
      }
      _qtyF.requestFocus();
    }
  }

  Future<void> _scan() async {
    try {
      final code = await ScannerService.scan();
      if (code == null) return;
      _sku.text = code;
      _lookup(); // si no pertenece al vale, _lookup ya muestra su propio toast
      if (!mounted) return;
      if (_eSku == null) {
        toast(
          context,
          'SKU Escaneado',
          'Código: $code',
          Icons.qr_code_2,
          AppColors.pass,
        );
      }
    } catch (_) {
      if (!mounted) return;
      toast(
        context,
        'Cámara no disponible',
        'Revisa el permiso de cámara en Ajustes.',
        Icons.no_photography,
        AppColors.red,
      );
    }
  }

  Future<void> _takePhoto() async {
    try {
      final st = await Permission.camera.request();
      if (!st.isGranted) {
        if (!mounted) return;
        toast(
          context,
          'Permiso de cámara',
          'Activa el permiso de cámara para tomar la foto.',
          Icons.no_photography,
          AppColors.red,
        );
        return;
      }
      final x = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 70,
        maxWidth: 1280,
      );
      if (x == null) return;
      setState(() {
        _photoFile = File(x.path);
        _photo = true;
      });
    } catch (_) {
      if (!mounted) return;
      toast(
        context,
        'Cámara no disponible',
        'No se pudo abrir la cámara.',
        Icons.no_photography,
        AppColors.red,
      );
    }
  }

  void _clear({bool silent = false}) {
    setState(() {
      _sku.clear();
      _qty.clear();
      _product = null;
      _motivo = null;
      _photo = false;
      _photoFile = null;
      _eSku = _eQty = _eMotivo = null;
    });
    if (!silent) {
      toast(
        context,
        'Formulario limpio',
        'Campos restablecidos',
        Icons.cleaning_services,
        AppColors.grayDark,
      );
    }
  }

  // ── Guardar captura (sin revelar lo esperado) ──
  Future<void> _save() async {
    if (_saving) return;

    if (_product == null && _sku.text.trim().isNotEmpty) _lookup();
    if (_eSku != null || _product == null) {
      setState(() => _eSku = _eSku ?? _vSku());
      toast(
        context,
        'Producto no resuelto',
        _eSku ?? 'Selecciona un producto.',
        Icons.warning_amber_rounded,
        AppColors.pending,
      );
      return;
    }

    final p = _product!;

    // Seguridad extra: nunca se guarda un producto fuera del vale.
    if (p.isUnplanned) {
      toast(
        context,
        'Producto no permitido',
        'Este producto no pertenece al vale.',
        Icons.block,
        AppColors.red,
      );
      return;
    }

    setState(() {
      _eQty = _vQty();
      _eMotivo = (_mode == 'DEFINITIVA' && _motivo == null)
          ? 'Selecciona un motivo para auditoría definitiva.'
          : null;
    });
    if (_eQty != null || _eMotivo != null) {
      toast(
        context,
        'Campos incompletos',
        'Corrige los campos marcados en rojo.',
        Icons.warning_amber_rounded,
        AppColors.pending,
      );
      return;
    }

    final entered = _qtyValue!;
    final isDef = _mode == 'DEFINITIVA';
    final hadPhoto = _photo && _photoFile != null;
    final motivoName =
        _categories
            .where((c) => c.categoryId == _motivo)
            .map((c) => c.categoryName)
            .firstOrNull ??
        '';

    setState(() => _saving = true);

    try {
      // La foto viaja como string Base64 (solo en DEFINITIVA).
      String? photoBase64;
      if (isDef && hadPhoto) {
        photoBase64 = base64Encode(await _photoFile!.readAsBytes());
      }

      // Se usa `p` directamente: ya trae el Source ('StockRoute' o
      // 'CreditNote') y el ExpectedLineId correctos. Buscar de nuevo por
      // código podría devolver el origen equivocado si el SKU está en ambos.
      final result = await VerificationService().starVerifidProd(
        asnId: _v.asnId,
        PartNumberCode: p.partNumberCode,
        quantity: entered,
        type: _mode,
        stok: p.Source,
        ExpectedLineId: p.ExpectedLineId,
        categoryId: isDef ? _motivo : null,
        photoBase64: photoBase64,
      );

      if (!mounted) return;

      // Si la API falla NO se registra ni se limpia: el auditor puede reintentar.
      if (result['success'] != true) {
        toast(
          context,
          'No se pudo guardar',
          '${result['message'] ?? 'Intenta de nuevo.'}',
          Icons.error_outline,
          AppColors.red,
        );
        return;
      }

      setState(() {
        _records.add(
          CaptureRecord(
            mode: _mode,
            product: p,
            qty: entered,
            motivo: motivoName,
            photo: hadPhoto,
          ),
        );
      });

      // Mensaje neutro: no indica si la cantidad coincide, falta o excede.
      toast(
        context,
        'Captura registrada',
        '${fmtQty(entered)} · ${p.description} ($_mode)',
        Icons.check_circle,
        AppColors.pass,
      );

      _clear(silent: true);
      _skuF.requestFocus();
    } catch (e) {
      if (!mounted) return;
      toast(
        context,
        'No se pudo guardar',
        'Ocurrió un error al guardar la captura.',
        Icons.error_outline,
        AppColors.red,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// función para formatear cantidades
  String _formatQty(num value) {
    final rounded = value.roundToDouble();

    // Si no tiene decimales significativos, mostrar entero.
    if ((value - rounded).abs() < 0.001) {
      return rounded.toInt().toString();
    }

    // Conservar decimales reales, eliminando ceros innecesarios.
    return value
        .toStringAsFixed(3)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  // ── Cierre del vale ──
  /// Productos del vale que aún no alcanzan lo esperado.
  /// - StockRoute: ROTATIVA y DEFINITIVA por separado.
  /// - CreditNote: total capturado (rotativa + definitiva) vs ExpectedTotal,
  ///   porque su Rotary/Definitive vienen en 0.

  double _verifiedFor(String mode, VoucherProduct p) {
    final serverVerified = mode == 'ROTATIVA'
        ? p.verifiedRotary
        : p.verifiedDefinitive;

    return serverVerified + _captured(mode, p);
  }

  bool _matchesExpected(double expected, double verified) {
    return (expected - verified).abs() <= 0.001;
  }

  /// Productos con diferencias pendientes de verificación.
  List<VoucherProduct> get _pendingProducts {
    return _v.products.where((p) {
      if (p.isUnplanned) return false;

      if (p.isCreditNote) {
        final verified = p.verifiedTotal + _capturedTotal(p);
        return !_matchesExpected(p.expectedTotal, verified);
      }

      final rot = _verifiedFor('ROTATIVA', p);
      final def = _verifiedFor('DEFINITIVA', p);

      return !_matchesExpected(p.expectedRotary, rot) ||
          !_matchesExpected(p.expectedDefinitive, def);
    }).toList();
  }

  int get _pendingCount => _pendingProducts.length;

  bool get _canFinish => _records.isNotEmpty && _pendingCount > 0;

  Future<String?> _showPendingDialog() async {
    final controller = TextEditingController();
    try {
      final result = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setDialogState) {
              return Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 520),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 30,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ENCABEZADO
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFF7E8),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(22),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFE7B8),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.inventory_2_outlined,
                                color: Color(0xFFB7791F),
                                size: 27,
                              ),
                            ),
                            const SizedBox(width: 13),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Verificación incompleta',
                                    style: TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF263238),
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Existen productos pendientes de validar',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // CONTENIDO
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.pending_actions,
                                    size: 18,
                                    color: Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 5),
                                  const Text(
                                    'PRODUCTOS POR COMPLETAR',
                                    style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.7,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFE8E8),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      '${_pendingProducts.length} pendientes',
                                      style: const TextStyle(
                                        color: Color(0xFFDC2626),

                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 12),

                              ..._pendingProducts.map((p) {
                                final rotary = _verifiedFor('ROTATIVA', p);
                                final definitive = _verifiedFor(
                                  'DEFINITIVA',
                                  p,
                                );

                                final creditVerified =
                                    p.verifiedTotal + _capturedTotal(p);

                                Widget quantityRow({
                                  required String label,
                                  required double expected,
                                  required double verified,
                                }) {
                                  final difference = expected - verified;
                                  final hasPending = difference.abs() > 0.001;

                                  return Container(
                                    margin: const EdgeInsets.only(top: 7),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            label,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF475569),
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${_formatQty(verified)} / ${_formatQty(expected)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF334155),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          constraints: const BoxConstraints(
                                            minWidth: 76,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: hasPending
                                                ? const Color(0xFFFFE8E8)
                                                : const Color(0xFFDCFCE7),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            difference > 0.001
                                                ? 'Faltan ${_formatQty(difference)}'
                                                : difference < -0.001
                                                ? 'Excede ${_formatQty(difference.abs())}'
                                                : 'Completo',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: hasPending
                                                  ? const Color(0xFFDC2626)
                                                  : const Color(0xFF15803D),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(13),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    border: Border.all(
                                      color: const Color(0xFFE2E8F0),
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEFF6FF),
                                              borderRadius:
                                                  BorderRadius.circular(9),
                                            ),
                                            child: const Icon(
                                              Icons.inventory_2_outlined,
                                              color: Color(0xFF2563EB),
                                              size: 19,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        p.partNumberCode,
                                                        style: const TextStyle(
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: Color(
                                                            0xFF1E293B,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    IconButton(
                                                      tooltip: 'Copiar código',
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                      constraints:
                                                          const BoxConstraints(
                                                            minWidth: 34,
                                                            minHeight: 34,
                                                          ),
                                                      padding: EdgeInsets.zero,
                                                      icon: const Icon(
                                                        Icons.copy_rounded,
                                                        size: 17,
                                                        color: Color(
                                                          0xFF2563EB,
                                                        ),
                                                      ),
                                                      onPressed: () async {
                                                        await Clipboard.setData(
                                                          ClipboardData(
                                                            text: p
                                                                .partNumberCode,
                                                          ),
                                                        );

                                                        ScaffoldMessenger.of(
                                                          context,
                                                        ).showSnackBar(
                                                          const SnackBar(
                                                            content: Text(
                                                              'Código copiado al portapapeles',
                                                            ),
                                                            duration: Duration(
                                                              seconds: 2,
                                                            ),
                                                            behavior:
                                                                SnackBarBehavior
                                                                    .floating,
                                                          ),
                                                        );
                                                      },
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  p.description,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: Color(0xFF64748B),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),

                                      const SizedBox(height: 10),

                                      if (p.isCreditNote)
                                        quantityRow(
                                          label: 'Nota de crédito',
                                          expected: p.expectedTotal,
                                          verified: creditVerified,
                                        )
                                      else ...[
                                        quantityRow(
                                          label: 'Rotativa',
                                          expected: p.expectedRotary,
                                          verified: rotary,
                                        ),
                                        quantityRow(
                                          label: 'Definitiva',
                                          expected: p.expectedDefinitive,
                                          verified: definitive,
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),

                              const SizedBox(height: 5),

                              // COMENTARIO
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.edit_note,
                                          size: 19,
                                          color: Color(0xFF475569),
                                        ),
                                        const SizedBox(width: 7),
                                        const Text(
                                          'Motivo del cierre',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF334155),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Text(
                                          '*',
                                          style: TextStyle(
                                            color: Colors.red,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 9),
                                    TextField(
                                      controller: controller,
                                      maxLines: 3,
                                      minLines: 3,
                                      onChanged: (_) => setDialogState(() {}),
                                      decoration: InputDecoration(
                                        hintText: 'Explica por qué se cerrará el vale con productos pendientes...',
                                        hintStyle: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF94A3B8),
                                        ),
                                        filled: true,
                                        fillColor: Colors.white,
                                        contentPadding: const EdgeInsets.all(
                                          12,
                                        ),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFFCBD5E1),
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFFCBD5E1),
                                          ),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          borderSide: const BorderSide(
                                            color: Color(0xFF2563EB),
                                            width: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    const Text(
                                      'Es obligatorio indicar el motivo para continuar.',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // BOTONES
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(ctx),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                ),
                                child: const Text('Regresar'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: FilledButton.icon(
                                onPressed: controller.text.trim().isEmpty
                                    ? null
                                    : () => Navigator.pop(
                                        ctx,
                                        controller.text.trim(),
                                      ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF2563EB),
                                  disabledBackgroundColor: const Color(
                                    0xFFCBD5E1,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Confirmar cierre',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
      return result;
    } finally {
      // El controller no se libera aquí a propósito: el diálogo aún puede
      // estar animando su cierre y disponerlo causaría errores.
    }
  }

  /*  Future<void> _finishVoucher() async {
    // TRUE = existen productos pendientes.
    // FALSE = todos los productos están verificados.
    final canFinish = _pendingCount > 0;

    String comment = '';

    // Si hay productos faltantes, solicitar confirmación y comentario.
    if (canFinish) {
      final result = await _showPendingDialog();

      // El usuario canceló.
      if (result == null || !mounted) return;

      comment = result.trim();

      // El comentario es obligatorio cuando existen pendientes.
      if (comment.isEmpty) {
        toast(
          context,
          'Comentario obligatorio',
          'Debes indicar por qué cierras el vale con productos faltantes.',
          Icons.warning_amber_rounded,
          AppColors.pending,
        );
        return;
      }
    }

    if (!mounted) return;

    setState(() => _finishing = true);

    final result = await VerificationService().finishVoucher(
      asnId: _v.asnId,
      canFinish: canFinish,
      reason: canFinish ? comment : '',
    );

    if (!mounted) return;

    setState(() => _finishing = false);

    if (result['success'] == true) {
      toast(
        context,
        'Vale cerrado',
        'La verificación se finalizó correctamente.',
        Icons.check_circle,
        AppColors.pass,
      );

      Navigator.pop(context, true);
    } else {
      toast(
        context,
        'No se pudo cerrar el vale',
        '${result['message'] ?? 'Intenta de nuevo.'}',
        Icons.error_outline,
        AppColors.red,
      );
    }
  } */

  Future<void> _finishVoucher() async {
    // La validación se realiza contra ExpectedLines.
    // TRUE = existen cantidades pendientes.
    // FALSE = todas las líneas están verificadas.
    final hasPending = _v.pendingLineCount > 0;

    String comment = '';

    // Si existen cantidades pendientes, solicitar confirmación.
    if (hasPending) {
      final result = await _showPendingDialog();

      // El usuario canceló.
      if (result == null || !mounted) return;

      comment = result.trim();

      // El comentario es obligatorio.
      if (comment.isEmpty) {
        toast(
          context,
          'Comentario obligatorio',
          'Debes indicar por qué cierras el vale con productos faltantes.',
          Icons.warning_amber_rounded,
          AppColors.pending,
        );
        return;
      }
    }

    if (!mounted) return;

    setState(() => _finishing = true);

    try {
      final result = await VerificationService().finishVoucher(
        asnId: _v.asnId,
        canFinish: hasPending,
        reason: hasPending ? comment : '',
      );

      if (!mounted) return;

      if (result['success'] == true) {
        toast(
          context,
          'Vale cerrado',
          'La verificación se finalizó correctamente.',
          Icons.check_circle,
          AppColors.pass,
        );

        Navigator.pop(context, true);
      } else {
        toast(
          context,
          'No se pudo cerrar el vale',
          '${result['message'] ?? 'Intenta de nuevo.'}',
          Icons.error_outline,
          AppColors.red,
        );
      }
    } catch (e) {
      if (!mounted) return;

      toast(
        context,
        'Error al cerrar el vale',
        'Ocurrió un problema al finalizar la verificación.',
        Icons.error_outline,
        AppColors.red,
      );
    } finally {
      if (mounted) {
        setState(() => _finishing = false);
      }
    }
  }

  // ═════════════════════════ UI ═════════════════════════

  @override
  Widget build(BuildContext context) {
    final warn =
        (widget.thermoTemp ?? 0) > 4.0 || (widget.productTemp ?? 0) > 4.0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            const AppHeader(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  _headerCompact(warn),
                  const SizedBox(height: 10),
                  const Text(
                    'SELECCIONE MODO DE AUDITORÍA',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.grayDark,
                      letterSpacing: .6,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _modeBtn(
                            'ROTATIVA',
                            Icons.autorenew,
                            AppColors.blue,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _modeBtn(
                            'DEFINITIVA',
                            Icons.shield_outlined,
                            AppColors.red,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Solo aparece si la respuesta trae productos de Nota de Crédito.
                  if (_creditNoteProducts.isNotEmpty) ...[
                    _creditNoteCard(),
                    const SizedBox(height: 12),
                  ],
                  _skuCard(),
                  if (_product != null) ...[
                    const SizedBox(height: 12),
                    _policyCard(),
                  ],
                  const SizedBox(height: 12),
                  _qtyCard(),
                  if (_mode == 'DEFINITIVA') ...[
                    const SizedBox(height: 8),
                    _motivoCard(),
                    const SizedBox(height: 8),
                    _photoCard(),
                  ],
                  /*   if (_records.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _capturesCard(),
                  ], */
                  if (kShowExpectedQuantities) ...[
                    const SizedBox(height: 12),
                    _expectedSummaryCard(),
                  ],
                ],
              ),
            ),
            _bottomBar(),
          ],
        ),
      ),
    );
  }

  // ── Encabezado compacto (reemplaza topRow + timerBar + infoCard) ──
  Widget _headerCompact(bool warn) {
    final tempColor = warn ? AppColors.pending : AppColors.grayDark;
    return card(
      accent: true,
      pad: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Column(
        children: [
          Row(
            children: [
              InkWell(
                onTap: () => Navigator.pop(context),
                child: const Row(
                  children: [
                    Icon(Icons.arrow_back, size: 14, color: AppColors.red),
                    SizedBox(width: 3),
                    Text(
                      'Salir',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.grayDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Vale ${_v.voucherId}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    color: AppColors.blue,
                  ),
                ),
              ),
              const Icon(Icons.timer_outlined, size: 14, color: AppColors.blue),
              const SizedBox(width: 3),
              Text(
                _dur(_elapsed()),
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  color: AppColors.blue,
                ),
              ),
              InkWell(
                onTap: () => setState(() => _infoOpen = !_infoOpen),
                child: Icon(
                  _infoOpen ? Icons.expand_less : Icons.expand_more,
                  size: 20,
                  color: AppColors.grayText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.thermostat, size: 13, color: tempColor),
              const SizedBox(width: 2),
              Text(
                'Thermo ${_tempText(widget.thermoTemp)}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: tempColor,
                ),
              ),
              if (widget.productTemp != null) ...[
                const SizedBox(width: 8),
                Text(
                  'Prod ${_tempText(widget.productTemp)}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: tempColor,
                  ),
                ),
              ],
              if (warn) ...[
                const SizedBox(width: 6),
                const Text(
                  '⚠️ > 4.0°C',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF78350F),
                  ),
                ),
              ],
              const Spacer(),
              InkWell(
                onTap: () => showFreshnessSheet(context),
                child: const Row(
                  children: [
                    Icon(Icons.rule, size: 13, color: AppColors.blue),
                    SizedBox(width: 2),
                    Text(
                      'FRESCURA',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: AppColors.blue,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_infoOpen) ...[
            const SizedBox(height: 6),
            _dataRow('RUTA:', _v.route),
            _dataRow('OPERADOR:', _v.operator),
            _dataRow('UBICACIÓN:', widget.locationName, last: true),
          ],
        ],
      ),
    );
  }

  Widget _dataRow(String k, String v, {bool last = false}) => Container(
    padding: const EdgeInsets.only(bottom: 3, top: 2),
    decoration: BoxDecoration(
      border: last
          ? null
          : const Border(bottom: BorderSide(color: AppColors.graySoft)),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          k,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.grayText,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            v,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppColors.grayDeep,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _modeBtn(String m, IconData icon, Color color) {
    final sel = _mode == m;
    return GestureDetector(
      onTap: () => setState(() {
        _mode = m;
        _eMotivo = null;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: sel ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: sel ? Colors.white : AppColors.grayDark,
            ),
            const SizedBox(width: 4),
            Text(
              m,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: sel ? Colors.white : AppColors.grayDark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String t, IconData i, bool sel, Color c, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: sel ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Icon(i, size: 11, color: sel ? c : AppColors.grayText),
              const SizedBox(width: 3),
              Text(
                t,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: sel ? c : AppColors.grayText,
                ),
              ),
            ],
          ),
        ),
      );

  // ── Card de Nota de Crédito: solo se dibuja si hay productos NC ──
  // Mantiene la verificación a ciegas: no muestra cantidades, solo si ya
  // se capturó algo de ese producto. Al tocar uno, lo selecciona.

  Widget _creditNoteCard() {
    final list = _creditNoteProducts;

    if (list.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F3FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF8B5CF6), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.receipt_long,
                color: Color(0xFF7C3AED),
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'NOTAS DE CRÉDITO',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF6D28D9),
                    letterSpacing: .5,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE9FE),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${list.length} productos',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF6D28D9),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 5),

          const Text(
            'Productos correspondientes a devoluciones o notas de crédito. '
            'Se verifican independientemente del vale normal.',
            style: TextStyle(fontSize: 10, color: Color(0xFF6B5B85)),
          ),

          const SizedBox(height: 10),

          for (final p in list)
            Builder(
              builder: (_) {
                final selected = _product != null && _same(_product!, p);

                final verified = p.verifiedTotal + _capturedTotal(p);

                final complete = _matchesExpected(p.expectedTotal, verified);

                return InkWell(
                  onTap: () => _select(p),
                  borderRadius: BorderRadius.circular(9),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: selected ? const Color(0xFFEDE9FE) : Colors.white,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: selected
                            ? const Color(0xFF7C3AED)
                            : const Color(0xFFDDD6FE),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.assignment_return_outlined,
                          color: Color(0xFF7C3AED),
                          size: 21,
                        ),
                        const SizedBox(width: 9),

                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.grayDeep,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'SKU: ${p.partNumberCode}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontFamily: 'monospace',
                                  color: AppColors.grayText,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                complete
                                    ? 'Verificación completa'
                                    : 'Pendiente de verificar',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: complete
                                      ? AppColors.pass
                                      : AppColors.pending,
                                ),
                              ),
                            ],
                          ),
                        ),

                        Icon(
                          complete
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: complete
                              ? AppColors.pass
                              : const Color(0xFF8B5CF6),
                          size: 19,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // ── SKU: escanear / digitar (por descripción) ──
  Widget _skuCard() => card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            label('SKU DEL PRODUCTO', req: true),
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: AppColors.graySoft,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  _pill(
                    'Escanear',
                    Icons.qr_code_scanner,
                    _scanMode,
                    AppColors.blue,
                    () => setState(() => _scanMode = true),
                  ),
                  _pill(
                    'Digitar',
                    Icons.keyboard,
                    !_scanMode,
                    AppColors.red,
                    () {
                      setState(() => _scanMode = false);
                      _skuF.requestFocus();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _sku,
                focusNode: _skuF,
                textCapitalization: _scanMode
                    ? TextCapitalization.characters
                    : TextCapitalization.none,
                keyboardType: _scanMode
                    ? TextInputType.visiblePassword
                    : TextInputType.text,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _lookup(),
                onChanged: (v) {
                  setState(() {
                    _eSku = null;
                    _product = null;
                  });
                  // Escaneo: busca solo con un código de barras completo.
                  if (_scanMode &&
                      RegExp(r'^\d{12,14}$').hasMatch(v.trim()) &&
                      _v.products.any((p) => p.matches(v))) {
                    _lookup();
                  }
                },
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
                decoration: deco(
                  dense: true,
                  hint: _scanMode
                      ? 'Escanear SKU de Lácteos...'
                      : 'Digitar SKU, UPC o descripción...',
                  error: _eSku,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.grayDeep,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: _scanMode ? _scan : _lookup,
              icon: Icon(
                _scanMode ? Icons.qr_code_scanner : Icons.check,
                size: 16,
                color: _scanMode ? AppColors.red : Colors.white,
              ),
              label: Text(
                _scanMode ? 'Capturar' : 'Buscar',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (_suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                for (final sp in _suggestions)
                  InkWell(
                    onTap: () => _pick(sp),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            sp.isCreditNote
                                ? Icons.receipt_long
                                : Icons.inventory_2_outlined,
                            size: 14,
                            color: AppColors.blue,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sp.description,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.grayDeep,
                                  ),
                                ),
                                Text(
                                  'SKU: ${sp.partNumberCode} · UPC: ${sp.barCode}${sp.isCreditNote ? ' · NC' : ''}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontFamily: 'monospace',
                                    color: AppColors.grayText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (_product != null && _product!.isCreditNote)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.blueLight,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.blue),
            ),
            child: const Row(
              children: [
                Icon(Icons.receipt_long, size: 14, color: AppColors.blue),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Este producto pertenece a una NOTA DE CRÉDITO.',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.blue,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_product != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.graySoft,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'DESCRIPCIÓN DEL PRODUCTO',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: AppColors.blue,
                    letterSpacing: .6,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _product!.description,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.grayDeep,
                  ),
                ),
                Text(
                  'UPC: ${_product!.barCode} · SKU: ${_product!.partNumberCode}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontFamily: 'monospace',
                    color: AppColors.grayText,
                  ),
                ),
              ],
            ),
          ),
        if (_product != null) _scannedNotice(),
        if (kShowExpectedQuantities && _product != null) ..._expectedBlock(),
      ],
    ),
  );

  // ── Aviso: el producto ya fue escaneado/capturado (sin revelar esperados) ──
  Widget _scannedNotice() {
    final p = _product!;
    final rot = _captured('ROTATIVA', p);
    final def = _captured('DEFINITIVA', p);
    if (rot <= 0 && def <= 0) return const SizedBox.shrink();
    final parts = [
      if (rot > 0) 'ROTATIVA ${fmtQty(rot)}',
      if (def > 0) 'DEFINITIVA ${fmtQty(def)}',
    ];
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFCD34D)),
      ),
      child: Text(
        '⚠️ Este producto ya fue escaneado · ${parts.join(' · ')}. '
        'Si capturas de nuevo, la cantidad se sumará.',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Color(0xFF78350F),
        ),
      ),
    );
  }

  // ── Esperado / capturado / por contar en ROTATIVA y DEFINITIVA ──
  // Solo con kShowExpectedQuantities = true (depuración).
  List<Widget> _expectedBlock() {
    final p = _product!;

    Widget cell(String m, Color color) {
      final exp = p.expectedFor(m);
      final got = _captured(m, p);
      final pend = exp > got ? exp - got : 0.0;
      final sel = _mode == m;
      final complete = _done(got, exp) && exp > 0;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: sel ? color.withOpacity(.08) : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: sel ? color : AppColors.border,
              width: sel ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                m,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: color,
                  letterSpacing: .5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Esperado: ${fmtQty(exp)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.grayDeep,
                ),
              ),
              Text(
                'Capturado: ${fmtQty(got)}',
                style: const TextStyle(fontSize: 11, color: AppColors.grayDark),
              ),
              Text(
                complete ? 'Completo ✓' : 'Por contar: ${fmtQty(pend)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: complete ? AppColors.pass : AppColors.pending,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final gotNow = _captured(_mode, p);
    final expNow = p.expectedFor(_mode);
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            cell('ROTATIVA', AppColors.blue),
            const SizedBox(width: 8),
            cell('DEFINITIVA', AppColors.red),
          ],
        ),
      ),
      if (gotNow > 0)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFFCD34D)),
          ),
          child: Text(
            _done(gotNow, expNow)
                ? '⚠️ Este SKU ya completó lo esperado en $_mode (${fmtQty(gotNow)} de ${fmtQty(expNow)}).'
                : '⚠️ Este SKU ya tiene ${fmtQty(gotNow)} registradas en $_mode (faltan ${fmtQty(expNow - gotNow)}).',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF78350F),
            ),
          ),
        ),
    ];
  }

  // ── Política de frescura (Tradicional): solo informativa y compacta ──
  Widget _policyCard() {
    final rule = findFreshnessRule(_product!.description);
    String d(int? n) => n == null ? '—' : '${n}d';

    Widget stat(String t, String v) => Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            v,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: AppColors.grayDeep,
            ),
          ),
          Text(
            t,
            style: const TextStyle(fontSize: 7, color: AppColors.grayText),
          ),
        ],
      ),
    );

    return InkWell(
      onTap: () => showFreshnessSheet(context, focus: rule),
      borderRadius: BorderRadius.circular(10),
      child: card(
        pad: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.rule, size: 12, color: AppColors.blue),
                const SizedBox(width: 5),
                const Expanded(
                  child: Text(
                    'POLÍTICA DE FRESCURA',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      color: AppColors.blue,
                      letterSpacing: .3,
                    ),
                  ),
                ),
                Text(
                  'VER TABLA',
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                    color: AppColors.blue.withOpacity(.8),
                  ),
                ),
                const SizedBox(width: 3),
                const Icon(
                  Icons.chevron_right,
                  size: 13,
                  color: AppColors.blue,
                ),
              ],
            ),
            if (rule != null) ...[
              const SizedBox(height: 4),
              Text(
                '${rule.category} · ${rule.product}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9, color: AppColors.grayText),
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  stat('ANAQUEL', d(rule.shelfLife)),
                  stat('MÍN. RECIBO', d(rule.minReceipt)),
                  stat(
                    'RETIRO PDV',
                    rule.retirePlus == null
                        ? '—'
                        : '+${rule.retirePlus}/−${rule.retireMax}',
                  ),
                  stat('VIDA PDV', d(rule.pdvTrad)),
                ],
              ),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 3),
                child: Text(
                  'Toca para consultar la tabla',
                  style: TextStyle(fontSize: 9, color: AppColors.grayText),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _qtyCard() => card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: 'CANTIDAD ',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: AppColors.grayDark,
            ),
            children: const [
              TextSpan(
                text: '(admite decimales, ej. 3.5)',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.normal,
                  color: AppColors.grayText,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: _qty,
          focusNode: _qtyF,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            LengthLimitingTextInputFormatter(8),
          ],
          onChanged: (_) => setState(() => _eQty = null),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.grayDeep,
          ),
          decoration: deco(dense: true, hint: '0', error: _eQty),
        ),
      ],
    ),
  );

  Widget _motivoCard() => card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label('SELECCIONE MOTIVO DEFINITIVA', req: true),
        const SizedBox(height: 4),

        DropdownButtonFormField<int>(
          value: _motivo,
          isExpanded: true,

          hint: Text(
            _loadingCategories
                ? 'Cargando categorías...'
                : _categoriesError != null
                ? 'Error al cargar categorías'
                : '-- Selecciona motivo --',
            style: const TextStyle(fontSize: 12),
          ),

          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.grayDeep,
          ),

          items: _categories.map((category) {
            return DropdownMenuItem<int>(
              value: category.categoryId,
              child: Text(
                category.categoryName,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),

          onChanged: _loadingCategories || _categoriesError != null
              ? null
              : (value) {
                  setState(() {
                    _motivo = value;
                    _eMotivo = null;
                  });
                },

          decoration: deco(dense: true, error: _eMotivo),
        ),

        if (_categoriesError != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  _categoriesError!,
                  style: const TextStyle(fontSize: 11, color: Colors.red),
                ),
              ),
              TextButton(
                onPressed: _loadCategories,
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _photoCard() => card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        label('OPCIÓN PARA COLOCAR FOTOGRAFÍA'),
        const SizedBox(height: 4),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _takePhoto,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.grayMedium, width: 1.5),
            ),
            child: _photo && _photoFile != null
                ? Center(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            _photoFile!,
                            width: 110,
                            height: 80,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: -8,
                          right: -8,
                          child: InkWell(
                            onTap: () => setState(() {
                              _photo = false;
                              _photoFile = null;
                            }),
                            child: const CircleAvatar(
                              radius: 10,
                              backgroundColor: AppColors.red,
                              child: Icon(
                                Icons.close,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : const Column(
                    children: [
                      Icon(
                        Icons.photo_camera,
                        size: 18,
                        color: AppColors.grayDark,
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Adjuntar Fotografía',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.grayDark,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    ),
  );

  // ── Lo que el auditor ha capturado (sin esperados ni diferencias) ──
  // Actualmente desactivado en build(); se deja por si se quiere reactivar.
  // ignore: unused_element
  Widget _capturesCard() => card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CAPTURAS REGISTRADAS (${_records.length})',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppColors.blue,
            letterSpacing: .5,
          ),
        ),
        const SizedBox(height: 6),
        for (final r in _records.reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.product.description,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.grayDeep,
                        ),
                      ),
                      Text(
                        '${r.mode} · ${fmtQty(r.qty)}${r.isCreditNote ? ' · NC' : ''}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.grayText,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _records.remove(r)),
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AppColors.grayText,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  // Solo con kShowExpectedQuantities = true (depuración).
  Widget _expectedSummaryCard() => card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'RESUMEN DEL VALE (DEPURACIÓN)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: AppColors.red,
          ),
        ),
        const SizedBox(height: 6),
        for (final p in _v.products)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              p.isCreditNote
                  ? '${p.description} [NC]\n'
                        'TOTAL ${fmtQty(_capturedTotal(p))}/${fmtQty(p.expectedTotal)}'
                  : '${p.description}\n'
                        'ROT ${fmtQty(_captured('ROTATIVA', p))}/${fmtQty(p.rotary)}   '
                        'DEF ${fmtQty(_captured('DEFINITIVA', p))}/${fmtQty(p.definitive)}',
              style: const TextStyle(fontSize: 11),
            ),
          ),
      ],
    ),
  );

  Widget _bottomBar() => Container(
    decoration: const BoxDecoration(
      color: Color(0xFFF8FAFC),
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    padding: EdgeInsets.fromLTRB(
      14,
      10,
      14,
      MediaQuery.of(context).padding.bottom + 10,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.grayDark,
                  side: const BorderSide(color: AppColors.grayMedium),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _saving ? null : _clear,
                icon: const Icon(
                  Icons.delete_outline,
                  size: 16,
                  color: AppColors.grayText,
                ),
                label: const Text(
                  'LIMPIAR',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.blue,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: (_saving || _finishing) ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save, size: 16, color: AppColors.red),
                label: const Text(
                  'GUARDAR',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _canFinish
                  ? AppColors.red
                  : AppColors.grayMedium,
              foregroundColor: _canFinish ? Colors.white : AppColors.grayDark,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: (_finishing || _saving) ? null : _finishVoucher,
            icon: _finishing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    _canFinish ? Icons.task_alt : Icons.lock_outline,
                    size: 16,
                  ),
            label: const Text(
              'CERRAR VALE',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    ),
  );
}
