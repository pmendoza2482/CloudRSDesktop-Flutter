/// Configuración de la instalación (por equipo, no por usuario).
///
/// Se persiste en un archivo JSON dentro de `%PROGRAMDATA%` para que todos los
/// usuarios de Windows de la misma PC compartan la misma caja y el mismo backend.
class AppConfig {
  const AppConfig({
    this.baseUrl = '',
    this.terminalNumero,
    this.permitirCertificadoNoConfiable = false,
  });

  /// URL base de la API, p. ej. `https://servidor:7073/api` (sin `/` final).
  final String baseUrl;

  /// Número de caja/terminal de ESTA pc (una tienda puede tener N cajas).
  final int? terminalNumero;

  /// Solo para desarrollo: acepta certificados autofirmados del host configurado.
  final bool permitirCertificadoNoConfiable;

  bool get tieneBaseUrl => baseUrl.isNotEmpty;
  bool get tieneTerminal => terminalNumero != null && terminalNumero! > 0;
  bool get completa => tieneBaseUrl && tieneTerminal;

  AppConfig copyWith({
    String? baseUrl,
    int? terminalNumero,
    bool clearTerminal = false,
    bool? permitirCertificadoNoConfiable,
  }) =>
      AppConfig(
        baseUrl: baseUrl ?? this.baseUrl,
        terminalNumero: clearTerminal ? null : (terminalNumero ?? this.terminalNumero),
        permitirCertificadoNoConfiable:
            permitirCertificadoNoConfiable ?? this.permitirCertificadoNoConfiable,
      );

  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'terminalNumero': terminalNumero,
        'permitirCertificadoNoConfiable': permitirCertificadoNoConfiable,
      };

  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig(
        baseUrl: normalizarBaseUrl((json['baseUrl'] as String?) ?? ''),
        terminalNumero: (json['terminalNumero'] as num?)?.toInt(),
        permitirCertificadoNoConfiable:
            json['permitirCertificadoNoConfiable'] == true,
      );

  /// Quita espacios y barras finales. Devuelve '' si no es una URL http(s) válida.
  static String normalizarBaseUrl(String raw) {
    var v = raw.trim();
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    final uri = Uri.tryParse(v);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return '';
    }
    return v;
  }
}
