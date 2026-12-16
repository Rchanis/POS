/// a / b redondeado a la mitad alejándose de cero, con enteros exactos.
int dividirRedondeando(int a, int b) {
  if (b < 0) return dividirRedondeando(-a, -b);
  if (a < 0) return -dividirRedondeando(-a, b);
  return (2 * a + b) ~/ (2 * b);
}
