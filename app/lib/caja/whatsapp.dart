/// El teléfono como lo pide WhatsApp: solo dígitos y con código de país. Con 8 dígitos es de Guatemala.
/// Nulo si no se puede saber a quién escribirle.
String? telefonoDeWhatsapp(String telefono) {
  final limpio = telefono.trim();
  final digitos = limpio
      .replaceAll(RegExp(r'\D'), '')
      .replaceFirst(RegExp('^00'), '');
  if (digitos.length == 8) return '502$digitos';
  // Con 9 o 10 dígitos y sin + o 00 no se sabe de qué país es.
  final minimo = limpio.startsWith(RegExp(r'\+|00')) ? 9 : 11;
  final sirve =
      digitos.length >= minimo &&
      digitos.length <= 15 &&
      !digitos.startsWith('0');
  return sirve ? digitos : null;
}

/// Abre el chat con [mensaje] ya escrito; la persona lo envía. Si [telefono] no sirve, WhatsApp pide elegir a quién.
Uri enlaceDeWhatsapp(String telefono, String mensaje) => Uri.parse(
  'https://wa.me/${telefonoDeWhatsapp(telefono) ?? ''}'
  '?text=${Uri.encodeComponent(mensaje)}',
);
