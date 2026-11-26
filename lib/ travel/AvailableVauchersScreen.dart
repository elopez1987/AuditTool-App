import 'package:audit_tool/test_lala/data_1.dart';
import 'package:audit_tool/test_lala/main_mockup.dart';
import 'package:flutter/material.dart';
import 'package:audit_tool/core/theme/app_theme.dart';

///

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

///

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

class AvailableVouchersScreen extends StatefulWidget {
  const AvailableVouchersScreen({super.key});
  @override
  State<AvailableVouchersScreen> createState() =>
      _AvailableVouchersScreenState();
}

class _AvailableVouchersScreenState extends State<AvailableVouchersScreen> {
  final _search = TextEditingController();
  String _filter = 'TODOS';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int _capturedCount(Trip trip) => records
      .where((r) => r.vale.toUpperCase() == trip.vale.toUpperCase() && !r.isNc)
      .length;

  int _capturedProductCount(Trip trip) => records
      .where((r) => r.vale.toUpperCase() == trip.vale.toUpperCase() && !r.isNc)
      .map((r) => r.sku)
      .toSet()
      .length;

  String _statusOf(Trip t) {
    if (isApproved(t.vale)) return 'APROBADO';
    return _capturedCount(t) == 0 && !hasRecords(t.vale)
        ? 'DISPONIBLE'
        : 'EN PROCESO';
  }

  Future<void> _edit(Trip trip) async {
    if (hasRecords(trip.vale)) {
      toast(
        context,
        'No se puede editar',
        'Este vale ya tiene capturas. Elimínalo y vuelve a planearlo si necesitas cambiar cantidades.',
        Icons.lock_outline,
        AppColors.pending,
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlanValeScreen(editing: trip)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _delete(Trip trip) async {
    final n = records
        .where((r) => r.vale.toUpperCase() == trip.vale.toUpperCase())
        .length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar planeación'),
        content: Text(
          n == 0
              ? '¿Seguro que deseas eliminar el vale ${trip.vale}? Esta acción no se puede deshacer.'
              : '¿Seguro que deseas eliminar el vale ${trip.vale}? Se borrarán también sus $n registro(s) de captura y NC. Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCELAR'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ELIMINAR'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await deleteTrip(trip.vale);
    if (!mounted) return;
    toast(
      context,
      'Vale eliminado',
      '${trip.vale} fue eliminado.',
      Icons.delete_outline,
      AppColors.red,
    );
    setState(() {});
  }

  Widget _status(String value) {
    final inProgress = value == 'EN PROCESO';
    final approved = value == 'APROBADO';
    final color = approved
        ? AppColors.blue
        : (inProgress ? AppColors.pending : AppColors.pass);
    final bg = approved
        ? AppColors.blueLight
        : (inProgress ? const Color(0xFFFFF7ED) : const Color(0xFFECFDF5));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            approved
                ? Icons.verified_outlined
                : (inProgress
                      ? Icons.pending_outlined
                      : Icons.check_circle_outline),
            size: 13,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toUpperCase();
    final all = plannedTrips.toList()..sort((a, b) => a.vale.compareTo(b.vale));
    final available = all.where((t) => _statusOf(t) == 'DISPONIBLE').length;
    final inProgress = all.where((t) => _statusOf(t) == 'EN PROCESO').length;
    final approvedCount = all.where((t) => _statusOf(t) == 'APROBADO').length;
    final filtered = all.where((trip) {
      final status = _statusOf(trip);
      final matchesFilter = _filter == 'TODOS' || status == _filter;
      final matchesSearch =
          query.isEmpty ||
          trip.vale.toUpperCase().contains(query) ||
          trip.ruta.toUpperCase().contains(query) ||
          trip.operador.toUpperCase().contains(query);
      return matchesFilter && matchesSearch;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.blue,
        foregroundColor: Colors.white,
        title: const Text(
          'Vales disponibles',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: () => setState(() {}),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CONSULTA DE VALES',
                    style: TextStyle(
                      color: AppColors.blue,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Selecciona un vale para continuar con su auditoría.',
                    style: TextStyle(color: AppColors.grayLight, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _summaryCard(
                          'TOTAL',
                          all.length.toString(),
                          Icons.receipt_long,
                          AppColors.blue,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _summaryCard(
                          'DISPONIBLES',
                          available.toString(),
                          Icons.play_circle_outline,
                          AppColors.pass,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _summaryCard(
                          'EN PROCESO',
                          inProgress.toString(),
                          Icons.pending_actions,
                          AppColors.pending,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: deco(
                      hint: 'Buscar vale, ruta u operador',
                      prefix: const Icon(
                        Icons.search,
                        color: AppColors.grayText,
                        size: 19,
                      ),
                      suffix: _search.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _search.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close, size: 18),
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterChip('TODOS', 'Todos (${all.length})'),
                        const SizedBox(width: 7),
                        _filterChip('DISPONIBLE', 'Disponibles ($available)'),
                        const SizedBox(width: 7),
                        _filterChip('EN PROCESO', 'En proceso ($inProgress)'),
                        const SizedBox(width: 7),
                        _filterChip('APROBADO', 'Aprobados ($approvedCount)'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              all.isEmpty
                                  ? Icons.inbox_outlined
                                  : Icons.search_off,
                              size: 48,
                              color: AppColors.grayMedium,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              all.isEmpty
                                  ? 'Aún no hay vales planeados'
                                  : 'No se encontraron vales',
                              style: const TextStyle(
                                color: AppColors.grayDark,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              all.isEmpty
                                  ? 'Crea una planeación para que aparezca en este listado.'
                                  : 'Prueba con otro texto o cambia el filtro.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.grayLight,
                                fontSize: 12,
                              ),
                            ),
                            if (all.isEmpty) ...[
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                onPressed: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const PlanValeScreen(),
                                    ),
                                  );
                                  if (mounted) setState(() {});
                                },
                                icon: const Icon(Icons.add),
                                label: const Text('PLANEAR VALE'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 9),
                      itemBuilder: (context, index) {
                        final trip = filtered[index];
                        final count = _capturedCount(trip);
                        final status = _statusOf(trip);
                        final auditedProducts = _capturedProductCount(trip);
                        final progress = trip.plannedProducts.isEmpty
                            ? 0.0
                            : (auditedProducts / trip.plannedProducts.length)
                                  .clamp(0.0, 1.0)
                                  .toDouble();
                        return Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CaptureScreen(trip: trip),
                                ),
                              );
                              if (mounted) setState(() {});
                            },
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: AppColors.blueLight,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.receipt_long,
                                          color: AppColors.blue,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              trip.vale,
                                              style: const TextStyle(
                                                color: AppColors.grayDeep,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            Text(
                                              trip.ruta,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppColors.grayLight,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      _status(status),
                                      PopupMenuButton<String>(
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(
                                          Icons.more_vert,
                                          size: 18,
                                          color: AppColors.grayLight,
                                        ),
                                        onSelected: (v) {
                                          if (v == 'edit') {
                                            _edit(trip);
                                          } else if (v == 'reconcile') {
                                            /*       Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    ReconciliationScreen(
                                                      trip: trip,
                                                    ),
                                              ),
                                            ).then((_) => setState(() {})); */
                                          } else {
                                            _delete(trip);
                                          }
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: Text('Editar planeación'),
                                          ),

                                          PopupMenuItem(
                                            value: 'reconcile',
                                            child: Text('Conciliar / Aprobar'), // <--- Opción segura para administradores
                                          ),

                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Text('Eliminar'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.person_outline,
                                        size: 14,
                                        color: AppColors.grayText,
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          trip.operador,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: AppColors.grayText,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.inventory_2_outlined,
                                        size: 14,
                                        color: AppColors.grayText,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${trip.plannedProducts.length} productos',
                                        style: const TextStyle(
                                          color: AppColors.grayText,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 11),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        count == 0
                                            ? 'Sin capturas registradas'
                                            : '$count registro(s) válido(s) • $auditedProducts/${trip.plannedProducts.length} productos',
                                        style: const TextStyle(
                                          color: AppColors.grayLight,
                                          fontSize: 10,
                                        ),
                                      ),
                                      const Text(
                                        'ABRIR VALE  ›',
                                        style: TextStyle(
                                          color: AppColors.blue,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: LinearProgressIndicator(
                                      value: progress,
                                      minHeight: 4,
                                      backgroundColor: AppColors.graySoft,
                                      color: AppColors.blue,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(String title, String value, IconData icon, Color color) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 17),
            const SizedBox(height: 5),
            Text(
              value,
              style: TextStyle(
                color: AppColors.grayDeep,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.grayLight,
                fontSize: 9,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );

  Widget _filterChip(String value, String labelText) => ChoiceChip(
    label: Text(
      labelText,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: _filter == value ? Colors.white : AppColors.grayText,
      ),
    ),
    selected: _filter == value,
    selectedColor: AppColors.blue,
    backgroundColor: Colors.white,
    side: BorderSide(
      color: _filter == value ? AppColors.blue : AppColors.border,
    ),
    onSelected: (_) => setState(() => _filter = value),
    visualDensity: VisualDensity.compact,
  );
}
