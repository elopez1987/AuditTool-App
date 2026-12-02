class VerifiedCountLine {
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

  const VerifiedCountLine({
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

  factory VerifiedCountLine.fromJson(Map<String, dynamic> json) {
    return VerifiedCountLine(
      source: json['Source']?.toString() ?? '',
      expectedLineId: int.tryParse(json['ExpectedLineId'].toString()) ?? 0,
      partNumberCode: json['PartNumberCode']?.toString() ?? '',
      description: json['Description']?.toString() ?? '',
      barCode: json['BarCode']?.toString() ?? '',
      uomBase: json['UoMBase']?.toString() ?? 'UN',
      typeId: json['TypeId']?.toString() ?? '',
      verifiedQuantity:
          double.tryParse(json['VerifiedQuantity']?.toString() ?? '0') ?? 0,
      expectedTotal:
          double.tryParse(json['ExpectedTotal']?.toString() ?? '0') ?? 0,
      validationStatus: json['ValidationStatus']?.toString() ?? 'Pending',
    );
  }
}
