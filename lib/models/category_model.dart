class AuditCategory {
  final String centerId;
  final int categoryId;
  final String categoryName;

  AuditCategory({
    required this.centerId,
    required this.categoryId,
    required this.categoryName,
  });

  factory AuditCategory.fromJson(Map<String, dynamic> json) {
    return AuditCategory(
      centerId: json['CenterId']?.toString() ?? '',
      categoryId: int.tryParse(json['CategoryId']?.toString() ?? '') ?? 0,
      categoryName: json['CategoryName']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'CenterId': centerId,
      'CategoryId': categoryId,
      'CategoryName': categoryName,
    };
  }
}
