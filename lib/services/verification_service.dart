/* import 'dart:convert';

import 'package:audit_tool/core/api_config.dart';
import 'package:audit_tool/core/network/api_client.dart';
import 'package:audit_tool/models/location_model.dart';

class VerificationService {
  final ApiClient _api = ApiClient.instance;

  Future<Map<String, dynamic>> searchVoucher({
    required String voucherId,
  }) async {
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/search-voucher',
        auth: true,
        body: {'VoucherId': voucherId},
      );

      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return {'success': false, 'message': 'Respuesta inválida del servidor.'};
    } catch (e) {
      return {'success': false, 'message': 'No fue posible consultar el vale.'};
    }
  }

  // CONSULTAR CATÁLOGO DE UBICACIONES
  Future<Map<String, dynamic>> getLocations() async {
    try {
      final response = await _api.get(
        '${ApiConfig.baseUrl}/v1/catalogs/locations',
        auth: true,
      );

      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        if (decoded['success'] == true) {
          final locations = decoded['data']?['locations'];

          if (locations is List) {
            return {
              'success': true,
              'data': locations
                  .whereType<Map<String, dynamic>>()
                  .map((item) => AuditLocation.fromJson(item))
                  .toList(),
            };
          }
        }

        return {
          'success': false,
          'message': decoded['message'] ?? 'No se encontraron ubicaciones.',
        };
      }

      return {'success': false, 'message': 'Respuesta inválida del catálogo.'};
    } catch (e) {
      return {
        'success': false,
        'message': 'No fue posible consultar las ubicaciones: $e',
      };
    }
  }

  // INICIAR VERIFICACIÓN DEL VALE
  Future<Map<String, dynamic>> startVoucher({
    required String asnId,
    required int locationId,
    required double temperature,
    required double productTemperature,
  }) async {
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/start-voucher',
        auth: true,
        body: {
          'AsnId': asnId,
          'LocationId': locationId,
          'Temperature': temperature,
          'ProductTemperature': productTemperature,
        },
      );

      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return {
        'success': false,
        'message': 'Respuesta inválida al iniciar la verificación.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No fue posible iniciar la verificación: $e',
      };
    }
  }
}
 */

import 'dart:convert';
import 'dart:io';

import 'package:audit_tool/core/api_config.dart';
import 'package:audit_tool/core/network/api_client.dart';
import 'package:audit_tool/models/location_model.dart';
import 'package:audit_tool/models/category_model.dart';

class VerificationService {
  final ApiClient _api = ApiClient.instance;

  Future<Map<String, dynamic>> searchVoucher({
    required String voucherId,
  }) async {
    print('Searching voucher with ID: $voucherId'); // Debugging line
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/search-voucher',
        auth: true,
        body: {'VoucherId': voucherId},
      );

      final decoded = jsonDecode(response.body);
      print('Response body: ${response.body}'); // Debugging line
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return {'success': false, 'message': 'Respuesta inválida del servidor.'};
    } catch (e) {
      return {'success': false, 'message': 'No fue posible consultar el vale.'};
    }
  }

  // CONSULTAR CATÁLOGO DE UBICACIONES
  Future<Map<String, dynamic>> getLocations() async {
    try {
      final response = await _api.get(
        '${ApiConfig.baseUrl}/v1/catalogs/locations',
        auth: true,
      );

      print('Response body: ${response.body}'); // Debugging line
      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        if (decoded['success'] == true) {
          final locations = decoded['data']?['locations'];

          if (locations is List) {
            return {
              'success': true,
              'data': locations
                  .whereType<Map<String, dynamic>>()
                  .map((item) => AuditLocation.fromJson(item))
                  .toList(),
            };
          }
        }

        return {
          'success': false,
          'message': decoded['message'] ?? 'No se encontraron ubicaciones.',
        };
      }

      return {'success': false, 'message': 'Respuesta inválida del catálogo.'};
    } catch (e) {
      return {
        'success': false,
        'message': 'No fue posible consultar las ubicaciones: $e',
      };
    }
  }

  // CATÁLOGO DE UBICACIONES (modelo propio de la verificación)
  Future<Map<String, dynamic>> getVerificationLocations() async {
    try {
      final response = await _api.get(
        '${ApiConfig.baseUrl}/v1/catalogs/locations',
        auth: true,
      );

      final decoded = jsonDecode(response.body);
      print('UBICACIONES RESPUESTA: $decoded'); // Debugging line
      print('Response body: ${response.body}'); // Debugging line

      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        final list = decoded['data']?['locations'];

        if (list is List) {
          final locations = list
              .whereType<Map<String, dynamic>>()
              .map((json) => AuditLocation.fromJson(json))
              .where((location) => location.id != 0)
              .toList();

          return {'success': true, 'data': locations};
        }
      }

      return {
        'success': false,
        'message': decoded is Map
            ? decoded['message'] ?? 'No se encontraron ubicaciones.'
            : 'Respuesta inválida del servidor.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No fue posible consultar las ubicaciones: $e',
      };
    }
  }

  // INICIAR VERIFICACIÓN DEL VALE
  Future<Map<String, dynamic>> startVoucher({
    required String asnId,
    required int locationId,
    required double temperature,
    required double productTemperature,
  }) async {
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/start-voucher',
        auth: true,
        body: {
          'AsnId': asnId,
          'LocationId': locationId,
          'Temperature': '2',
          'TemperatureProd': productTemperature,
        },
      );
      print('Response body: ${response.body}'); // Debugging line

      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return {
        'success': false,
        'message': 'Respuesta inválida al iniciar la verificación.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No fue posible iniciar la verificación: $e',
      };
    }
  }

  //
  // GUARDAR CAPTURA DE UN PRODUCTO (ROTATIVA / DEFINITIVA)
  // [photoBase64]: fotografía ya codificada en Base64 (string), solo DEFINITIVA.
  Future<Map<String, dynamic>> starVerifidProd({
    required String asnId,
    required String PartNumberCode,
    required double quantity,
    required String type,
    required String stok,
    required int ExpectedLineId,

    int? categoryId,
    String? photoBase64,
  }) async {
    try {
      // La API espera el código del tipo, no el nombre del modo.
      final typeCode = type == 'DEFINITIVA' ? 'TRP-02' : 'TRP-01';

      print(
        'Starting verification for product: asnid  $asnId , PartNumberCode $PartNumberCode, quantity: $quantity, type: $typeCode',
      );

      final body = <String, dynamic>{
        "AsnId": asnId,
        "PartNumberCode": PartNumberCode,
        "Quantity": quantity,
        "TypeId": typeCode,
        "Source": stok,
        "ExpectedLineId": ExpectedLineId,
        if (type == 'DEFINITIVA') "CategoryId": categoryId,
        if (type == 'DEFINITIVA' &&
            photoBase64 != null &&
            photoBase64.isNotEmpty)
          "EvidencePath": photoBase64,
      };

      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/verification',
        auth: true,
        body: body,
      );
      print('Request body: $body'); // Debugging line
      final decoded = jsonDecode(response.body);

      print('Response body: ${response.body}'); // Debugging line

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return {
        'success': false,
        'message': 'Respuesta inválida al guardar la verificación.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No fue posible guardar la verificación: $e',
      };
    }
  }

  // CERRAR VALE
  Future<Map<String, dynamic>> finishVoucher({
    required String asnId,
    required bool canFinish,
    String? reason,
  }) async {
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/finish-voucher',
        auth: true,
        body: {
          'AsnId': asnId,
          'ConfirmShortages': canFinish,
          'ShortageReason': reason,
        },
      );
      print(
        'Request body: {AsnId: $asnId, ConfirmShortages: $canFinish, ShortageReason: $reason}',
      ); // Debugging line
      final decoded = jsonDecode(response.body);
      print('Response body: ${response.body}'); // Debugging line
      if (decoded is Map<String, dynamic>) return decoded;

      return {
        'success': false,
        'message': 'Respuesta inválida al cerrar el vale.',
      };
    } catch (e) {
      return {'success': false, 'message': 'No fue posible cerrar el vale: $e'};
    }
  }

  // CONSULTAR CATÁLOGO DE CATEGORÍAS
  Future<Map<String, dynamic>> getCategories() async {
    try {
      final response = await _api.get(
        '${ApiConfig.baseUrl}/v1/catalogs/categories',
        auth: true,
      );

      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        final list = decoded['data']?['categories'];

        if (list is List) {
          final categories = list
              .whereType<Map<String, dynamic>>()
              .map((json) => AuditCategory.fromJson(json))
              .toList();

          return {'success': true, 'data': categories};
        }
      }

      return {
        'success': false,
        'message': decoded is Map
            ? decoded['message'] ?? 'No se encontraron categorías.'
            : 'Respuesta inválida del servidor.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No fue posible consultar las categorías: $e',
      };
    }
  }

  //validacion de producto dentro de POST /api/v1/verification/start-count-validation valida si contiene el permiso para iniciar la verificación de conteo de productos
  Future<Map<String, dynamic>> startCountValidation({
    required String asnId,
  }) async {
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/start-count-validation',
        auth: true,
        body: {'AsnId': asnId},
      );
      print('Request body: {AsnId: $asnId, }'); // Debugging line
      final decoded = jsonDecode(response.body);
      print('Response body: ${response.body}'); // Debugging line
      if (decoded is Map<String, dynamic>) return decoded;

      return {'success': false, 'message': 'Respuesta al verificar vale'};
    } catch (e) {
      return {'success': false, 'message': 'No fue posible cerrar el vale: $e'};
    }
  }

  Future<Map<String, dynamic>> getVerifiedCounts({
    required String asnId,
  }) async {
    print('Se genera la consulta de verified-counts ');
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/verified-counts',
        auth: true,
        body: {'AsnId': asnId},
      );
      print('Request body: {AsnId: $asnId, }'); // Debugging line
      final decoded = jsonDecode(response.body);
      print('Response body: ${response.body}'); // Debugging line
      if (decoded is Map<String, dynamic>) return decoded;

      return {'success': false, 'message': 'Respuesta al verificar vale'};
    } catch (e) {
      return {'success': false, 'message': 'No fue posible cerrar el vale: $e'};
    }
  }

  Future<Map<String, dynamic>> saveCountValidation({
    required String asnId,
    required String source,
    required int expectedLineId,
    required String typeId,
    required String action,
    required String clientOperationId,
  }) async {
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/save-count-validation',
        auth: true,
        body: {
          'AsnId': asnId,
          'Source': source,
          'ExpectedLineId': expectedLineId,
          'TypeId': typeId,
          'Action': action,
          'ClientOperationId': clientOperationId,
        },
      );
      print('Request body: {AsnId: $asnId, }'); // Debugging line
      final decoded = jsonDecode(response.body);
      print('Response body: ${response.body}'); // Debugging line
      if (decoded is Map<String, dynamic>) return decoded;

      return {'success': false, 'message': 'Respuesta al verificar vale'};
    } catch (e) {
      return {'success': false, 'message': 'No fue posible cerrar el vale: $e'};
    }
  }

  // CONSULTAR GRUPOS MARCADOS PARA RECLASIFICAR
  Future<Map<String, dynamic>> getReviewRequiredCounts({
    required String asnId,
  }) async {
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/review-required-counts',
        auth: true,
        body: {'AsnId': asnId},
      );

      final decoded = jsonDecode(response.body);

      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return {
        'success': false,
        'message': 'Respuesta inválida al consultar los grupos en revisión.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No fue posible consultar los grupos en revisión: $e',
      };
    }
  }

  // RECLASIFICAR PARCIALMENTE UNA CANTIDAD VERIFICADA

  Future<Map<String, dynamic>> reclassifyVerifiedCount({
    required String asnId,
    required String source,
    required int expectedLineId,
    required String fromTypeId,
    required String toTypeId,
    required double quantity,
    required String clientOperationId,
    int? categoryId,
    String? evidenceBase64,
  }) async {
    print("ASNid $asnId");
    if (quantity <= 0) {
      return {
        'success': false,
        'message': 'La cantidad debe ser mayor que cero.',
      };
    }

    // Validar categoría y fotografía cuando el destino es Definitivo.
    if (toTypeId == 'TRP-02') {
      if (categoryId == null || categoryId <= 0) {
        return {'success': false, 'message': 'Selecciona una categoría.'};
      }

      if (evidenceBase64 == null || evidenceBase64.isEmpty) {
        return {
          'success': false,
          'message': 'Debes tomar una fotografía como evidencia.',
        };
      }
    }

    final body = <String, dynamic>{
      'AsnId': asnId,
      'Source': source,
      'ExpectedLineId': expectedLineId,
      'FromTypeId': fromTypeId,
      'ToTypeId': toTypeId,
      'Quantity': quantity,
      'ClientOperationId': "fdde5605-310d-4de5-bc09-50e0000f4c46",
    };

    if (toTypeId == 'TRP-02') {
      body['CategoryId'] = categoryId;
      body['EvidencePath'] = evidenceBase64;
    }

    print(body);
    try {
      final response = await _api.post(
        '${ApiConfig.baseUrl}/v1/verification/reclassify-verified-count',
        auth: true,
        body: body,
      );

      final decoded = jsonDecode(response.body);
      print("_--_____----------------respuesta---------------");
      print(response.body);
      print("_--_____----------------FIN---------------");
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }

      return {
        'success': false,
        'message': 'Respuesta inválida al reclasificar.',
      };
    } catch (e) {
      return {'success': false, 'message': 'No fue posible reclasificar: $e'};
    }
  }
}
