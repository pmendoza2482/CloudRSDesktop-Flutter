/// Fila leída del Excel de importación.
class FilaImport {
  const FilaImport(this.fila, this.codigo, this.conteo);
  final int fila;
  final String codigo;
  final double? conteo;
}

class ErrorImport {
  const ErrorImport(this.fila, this.codigo, this.mensaje);
  final int fila;
  final String? codigo;
  final String mensaje;
  @override
  String toString() =>
      '${fila > 0 ? 'Fila $fila' : 'Archivo'}${codigo == null ? '' : ' ($codigo)'}: $mensaje';
}

String _norm(Object? v) {
  const de = 'áàäâéèëêíìïîóòöôúùüûñ';
  const a = 'aaaaeeeeiiiioooouuuun';
  var s = '${v ?? ''}'.toLowerCase();
  for (var i = 0; i < de.length; i++) {
    s = s.replaceAll(de[i], a[i]);
  }
  return s.replaceAll(RegExp('[^a-z0-9]'), '');
}

const maxLineasHoja = 10000;

/// Valida localmente el Excel (columnas Código/Conteo, filas, duplicados y límite de líneas),
/// igual que la web. Devuelve filas, o errores si no pasó la validación.
({List<FilaImport> filas, List<ErrorImport> errores}) parsearImportacion(
  List<List<Object>> rows,
  Set<String> codigosEnHoja,
) {
  final errores = <ErrorImport>[];
  final cab = (rows.isEmpty ? <Object>[] : rows.first).map(_norm).toList();
  final cCod = cab.indexWhere(
    (h) => const [
      'codigo',
      'codigoarticulo',
      'articulo',
      'clave',
      'sku',
    ].contains(h),
  );
  final cCnt = cab.indexWhere(
    (h) =>
        const ['conteo', 'cantidad', 'fisico', 'cantidadcontada'].contains(h),
  );
  if (cCod < 0 || cCnt < 0) {
    return (
      filas: const [],
      errores: const [
        ErrorImport(
          1,
          null,
          'El archivo debe tener las columnas «Código» y «Conteo» en la primera fila. Descargue la plantilla para referencia.',
        ),
      ],
    );
  }
  final filas = <FilaImport>[];
  final vistos = <String, int>{};
  for (var i = 1; i < rows.length; i++) {
    final fila = i + 1;
    final r = rows[i];
    Object? at(int c) => c < r.length ? r[c] : null;
    final rawCod = at(cCod), rawCnt = at(cCnt);
    var codigo = '${rawCod ?? ''}'.trim();
    // Un código numérico llega como número: 123.0 → "123".
    if (rawCod is num && rawCod == rawCod.truncate()) {
      codigo = '${rawCod.truncate()}';
    }
    final vacio = rawCnt == null || '$rawCnt'.trim().isEmpty;
    if (codigo.isEmpty && vacio) continue;
    if (codigo.isEmpty) {
      errores.add(ErrorImport(fila, null, 'Falta el código de artículo.'));
      continue;
    }
    double? conteo;
    if (!vacio) {
      final n = rawCnt is num
          ? rawCnt.toDouble()
          : double.tryParse('$rawCnt'.trim().replaceAll(',', '.'));
      if (n == null || n.isNaN || n.isInfinite) {
        errores.add(
          ErrorImport(fila, codigo, 'El conteo no es un número válido.'),
        );
      } else if (n < 0) {
        errores.add(
          ErrorImport(fila, codigo, 'El conteo no puede ser negativo.'),
        );
      } else if (n > 9999999999999999.99) {
        errores.add(
          ErrorImport(fila, codigo, 'El conteo excede el máximo permitido.'),
        );
      } else {
        conteo = (n * 100).round() / 100;
      }
    }
    final k = codigo.toLowerCase();
    final prev = vistos[k];
    if (prev != null) {
      errores.add(
        ErrorImport(
          fila,
          codigo,
          'Código duplicado (ya aparece en la fila $prev).',
        ),
      );
    } else {
      vistos[k] = fila;
    }
    filas.add(FilaImport(fila, codigo, conteo));
  }
  if (filas.isEmpty && errores.isEmpty) {
    errores.add(
      const ErrorImport(0, null, 'El archivo no contiene artículos.'),
    );
  }
  final nuevos = filas.map((f) => f.codigo.toLowerCase()).toSet();
  final ya = nuevos.where(codigosEnHoja.contains).length;
  if (codigosEnHoja.length + nuevos.length - ya > maxLineasHoja) {
    errores.add(
      const ErrorImport(
        0,
        null,
        'La hoja no puede tener más de $maxLineasHoja líneas.',
      ),
    );
  }
  return (filas: filas, errores: errores);
}
