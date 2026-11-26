class AuditLocation {
  final int id;
  final String name;
  final String locationId;
  final String barcode;

  const AuditLocation({
    required this.id,
    required this.name,
    required this.locationId,
    required this.barcode,
  });

  factory AuditLocation.fromJson(Map<String, dynamic> json) {
    return AuditLocation(
      id: (json['Id'] as num).toInt(),
      name: json['Name']?.toString() ?? '',
      locationId: json['LocationId']?.toString() ?? '',
      barcode: json['BarCode']?.toString() ?? '',
    );
  }
}
