import 'dart:async';

import 'package:audit_tool/AppHeaderScreen.dart';
import 'package:audit_tool/api_connect_lala/coupon_change.dart'
    show card, label, deco, toast;
import 'package:audit_tool/api_connect_lala/freshness_table.dart';
import 'package:audit_tool/api_connect_lala/verification_models.dart';
import 'package:audit_tool/api_connect_lala/voucher_capture_screen.dart';
import 'package:audit_tool/core/theme/app_theme.dart';
import 'package:audit_tool/models/location_model.dart';
import 'package:audit_tool/services/verification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// PANTALLA 2 (versión API).
/// - Vale NUEVO: ubicación + temperaturas + INICIAR VERIFICACIÓN.
/// - Vale YA INICIADO (StatusId IP / AsnData con datos): muestra los datos
///   que devolvió la API en formato COMPACTO (ubicación, temp. thermo y temp.
///   producto incluidas), sin botón de iniciar, y permite CONTINUAR.
class VoucherStartScreen extends StatefulWidget {
  final VoucherInfo voucher;
  const VoucherStartScreen({super.key, required this.voucher});

  @override
  State<VoucherStartScreen> createState() => _VoucherStartScreenState();
}

class _VoucherStartScreenState extends State<VoucherStartScreen> {
  final _service = VerificationService();
  final _thermo = TextEditingController(); // Temperature (camión)
  final _product = TextEditingController(); // Produc_tempertaure

  List<AuditLocation> _locations = [];
  AuditLocation? _selected;

  bool _loadingLocations = false;
  bool _starting = false;
  String? _locationsError, _eLocation, _eThermo, _eProduct;

  DateTime? _startedAt;
  Timer? _ticker;

  VoucherInfo get _v => widget.voucher;
  // Solo en IP (DESCARGANDO) se puede iniciar/continuar la verificación.
  bool get _alreadyStarted => _v.canVerify && _v.isStarted;
  bool get _started => _startedAt != null;

  @override
  void initState() {
    super.initState();
    // Otros estatus: pantalla informativa, sin ticker ni catálogo.
    if (!_v.canVerify) return;
    if (_alreadyStarted) {
      // Datos reales que ya existen en el servidor (AsnData).
      _startedAt = _v.startTime ?? DateTime.now();
      if (_v.asnTemperature != null) {
        _thermo.text = _v.asnTemperature!.toStringAsFixed(1);
      }
      if (_v.asnProductTemperature != null) {
        _product.text = _v.asnProductTemperature!.toStringAsFixed(1);
      }
      _startTicker();
    } else {
      _loadLocations();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _thermo.dispose();
    _product.dispose();
    super.dispose();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  // ── GET /v1/catalogs/locations ──
  Future<void> _loadLocations() async {
    setState(() {
      _loadingLocations = true;
      _locationsError = null;
    });
    final r = await _service.getVerificationLocations();
    if (!mounted) return;

    setState(() {
      _loadingLocations = false;
      if (r['success'] == true) {
        _locations = List<AuditLocation>.from(r['data'] as List);
        if (_locations.isEmpty) _locationsError = 'No hay ubicaciones.';
      } else {
        _locationsError = r['message']?.toString();
        _locations = [];
      }
    });
  }

  double? _parse(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  String? _vTemp(TextEditingController c) {
    if (c.text.trim().isEmpty) return 'Ingresa la temperatura.';
    final v = _parse(c);
    if (v == null) return 'Valor no numérico (Ej. 4.5).';
    if (v < -30 || v > 40) return 'Fuera de rango (-30 a 40 °C).';
    return null;
  }

  // ── Ir a la captura de productos ──
  void _goCapture() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => VoucherCaptureScreen(
          voucher: _v,
          locationName: _alreadyStarted
              ? (_v.door.isEmpty ? '-' : _v.door)
              : (_selected?.name ?? '-'),
          thermoTemp: _alreadyStarted ? _v.asnTemperature : _parse(_thermo),
          // Ya iniciado: la API devuelve AsnData.TemperatureProd.
          productTemp: _alreadyStarted
              ? _v.asnProductTemperature
              : _parse(_product),
          startedAt: _startedAt ?? DateTime.now(),
        ),
      ),
    );
  }

  // ── POST /v1/verification/start-voucher ──
  Future<void> _start() async {
    if (!_v.canVerify || _starting || _started) return;
    setState(() {
      _eLocation = _selected == null ? 'Selecciona una ubicación.' : null;
      _eThermo = _vTemp(_thermo);
      _eProduct = _vTemp(_product);
    });
    if (_eLocation != null || _eThermo != null || _eProduct != null) {
      toast(
        context,
        'Atención',
        'Completa los datos requeridos.',
        Icons.warning_amber_rounded,
        AppColors.pending,
      );
      return;
    }
    if (_v.asnId.isEmpty) {
      toast(
        context,
        'Error',
        'El vale no trae AsnId.',
        Icons.error_outline,
        AppColors.red,
      );
      return;
    }

    setState(() => _starting = true);
    final r = await _service.startVoucher(
      asnId: _v.asnId,
      locationId: _selected!.id,
      temperature: _parse(_thermo)!,
      productTemperature: _parse(_product)!,
    );
    if (!mounted) return;

    if (r['success'] != true) {
      setState(() => _starting = false);
      toast(
        context,
        'No se pudo iniciar',
        r['message']?.toString() ?? 'Error al iniciar la verificación.',
        Icons.error_outline,
        AppColors.red,
      );
      return;
    }

    setState(() {
      _starting = false;
      _startedAt =
          DateTime.now(); // inicio local; el servidor lo guarda en AsnData
    });
    toast(
      context,
      'Verificación iniciada',
      'Vale ${_v.voucherId} en curso.',
      Icons.check_circle_outline,
      AppColors.pass,
    );
    _goCapture();
  }

  // ═════════════════════════ UI ═════════════════════════

  String _two(int n) => n.toString().padLeft(2, '0');
  String _hora(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
  String _dur(Duration d) =>
      '${_two(d.inHours)}:${_two(d.inMinutes.remainder(60))}:${_two(d.inSeconds.remainder(60))}';
  String _tempText(double? v) => v == null ? '—' : '${v.toStringAsFixed(1)} °C';

  Widget _timerBar() {
    final st = _startedAt!;
    final elapsed = DateTime.now().difference(st);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.blueLight,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule, size: 14, color: AppColors.blue),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Inicio ${_hora(st)}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.grayDark,
              ),
            ),
          ),
          const Icon(Icons.timer_outlined, size: 14, color: AppColors.blue),
          const SizedBox(width: 4),
          Text(
            _dur(elapsed.isNegative ? Duration.zero : elapsed),
            style: const TextStyle(
              fontSize: 13,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w800,
              color: AppColors.blue,
            ),
          ),
        ],
      ),
    );
  }

  Widget _info(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(
            k,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.grayText,
            ),
          ),
        ),
        Expanded(
          child: Text(
            v,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.grayDeep,
            ),
          ),
        ),
      ],
    ),
  );

  // Celda de la rejilla: etiqueta pequeña arriba, valor abajo.
  Widget _cell(String k, String v) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          k,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            color: AppColors.grayText,
            letterSpacing: .5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          v,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppColors.grayDeep,
          ),
        ),
      ],
    ),
  );

  // Recuadro de temperatura (ámbar si supera 4.0 °C).
  Widget _tempTile(String title, IconData icon, double? t) {
    final hot = (t ?? 0) > 4.0;
    const hotText = Color(0xFF78350F);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: hot ? const Color(0xFFFFFBEB) : AppColors.graySoft,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: hot ? const Color(0xFFFCD34D) : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: hot ? hotText : AppColors.red),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: AppColors.grayText,
                      letterSpacing: .5,
                    ),
                  ),
                  Text(
                    _tempText(t),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: hot ? hotText : AppColors.grayDeep,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Datos informativos COMPACTOS (vale ya iniciado) ──
  // Misma estructura de antes (título + secciones), pero en rejilla.
  Widget _compactInfoCard(bool warn) => card(
    accent: true,
    pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'DATA INFORMATIVA DEL VIAJE',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppColors.grayText,
                letterSpacing: .8,
              ),
            ),
            InkWell(
              onTap: () => showFreshnessSheet(context),
              child: const Row(
                children: [
                  Icon(Icons.rule, size: 14, color: AppColors.blue),
                  SizedBox(width: 3),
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
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cell('RUTA', _v.route),
            const SizedBox(width: 10),
            _cell('OPERADOR', _v.operator),
          ],
        ),
        const Divider(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _cell('UBICACIÓN', _v.door.isEmpty ? '-' : _v.door),
            const SizedBox(width: 10),
            _cell('PRODUCTOS', '${_v.productCount}'),
            const SizedBox(width: 10),
            _cell('ESTATUS', _v.statusName.isEmpty ? '-' : _v.statusName),
          ],
        ),
        const Divider(height: 16),
        Row(
          children: [
            _tempTile('TEMP. THERMO', Icons.ac_unit, _v.asnTemperature),
            const SizedBox(width: 8),
            _tempTile(
              'TEMP. PRODUCTO',
              Icons.thermostat,
              _v.asnProductTemperature,
            ),
          ],
        ),
        if (warn)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              '⚠️ Alerta Cadena de Frío (> 4.0°C)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF78350F),
              ),
            ),
          ),
      ],
    ),
  );

  // ── Datos informativos COMPLETOS (vale nuevo: se capturan ubicación y temps) ──
  Widget _fullInfoCard(bool warn) => card(
    accent: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'DATA INFORMATIVA DEL VIAJE',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppColors.grayText,
                letterSpacing: .8,
              ),
            ),
            InkWell(
              onTap: () => showFreshnessSheet(context),
              child: const Row(
                children: [
                  Icon(Icons.rule, size: 14, color: AppColors.blue),
                  SizedBox(width: 3),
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
        const SizedBox(height: 6),
        _info('RUTA:', _v.route),
        _info('OPERADOR:', _v.operator),
        _info('PRODUCTOS:', '${_v.productCount}'),
        if (_v.statusName.isNotEmpty) _info('ESTATUS:', _v.statusName),
        const Divider(height: 18),
        label('UBICACIÓN', req: true),
        const SizedBox(height: 6),
        _locationSelect(),
        const Divider(height: 18),
        _tempField(
          'TEMP. THERMO',
          'Camión (°C)',
          Icons.ac_unit,
          _thermo,
          _eThermo,
          () => _eThermo = null,
        ),
        const SizedBox(height: 6),
        _tempField(
          'TEMP. PRODUCTO',
          'SKU aleatorio (°C)',
          Icons.thermostat,
          _product,
          _eProduct,
          () => _eProduct = null,
        ),
        if (warn)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFCD34D)),
            ),
            child: const Text(
              '⚠️ Alerta Cadena de Frío (> 4.0°C)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF78350F),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _locationSelect() {
    if (_loadingLocations) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (_locationsError != null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              _locationsError!,
              style: const TextStyle(color: AppColors.red, fontSize: 12),
            ),
          ),
          TextButton.icon(
            onPressed: _loadLocations,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('REINTENTAR'),
          ),
        ],
      );
    }

    return DropdownButtonFormField<int>(
      value: _locations.any((l) => l.id == _selected?.id)
          ? _selected!.id
          : null,
      isExpanded: true,
      decoration: deco(
        hint: 'Selecciona una ubicación',
        error: _eLocation,
        prefix: const Icon(
          Icons.place_outlined,
          size: 18,
          color: AppColors.grayText,
        ),
      ),
      items: _locations.map((l) {
        return DropdownMenuItem<int>(
          value: l.id,
          child: Text(l.name, overflow: TextOverflow.ellipsis),
        );
      }).toList(),
      onChanged: _started
          ? null
          : (id) {
              if (id == null) return;
              setState(() {
                _selected = _locations.firstWhere((l) => l.id == id);
                _eLocation = null;
              });
            },
    );
  }

  Widget _tempField(
    String title,
    String sub,
    IconData icon,
    TextEditingController c,
    String? err,
    VoidCallback clear,
  ) {
    void step(double d) {
      final cur = double.tryParse(c.text.replaceAll(',', '.')) ?? 0;
      setState(() {
        c.text = (cur + d).clamp(-50.0, 100.0).toStringAsFixed(1);
        clear();
      });
    }

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(
        color: err != null ? AppColors.red : AppColors.grayMedium,
        width: 2,
      ),
    );
    return Column(
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: AppColors.red),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.grayDark,
                    ),
                  ),
                  Text(
                    sub,
                    style: const TextStyle(
                      fontSize: 9,
                      color: AppColors.grayText,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 170,
              child: Row(
                children: [
                  IconButton(
                    onPressed: _started ? null : () => step(-0.5),
                    icon: const Icon(Icons.remove_circle_outline),
                    color: AppColors.grayDeep,
                  ),
                  Expanded(
                    child: TextField(
                      controller: c,
                      enabled: !_started,
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]')),
                      ],
                      onChanged: (_) => setState(clear),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.grayDeep,
                      ),
                      decoration: deco(
                        dense: true,
                        suffixText: '°C',
                      ).copyWith(border: border, enabledBorder: border),
                    ),
                  ),
                  IconButton(
                    onPressed: _started ? null : () => step(0.5),
                    icon: const Icon(Icons.add_circle_outline),
                    color: AppColors.grayDeep,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (err != null)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                err,
                style: const TextStyle(fontSize: 10, color: AppColors.red),
              ),
            ),
          ),
      ],
    );
  }

  // ═══════════ MODO INFORMATIVO (estatus distinto de IP) ═══════════

  // Número sin ceros sobrantes: 24.00 → 24, 9.50 → 9.5
  String _n(double v) =>
      v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  String _fecha(DateTime? d) =>
      d == null ? '—' : '${_two(d.day)}/${_two(d.month)}/${d.year} ${_hora(d)}';

  Color _statusColor() {
    switch (_v.statusId.trim().toUpperCase()) {
      case 'TR':
        return AppColors.pass;
      case 'CA':
        return AppColors.red;
      case 'PR':
      case 'PG':
        return AppColors.pending;
      default:
        return AppColors.grayText;
    }
  }

  String _statusText() {
    if (_v.statusName.trim().isNotEmpty) return _v.statusName;
    switch (_v.statusId.trim().toUpperCase()) {
      case 'PR':
        return 'PREDESCARGA';
      case 'CA':
        return 'CANCELADO';
      case 'TR':
        return 'DESCARGADO';
      case 'PG':
        return 'PROGRAMADO';
      default:
        return _v.statusId.isEmpty ? '-' : _v.statusId;
    }
  }

  // Duración FIJA (inicio → fin). Nunca usa DateTime.now(), así no corre.
  String _durationText() {
    final d = _v.verificationDuration;
    if (d != null) return _dur(d);
    return _v.startTime == null ? '—' : 'No disponible';
  }

  Widget _statusBanner() {
    final c = _statusColor();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.withOpacity(.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withOpacity(.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 18, color: c),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'ESTATUS: ${_statusText()}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: c,
              ),
            ),
          ),
          const Text(
            'Solo consulta',
            style: TextStyle(fontSize: 10, color: AppColors.grayText),
          ),
        ],
      ),
    );
  }

  Widget _tripCard() {
    final hasTrip = _v.isStarted;
    final warn =
        (_v.asnTemperature ?? 0) > 4.0 || (_v.asnProductTemperature ?? 0) > 4.0;
    return card(
      accent: true,
      pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'DATA INFORMATIVA DEL VIAJE',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: AppColors.grayText,
              letterSpacing: .8,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _cell('RUTA', _v.route),
              const SizedBox(width: 10),
              _cell('OPERADOR', _v.operator),
            ],
          ),
          const Divider(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _cell('UBICACIÓN', _v.door.isEmpty ? '-' : _v.door),
              const SizedBox(width: 10),
              _cell('PRODUCTOS', '${_v.productCount}'),
            ],
          ),
          const Divider(height: 16),
          if (!hasTrip)
            const Text(
              'Este vale aún no tiene una verificación registrada.',
              style: TextStyle(fontSize: 12, color: AppColors.grayText),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _cell('INICIO', _fecha(_v.startTime)),
                const SizedBox(width: 10),
                _cell('FIN', _fecha(_v.endTime)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.timer_outlined,
                  size: 14,
                  color: AppColors.blue,
                ),
                const SizedBox(width: 4),
                const Text(
                  'DURACIÓN  ',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: AppColors.grayText,
                    letterSpacing: .5,
                  ),
                ),
                Text(
                  _durationText(),
                  style: const TextStyle(
                    fontSize: 13,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w800,
                    color: AppColors.blue,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            Row(
              children: [
                _tempTile('TEMP. THERMO', Icons.ac_unit, _v.asnTemperature),
                const SizedBox(width: 8),
                _tempTile(
                  'TEMP. PRODUCTO',
                  Icons.thermostat,
                  _v.asnProductTemperature,
                ),
              ],
            ),
            if (warn)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  '⚠️ Alerta Cadena de Frío (> 4.0°C)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF78350F),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _qtyCell(String k, String v, {Color? color}) => Expanded(
    child: Column(
      children: [
        Text(
          k,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            color: AppColors.grayText,
            letterSpacing: .5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          v,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: color ?? AppColors.grayDeep,
          ),
        ),
      ],
    ),
  );

  Widget _chip(String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: c.withOpacity(.12),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      t,
      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: c),
    ),
  );

  // Desglose: "Rotativa  4 / 4  (dif. 0)"
  Widget _breakdown(String name, double ver, double exp, double variance) {
    final bad = variance.abs() > 0.001;
    final vTxt = '${variance > 0 ? '+' : ''}${_n(variance)}';
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontSize: 11, color: AppColors.grayText),
            ),
          ),
          Text(
            '${_n(ver)} / ${_n(exp)}   (dif. $vTxt)',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: bad ? AppColors.red : AppColors.grayDeep,
            ),
          ),
        ],
      ),
    );
  }

  Widget _lineTile(ExpectedLine l) {
    final unit = l.uom.isEmpty ? '' : ' ${l.uom}';
    final pend = l.remainingTotal > 0.001;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.graySoft,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.description,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.grayDeep,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'SKU ${l.partNumberCode} · UPC ${l.barCode}',
            style: const TextStyle(fontSize: 10, color: AppColors.grayText),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _chip(
                l.isCreditNote ? 'NOTA DE CRÉDITO' : 'RUTA',
                l.isCreditNote ? AppColors.pending : AppColors.blue,
              ),
              if (l.breakdownMismatch)
                _chip('DESGLOSE NO COINCIDE', AppColors.pending),
              if (l.requiresReconciliation)
                _chip('REQUIERE CONCILIACIÓN', AppColors.red),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _qtyCell('ESPERADO', '${_n(l.expectedTotal)}$unit'),
              _qtyCell('VERIFICADO', '${_n(l.verifiedTotal)}$unit'),
              _qtyCell(
                'PENDIENTE',
                '${_n(l.remainingTotal)}$unit',
                color: pend ? AppColors.red : AppColors.pass,
              ),
            ],
          ),
          const Divider(height: 14),
          _breakdown(
            'Rotativa (verif. / esp.)',
            l.verifiedRotary,
            l.expectedRotary,
            l.rotaryVariance,
          ),
          _breakdown(
            'Definitiva (verif. / esp.)',
            l.verifiedDefinitive,
            l.expectedDefinitive,
            l.definitiveVariance,
          ),
        ],
      ),
    );
  }

  Widget _linesCard() => card(
    accent: true,
    pad: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PRODUCTOS DEL VALE (${_v.expectedLines.length})',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: AppColors.grayText,
            letterSpacing: .8,
          ),
        ),
        if (_v.expectedLines.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Sin líneas esperadas.',
              style: TextStyle(fontSize: 12, color: AppColors.grayText),
            ),
          )
        else
          ..._v.expectedLines.map(_lineTile),
      ],
    ),
  );

  Widget _readOnlyScaffold() => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      body: Column(
        children: [
          const AppHeader(),
          Expanded(
            child: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back),
                      ),
                      const Expanded(
                        child: Text(
                          'Consulta de vale',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.blueLight,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          _v.voucherId,
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            color: AppColors.blue,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _statusBanner(),
                  const SizedBox(height: 10),
                  _tripCard(),
                  const SizedBox(height: 10),
                  _linesCard(),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Cualquier estatus distinto de IP es solo informativo.
    if (!_v.canVerify) return _readOnlyScaffold();

    final warn = (_parse(_product) ?? 0) > 4.0 || (_parse(_thermo) ?? 0) > 4.0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            const AppHeader(),
            Expanded(
              child: SafeArea(
                top: false,
                child: ListView(
                  // Más compacto cuando la verificación ya está en proceso.
                  padding: EdgeInsets.all(_alreadyStarted ? 14 : 20),
                  children: [
                    Row(
                      children: [
                        IconButton(
                          visualDensity: _alreadyStarted
                              ? VisualDensity.compact
                              : VisualDensity.standard,
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.arrow_back),
                        ),
                        Expanded(
                          child: Text(
                            _alreadyStarted
                                ? 'Verificación en proceso'
                                : 'Inicio de verificación',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.blueLight,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            _v.voucherId,
                            style: const TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              color: AppColors.blue,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_started) ...[const SizedBox(height: 6), _timerBar()],
                    SizedBox(height: _alreadyStarted ? 8 : 12),
                    if (_alreadyStarted)
                      _compactInfoCard(warn)
                    else
                      _fullInfoCard(warn),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: _alreadyStarted
                          // Ya iniciada: no hay botón de iniciar.
                          ? FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.blue,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _goCapture,
                              icon: const Icon(Icons.fact_check_outlined),
                              label: const Text(
                                'CONTINUAR VERIFICACIÓN',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            )
                          : FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.blue,
                                disabledBackgroundColor: AppColors.grayMedium,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed:
                                  (_starting || _started || _loadingLocations)
                                  ? null
                                  : _start,
                              icon: _starting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.play_arrow),
                              label: Text(
                                _starting
                                    ? 'INICIANDO...'
                                    : 'INICIAR VERIFICACIÓN',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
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
