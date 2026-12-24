/// Credenciales de la sesión en MEMORIA únicamente: al cerrar la app se pierden y
/// el cajero vuelve a iniciar sesión (un POS compartido no debe persistir tokens).
class Session {
  Session({
    required this.accessToken,
    required this.refreshToken,
    required this.usuario,
    this.sessionExpiresAt,
  });

  String accessToken;
  String? refreshToken;
  final Usuario usuario;
  final DateTime? sessionExpiresAt;
}

class Usuario {
  const Usuario({
    required this.id,
    required this.login,
    this.nombres,
    this.apellidos,
    this.nivelSeguridad,
  });

  final int id;
  final String login;
  final String? nombres;
  final String? apellidos;
  final int? nivelSeguridad;

  /// Igual que `fullName` del POS web.
  String get nombreCompleto {
    final n = '${nombres ?? ''} ${apellidos ?? ''}'.trim();
    return n.isEmpty ? login : n;
  }

  factory Usuario.fromJson(Map<String, dynamic> j) => Usuario(
        id: (j['id'] as num?)?.toInt() ?? 0,
        login: (j['login'] as String?) ?? '',
        nombres: (j['nombres'] ?? j['nombre']) as String?,
        apellidos: j['apellidos'] as String?,
        nivelSeguridad: (j['nivelSeguridad'] as num?)?.toInt(),
      );
}
