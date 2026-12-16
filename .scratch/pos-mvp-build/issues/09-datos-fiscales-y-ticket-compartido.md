# 09: Datos fiscales y Ticket compartido

**What to build:** El Dueño guarda los datos fiscales del Negocio (NIT, razón social, nombre comercial, establecimiento, dirección, Régimen, frase de ISR, logo). Al cobrar, el Ticket se comparte por WhatsApp o PDF. El Ticket se arma como un modelo independiente del medio, para que la impresora (ticket 10) lo reuse.

**Blocked by:** 05 (Primera Venta de contado en la Caja)

**Status:** ready-for-agent

- [ ] El Ticket muestra logo, nombre del Negocio, número, líneas con Cantidad y unidad, total, método de pago y la leyenda "Este documento no es una factura"
- [ ] Régimen General desglosa el IVA incluido; Pequeño Contribuyente no lo desglosa
- [ ] El Ticket lleva un código de barras con su número
- [ ] Se comparte como PDF y por WhatsApp desde la Caja, también sin conexión
- [ ] El Cajero ve las Ventas del Turno abierto de su Caja y las reimprime o comparte
- [ ] Cambiar el Régimen pide conexión, muestra un aviso y aplica solo a las Ventas desde ese momento
- [ ] El modelo del Ticket se prueba sin pantalla ni impresora
