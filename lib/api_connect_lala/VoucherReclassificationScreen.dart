import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:audit_tool/services/verification_service.dart';
import 'package:audit_tool/models/category_model.dart';

class VoucherReclassificationScreen extends StatefulWidget {
  final String asnId;

  const VoucherReclassificationScreen({super.key, required this.asnId});

  @override
  State<VoucherReclassificationScreen> createState() =>
      _VoucherReclassificationScreenState();
}

class _VoucherReclassificationScreenState
    extends State<VoucherReclassificationScreen> {
  final VerificationService _service = VerificationService();
  final ImagePicker _picker = ImagePicker();

  bool _loading = true;
  String? _error;

  List<ReclassificationLine> _stockRoute = [];
  List<ReclassificationLine> _creditNote = [];
  List<AuditCategory> _categories = [];

  @override
  void initState() {
    super.initState();
    _loadReviewGroups();
  }

  void _checkCompletion() {
    if (!mounted || _loading) return;

    if (_stockRoute.isEmpty && _creditNote.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        Navigator.popUntil(
          context,
          (route) => route.settings.name == '/voucherStart' || route.isFirst,
        );
      });
    }
  }

  Future<void> _loadReviewGroups() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await _service.getReviewRequiredCounts(asnId: widget.asnId);

    if (!mounted) return;

    if (result['success'] != true) {
      setState(() {
        _loading = false;
        _error =
            result['message']?.toString() ??
            'No fue posible consultar los productos en revisión.';
      });
      return;
    }

    final data = result['data'];

    if (data is! Map) {
      setState(() {
        _loading = false;
        _error = 'La respuesta del servidor no contiene grupos válidos.';
      });
      return;
    }

    setState(() {
      _stockRoute = _parseLines(data['StockRoute']);
      _creditNote = _parseLines(data['CreditNote']);
      _loading = false;
    });
    _checkCompletion();
  }

  List<ReclassificationLine> _parseLines(dynamic value) {
    if (value is! List) return [];

    return value
        .whereType<Map>()
        .map(
          (item) =>
              ReclassificationLine.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList();
  }

  Future<bool> _loadCategories() async {
    if (_categories.isNotEmpty) return true;

    final result = await _service.getCategories();

    if (!mounted) return false;

    if (result['success'] == true && result['data'] is List) {
      setState(() {
        _categories = List<AuditCategory>.from(result['data']);
      });
      return _categories.isNotEmpty;
    }

    _showMessage(
      result['message']?.toString() ??
          'No fue posible consultar las categorías.',
      isError: true,
    );

    return false;
  }

  Future<void> _openReclassification(ReclassificationLine line) async {
    // El producto indica de qué tipo proviene la cantidad.
    final fromTypeId = line.typeId;

    // Se propone mover al tipo contrario.
    final toTypeId = fromTypeId == 'TRP-01' ? 'TRP-02' : 'TRP-01';

    if (fromTypeId != 'TRP-01' && fromTypeId != 'TRP-02') {
      _showMessage(
        'El tipo de producto no permite reclasificación.',
        isError: true,
      );
      return;
    }

    // Definitivo requiere categoría.
    if (toTypeId == 'TRP-02') {
      final loaded = await _loadCategories();
      if (!loaded) return;
    }

    if (!mounted) return;

    final quantityController = TextEditingController();
    AuditCategory? selectedCategory;
    XFile? evidence;
    bool saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: !saving,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final requiresEvidence = toTypeId == 'TRP-02';

            Future<void> takeEvidence() async {
              final image = await _picker.pickImage(
                source: ImageSource.camera,
                maxHeight: 800,
                maxWidth: 800,
                imageQuality: 40,
              );

              if (image != null) {
                setDialogState(() {
                  evidence = image;
                });
              }
            }

            Future<void> save() async {
              if (saving) return;

              final quantity = double.tryParse(
                quantityController.text.trim().replaceAll(',', '.'),
              );

              if (quantity == null || quantity <= 0) {
                _showMessage('Ingresa una cantidad válida.', isError: true);
                return;
              }

              // Validación provisional: no exceder la cantidad del origen.
              if (quantity > line.verifiedQuantity) {
                _showMessage(
                  'La cantidad no puede superar '
                  '${line.verifiedQuantity} ${line.uomBase}.',
                  isError: true,
                );
                return;
              }

              if (requiresEvidence && selectedCategory == null) {
                _showMessage('Selecciona una categoría.', isError: true);
                return;
              }

              if (requiresEvidence && evidence == null) {
                _showMessage(
                  'Debes tomar una fotografía como evidencia.',
                  isError: true,
                );
                return;
              }

              setDialogState(() {
                saving = true;
              });

              String? imageBase64;

              if (evidence != null) {
                final bytes = await File(evidence!.path).readAsBytes();
                imageBase64 = base64Encode(bytes);
              }

              final operationId =
                  'RECLASS-${DateTime.now().microsecondsSinceEpoch}-'
                  '${Random().nextInt(999999)}';

              final result = await _service.reclassifyVerifiedCount(
                asnId: widget.asnId,
                source: line.source,
                expectedLineId: line.expectedLineId,
                fromTypeId: fromTypeId,
                toTypeId: toTypeId,
                quantity: quantity,
                clientOperationId: operationId,
                categoryId: selectedCategory?.categoryId,
                evidenceBase64: imageBase64,
              );

              if (!mounted) return;

              if (result['success'] == true) {
                Navigator.of(dialogContext).pop();

                _showMessage(
                  result['message']?.toString() ??
                      'Reclasificación realizada correctamente.',
                );

                await _loadReviewGroups();
              } else {
                setDialogState(() {
                  saving = false;
                });

                _showMessage(
                  result['message']?.toString() ??
                      'No fue posible realizar la reclasificación.',
                  isError: true,
                );
              }
            }

            return AlertDialog(
              title: const Text('Reclasificar cantidad'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.description,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text('SKU: ${line.partNumberCode}'),
                    Text('Código de barras: ${line.barCode}'),
                    const SizedBox(height: 14),

                    _movementInfo(
                      'Origen',
                      _typeName(fromTypeId),
                      Colors.orange,
                    ),
                    const SizedBox(height: 8),
                    _movementInfo('Destino', _typeName(toTypeId), Colors.blue),

                    const SizedBox(height: 16),
                    Text(
                      'Cantidad disponible: '
                      '${line.verifiedQuantity} ${line.uomBase}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),

                    TextField(
                      controller: quantityController,
                      enabled: !saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Cantidad a reclasificar',
                        suffixText: line.uomBase,
                        border: const OutlineInputBorder(),
                      ),
                    ),

                    if (requiresEvidence) ...[
                      const SizedBox(height: 18),
                      const Text(
                        'Categoría',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 7),

                      DropdownButtonFormField<AuditCategory>(
                        value: selectedCategory,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          hintText: 'Selecciona una categoría',
                        ),
                        items: _categories.map((category) {
                          return DropdownMenuItem<AuditCategory>(
                            value: category,
                            child: Text(
                              category.categoryName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: saving
                            ? null
                            : (value) {
                                setDialogState(() {
                                  selectedCategory = value;
                                });
                              },
                      ),

                      const SizedBox(height: 18),
                      const Text(
                        'Evidencia fotográfica',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),

                      if (evidence != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(evidence!.path),
                            height: 150,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),

                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: saving ? null : takeEvidence,
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: Text(
                          evidence == null
                              ? 'Tomar fotografía'
                              : 'Volver a tomar fotografía',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton.icon(
                  onPressed: saving ? null : save,
                  icon: saving
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check),
                  label: Text(saving ? 'Procesando...' : 'Confirmar'),
                ),
              ],
            );
          },
        );
      },
    );

    quantityController.dispose();
  }

  Widget _movementInfo(String title, String value, Color color) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: const TextStyle(color: Colors.grey)),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            value,
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  String _typeName(String typeId) {
    switch (typeId) {
      case 'TRP-01':
        return 'Rotativo';
      case 'TRP-02':
        return 'Definitivo';
      default:
        return typeId;
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError
              ? Colors.red.shade700
              : Colors.green.shade700,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final total = _stockRoute.length + _creditNote.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reclasificación'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _loading ? null : _loadReviewGroups,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _errorView()
          : RefreshIndicator(
              onRefresh: _loadReviewGroups,
              child: total == 0
                  ? _emptyView()
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _summaryCard(total),
                        const SizedBox(height: 20),

                        _sectionTitle(
                          'Ruta de stock',
                          _stockRoute.length,
                          Icons.local_shipping_outlined,
                        ),
                        if (_stockRoute.isEmpty)
                          _emptySection()
                        else
                          ..._stockRoute.map(_lineCard),

                        const SizedBox(height: 20),

                        _sectionTitle(
                          'Nota de crédito',
                          _creditNote.length,
                          Icons.receipt_long_outlined,
                        ),
                        if (_creditNote.isEmpty)
                          _emptySection()
                        else
                          ..._creditNote.map(_lineCard),
                      ],
                    ),
            ),
    );
  }

  Widget _summaryCard(int total) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.blue.shade100),
      ),
      child: Row(
        children: [
          Icon(
            Icons.fact_check_outlined,
            size: 32,
            color: Colors.blue.shade800,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Productos pendientes de reclasificar',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '$total productos en revisión',
                  style: TextStyle(color: Colors.blue.shade800, fontSize: 13),
                ),
              ],
            ),
          ),
          Text(
            '$total',
            style: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.bold,
              color: Colors.blue.shade800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, int count, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: Colors.blueGrey),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text('$count'),
          ),
        ],
      ),
    );
  }

  Widget _lineCard(ReclassificationLine line) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    line.partNumberCode,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'En revisión',
                    style: TextStyle(
                      color: Colors.orange.shade800,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              line.description,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _detail(
                    'Cantidad verificada',
                    '${line.verifiedQuantity} ${line.uomBase}',
                  ),
                ),
                Expanded(child: _detail('Tipo actual', _typeName(line.typeId))),
              ],
            ),
            const SizedBox(height: 5),
            _detail('Total esperado', '${line.expectedTotal} ${line.uomBase}'),
            const SizedBox(height: 13),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _openReclassification(line),
                icon: const Icon(Icons.swap_horiz),
                label: const Text('Reclasificar cantidad'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _emptySection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        'No hay productos en este grupo.',
        style: TextStyle(color: Colors.grey.shade600),
      ),
    );
  }

  Widget _emptyView() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 130),
        Icon(
          Icons.check_circle_outline,
          size: 65,
          color: Colors.green.shade500,
        ),
        const SizedBox(height: 15),
        const Center(
          child: Text(
            'No hay productos pendientes',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'No existen grupos marcados para reclasificar.',
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ),
      ],
    );
  }

  Widget _errorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 15),
            ElevatedButton.icon(
              onPressed: _loadReviewGroups,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}

class ReclassificationLine {
  final String source;
  final int expectedLineId;
  final String partNumberCode;
  final String description;
  final String barCode;
  final String uomBase;
  final String typeId;
  final double verifiedQuantity;
  final double expectedTotal;
  final String validationStatus;

  ReclassificationLine({
    required this.source,
    required this.expectedLineId,
    required this.partNumberCode,
    required this.description,
    required this.barCode,
    required this.uomBase,
    required this.typeId,
    required this.verifiedQuantity,
    required this.expectedTotal,
    required this.validationStatus,
  });

  factory ReclassificationLine.fromJson(Map<String, dynamic> json) {
    double parseNumber(dynamic value) {
      return double.tryParse(value?.toString() ?? '') ?? 0;
    }

    return ReclassificationLine(
      source: json['Source']?.toString() ?? '',
      expectedLineId:
          int.tryParse(json['ExpectedLineId']?.toString() ?? '') ?? 0,
      partNumberCode: json['PartNumberCode']?.toString() ?? '',
      description: json['Description']?.toString() ?? '',
      barCode: json['BarCode']?.toString() ?? '',
      uomBase: json['UoMBase']?.toString() ?? '',
      typeId: json['TypeId']?.toString() ?? '',
      verifiedQuantity: parseNumber(json['VerifiedQuantity']),
      expectedTotal: parseNumber(json['ExpectedTotal']),
      validationStatus: json['ValidationStatus']?.toString() ?? '',
    );
  }
}
