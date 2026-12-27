/// Envoltorio estándar del backend: `ApiResponse<T>` (success, message, data).
class ApiResponse<T> {
  const ApiResponse({required this.success, this.message, this.data});

  final bool success;
  final String? message;
  final T? data;

  /// [parse] convierte el campo `data` crudo en [T].
  factory ApiResponse.fromJson(dynamic json, T Function(dynamic raw) parse) {
    if (json is! Map) {
      return const ApiResponse(
        success: false,
        message: 'Respuesta inválida del servidor.',
      );
    }
    final raw = json['data'];
    return ApiResponse(
      success: json['success'] == true,
      message: json['message'] as String?,
      data: raw == null ? null : parse(raw),
    );
  }
}
