class ApiException implements Exception {
  final int statusCode;
  final String detail;

  const ApiException({required this.statusCode, required this.detail});

  @override
  String toString() => detail;
}
