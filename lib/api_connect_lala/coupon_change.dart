import 'dart:async';

import 'package:audit_tool/%20travel/AvailableVauchersScreen.dart';
import 'package:audit_tool/AppHeaderScreen.dart';
import 'package:audit_tool/api_connect_lala/verification_models.dart';
import 'package:audit_tool/api_connect_lala/voucher_rotary_receipt_screen.dart';
import 'package:audit_tool/api_connect_lala/voucher_start_screen.dart';
import 'package:audit_tool/auth/session.dart';

import 'package:audit_tool/core/theme/app_theme.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audit_tool/services/verification_service.dart';

// ───────── Utilidades UI ─────────
void toast(
  BuildContext c,
  String title,
  String msg,
  IconData icon,
  Color color,
) {
  ScaffoldMessenger.of(c)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.grayDeep,
        duration: const Duration(seconds: 3),
        content: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: Colors.white, size: 16),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    msg,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.grayMedium,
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

InputDecoration deco({
  String? hint,
  String? error,
  Widget? prefix,
  Widget? suffix,
  String? suffixText,
  bool dense = false,
}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(dense ? 8 : 12),
    borderSide: BorderSide(color: c, width: w),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: AppColors.grayText, fontSize: 13),
    errorText: error,
    errorMaxLines: 2,
    prefixIcon: prefix,
    suffixIcon: suffix,
    suffixText: suffixText,
    filled: true,
    fillColor: AppColors.grayLight,
    isDense: dense,
    contentPadding: EdgeInsets.symmetric(
      horizontal: 12,
      vertical: dense ? 10 : 14,
    ),
    border: b(AppColors.grayMedium),
    enabledBorder: b(AppColors.grayMedium),
    focusedBorder: b(AppColors.blue, 2),
    errorBorder: b(AppColors.red, 1.5),
    focusedErrorBorder: b(AppColors.red, 2),
  );
}

Widget card({
  required Widget child,
  EdgeInsets pad = const EdgeInsets.all(12),
  bool accent = false,
}) {
  final box = Container(
    width: double.infinity,
    padding: accent
        ? EdgeInsets.fromLTRB(pad.left + 6, pad.top, pad.right, pad.bottom)
        : pad,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: AppColors.border,
      ), // borde uniforme (requisito de Flutter si hay borderRadius)
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(.04),
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
      ],
    ),
    child: child,
  );
  if (!accent) return box;
  return Stack(
    children: [
      box,
      Positioned(
        left: 0,
        top: 0,
        bottom: 0,
        child: ClipRRect(
          borderRadius: const BorderRadius.horizontal(
            left: Radius.circular(14),
          ),
          child: Container(width: 5, color: AppColors.blue),
        ),
      ),
    ],
  );
}

Widget label(String t, {bool req = false, double size = 12}) => Text.rich(
  TextSpan(
    text: t,
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: AppColors.grayDark,
    ),
    children: [
      if (req)
        const TextSpan(
          text: ' *',
          style: TextStyle(color: AppColors.red),
        ),
    ],
  ),
);

// ───────── PANTALLA 1: Búsqueda de vale ─────────

class CuponsScreen extends StatefulWidget {
  const CuponsScreen({super.key});

  @override
  State<CuponsScreen> createState() => _CuponsScreenState();
}

class _CuponsScreenState extends State<CuponsScreen> {
  final _c = TextEditingController();
  final VerificationService _verificationService = VerificationService();

  String? _err;
  bool _loading = false;

  // Respuesta temporal del API
  Map<String, dynamic>? _voucherData;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_loading) return;

    final v = _c.text.trim().toUpperCase();

    if (v.isEmpty) {
      setState(() => _err = 'Ingresa el número de vale o viaje.');
      toast(
        context,
        'Atención',
        'Revisa el código de vale.',
        Icons.warning_amber_rounded,
        AppColors.pending,
      );
      return;
    }

    setState(() {
      _err = null;
      _loading = true;
      _voucherData = null;
    });

    VoucherInfo? voucher;

    try {
      debugPrint('CONSULTANDO VALE 1: $v');
      final result = await _verificationService.searchVoucher(voucherId: v);

      if (!mounted) return;

      // 1) El servicio respondió con error / vale inexistente.
      if (result['success'] != true) {
        final message =
            result['message']?.toString() ?? 'El vale $v no existe.';
        setState(() => _err = message);
        toast(
          context,
          'Vale no encontrado',
          message,
          Icons.warning_amber_rounded,
          AppColors.pending,
        );
        return;
      }

      // 2) La respuesta no trae data.Voucher.
      final data = result['data'];
      final raw = data is Map<String, dynamic> ? data['Voucher'] : null;

      if (raw is! Map<String, dynamic>) {
        setState(() {
          _err = 'La respuesta del servidor no contiene información del vale.';
        });
        toast(
          context,
          'Respuesta inválida',
          _err!,
          Icons.warning_amber_rounded,
          AppColors.pending,
        );
        return;
      }

      final info = VoucherInfo.fromJson(raw);

      // 3) Sin AsnId no se puede iniciar la verificación.
      if (info.asnId.isEmpty) {
        setState(() => _err = 'El vale no trae AsnId.');
        toast(
          context,
          'Vale incompleto',
          _err!,
          Icons.warning_amber_rounded,
          AppColors.pending,
        );
        return;
      }

      // 4) Sin productos no hay nada que auditar.
      if (info.products.isEmpty) {
        setState(() => _err = 'El vale no tiene productos para auditar.');
        toast(
          context,
          'Vale sin productos',
          _err!,
          Icons.warning_amber_rounded,
          AppColors.pending,
        );
        return;
      }

      debugPrint(
        'VALE CONSULTADO: ${info.voucherId} · ${info.products.length} productos',
      );

      setState(() => _voucherData = raw);
      voucher = info;
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = 'No fue posible consultar el vale.');
      toast(context, 'Error', _err!, Icons.error_outline, AppColors.red);
    } finally {
      // Siempre se libera el botón, aun cuando haya un return arriba.
      if (mounted) setState(() => _loading = false);
    }

    final info = voucher;
    if (info == null || !mounted) return;

    toast(
      context,
      'Vale encontrado',
      'El vale ${info.voucherId} fue consultado correctamente.',
      Icons.check_circle_outline,
      AppColors.pass,
    );

    // Obtener estatus directamente del modelo VoucherInfo.
    final status = info.statusId.trim().toUpperCase();

    // Validar permiso de sesión.
    final hasPermission = SessionStore.hasPermission(
      'verification.start-count-validation',
    );
    print('Estatus del vale: $status');
    print('Usuario tiene permiso: $hasPermission');
    if (status == 'PR' && hasPermission) {
      print('se envia a validacion rotativa lala');
      print('SE envia a la pantalla de VoucherRotaryReceiptScreen');
      print(
        'Se genera el inicio de verificacion ya sea aqui o en ->VoucherRotaryReceiptScreen',
      );
      setState(() => _loading = true);
      final r = await VerificationService().startCountValidation(
        asnId: info.asnId,
      );

      if (!mounted) return;
      setState(() => _loading = false);

      if (r['success'] != true) {
        toast(
          context,
          'No se pudo iniciar',
          r['message']?.toString() ?? 'Error al iniciar la validación.',
          Icons.error_outline,
          AppColors.red,
        );
        return; // No navega si falló
      }
      //Se genera la verificacion por parte de LALA

      // Usuario autorizado: recepción de rotativa.
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VoucherRotaryReceiptScreen(voucher: info),
        ),
      );
    } else {
      print('se envia USUARIOS NORMALES SOLO OCN INICIATIVA');
      // Usuarios sin permiso o vales con otro estatus.
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => VoucherStartScreen(voucher: info)),
      );
    }

    if (!mounted) return;

    setState(() {
      _c.clear();
      _err = null;
      _voucherData = null;
    });
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      body: Column(
        children: [
          const AppHeader(),
          Expanded(
            child: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.blue, Color(0xFF1E3A8A)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ingreso de Operación',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Ingresa el número de vale para iniciar la auditoría de forma inmediata.',
                          style: TextStyle(
                            color: Color(0xFFDBEAFE),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  card(
                    pad: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('INGRESAR VALE / VIAJE', req: true),
                        const SizedBox(height: 6),

                        TextField(
                          controller: _c,
                          enabled: !_loading,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _search(),
                          onChanged: (_) {
                            if (_err != null) {
                              setState(() => _err = null);
                            }
                          },
                          inputFormatters: [
                            TextInputFormatter.withFunction(
                              (o, n) => n.copyWith(text: n.text.toUpperCase()),
                            ),
                            LengthLimitingTextInputFormatter(40),
                          ],
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                          decoration: deco(
                            hint: 'Ej. VALE-8891',
                            error: _err,
                            prefix: const Icon(
                              Icons.receipt_long,
                              size: 18,
                              color: AppColors.grayText,
                            ),
                            suffix: IconButton(
                              icon: const Icon(
                                Icons.cancel,
                                size: 18,
                                color: AppColors.grayText,
                              ),
                              onPressed: _loading
                                  ? null
                                  : () {
                                      setState(() {
                                        _c.clear();
                                        _err = null;
                                        _voucherData = null;
                                      });
                                    },
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.blue,
                              side: const BorderSide(
                                color: AppColors.blueLight,
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _loading
                                ? null
                                : () async {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const AvailableVouchersScreen(),
                                      ),
                                    );

                                    if (mounted) setState(() {});
                                  },
                            icon: const Icon(Icons.view_list_outlined),
                            label: const Text(
                              'VER VALES DISPONIBLES',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.blue,
                              disabledBackgroundColor: AppColors.grayMedium,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _loading ? null : _search,
                            icon: _loading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.search),
                            label: Text(
                              _loading ? 'CONSULTANDO VALE...' : 'BUSCAR VIAJE',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Información temporal del vale consultado
                  if (_voucherData != null) ...[
                    const SizedBox(height: 16),

                    card(
                      accent: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'INFORMACIÓN DEL VALE',
                            style: TextStyle(
                              color: AppColors.blue,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),

                          Text(
                            'Vale: ${_voucherData!['VoucherId'] ?? '-'}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.grayDeep,
                            ),
                          ),
                          Text(
                            'Ruta: ${_voucherData!['RouteName'] ?? '-'}',
                            style: const TextStyle(color: AppColors.grayText),
                          ),
                          Text(
                            'Operador: ${_voucherData!['OperatorName'] ?? '-'}',
                            style: const TextStyle(color: AppColors.grayText),
                          ),
                          Text(
                            'Productos: ${(_voucherData!['Products'] as List?)?.length ?? 0}',
                            style: const TextStyle(color: AppColors.grayText),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),

                  const Center(
                    child: Text(
                      'Audit Tools Mobile - TRAXIÓN',
                      style: TextStyle(
                        fontSize: 10,
                        color: AppColors.grayText,
                        fontWeight: FontWeight.w500,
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
