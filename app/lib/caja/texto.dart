const _sinTilde = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n'};

/// Texto en minúsculas y sin tildes, para buscar sin importar cómo se escribió.
String normalizar(String texto) =>
    texto.toLowerCase().split('').map((c) => _sinTilde[c] ?? c).join();
