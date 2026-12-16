# Alta de un Negocio nuevo

Type: grilling
Status: resolved
Blocked by: 15

## Question

¿Cuáles son los primeros pasos guiados para que el Dueño empiece a vender el mismo día? Definir el orden y qué es obligatorio: datos del Negocio (nombre, logo, NIT, Régimen), aceptar el aviso "no es una factura", crear la primera Caja y su Diseño de caja, métodos de pago, conectar la impresora, invitar Cajeros, cargar Productos y abrir el primer Turno. ¿Qué se puede saltar y completar después? Recordar que el alta y el cobro del Negocio son a mano.

## Comments

- Del ticket 04: el primer uso y el inicio de sesión piden internet; luego PIN.
- Del ticket 07: el Dueño elige el Diseño de caja por Caja.
- Del ticket 10: sin Turno no se vende; el Turno abre con Fondo inicial.
- Del ticket 12: PIN de 4 dígitos; varios Dueños posibles.
- Del ticket 13: el Dueño confirma la leyenda "no es una factura" al darse de alta; se aceptan los dos Regímenes.

## Answer

Resuelto por conversación con Raul (15/12/2026). Base: ticket 04 (primer uso con internet, luego PIN), ticket 07 (Diseño de caja por Caja), ticket 10 (Turno y Fondo inicial), ticket 12 (PIN, varios Dueños, "Registrar como Caja" o "Solo administrar"), ticket 13 (aviso "no es una factura" y Régimen) y ticket 15 (formas de cargar el catálogo). Términos nuevos en `CONTEXT.md`: Guía de inicio y Primeros pasos.

**Quién crea el Negocio**

1. Nosotros, desde un **panel interno**: nombre del Negocio, correo y teléfono del Dueño, y el plan. Al Dueño le llega un enlace por correo o WhatsApp, pone su contraseña y en la app empieza la **Guía de inicio**. El Dueño no puede darse de alta solo. El panel interno también es donde marcamos si un Negocio pagó.

**Pasos obligatorios antes de vender**, en este orden:

2. Nombre del Negocio y Régimen.
3. Confirmar el aviso "Este sistema no emite facturas. Sigues obligado a emitir tu FEL" (queda guardada la confirmación, ticket 13).
4. PIN del Dueño.
5. Registrar el dispositivo como Caja (o "Solo administrar") y elegir su Diseño de caja. La primera Caja se llama "Caja 1" con serie C1; el Dueño puede cambiar el nombre, y la serie queda fija desde el primer Ticket impreso. Diseño sugerido: Botones con foto en celular y tablet, Lista con buscador en la compu.
6. Abrir el primer Turno con su Fondo inicial; Q0 es válido.

7. **Si el primer dispositivo es "Solo administrar"**, la guía termina sin Turno y "Registrar una Caja" queda primero en Primeros pasos; el Diseño de caja y el Turno se hacen en esa Caja.
8. **Guía interrumpida**: retoma donde se quedó, con lo ya guardado. Mientras falte un paso obligatorio no se vende en ningún dispositivo.

**Pasos opcionales** (se ofrecen en la guía con un botón "Después")

9. **Productos**: las tres formas del ticket 15 (Importación de catálogo, Alta rápida, asistente). Si se salta, el Dueño vende el mismo día haciendo el Alta rápida desde la Venta.
10. **NIT y logo**: opcionales. Sin NIT el Ticket no lo muestra; se pide en Primeros pasos porque la FEL lo necesitará.
11. **Impresora**: con Ticket de prueba. Mientras no la conecte, el Ticket se comparte por WhatsApp o PDF.
12. **Cajeros**: solo nombre y PIN, que pone el Dueño; sin correo ni contraseña, porque el Cajero solo entra en una Caja. Un segundo Dueño sí se invita por correo o teléfono porque tiene cuenta propia.

**Valores iniciales**

13. Métodos de pago: Efectivo, Tarjeta, Transferencia y Fiado encendidos (el Fiado solo funciona con Clientes que tengan "Puede fiar"); Comprobante de pago apagado en todos.
14. Sin datos de prueba: el Negocio arranca vacío, con las Unidades de medida predefinidas y sin categorías.

**Primeros pasos**

15. Lista en la pantalla de inicio del Dueño con lo que se saltó (registrar una Caja, logo, NIT, impresora, Cajeros, Productos, "Por completar"). Se marca sola al completarse y el Dueño la puede ocultar.

**Después del alta**

16. **Cambiar el Régimen**: solo el Dueño, con conexión y con aviso. Aplica a las Ventas desde ese momento; las anteriores conservan su Régimen.
17. **Negocio que deja de pagar**: se decide en el [ticket 17](17-respaldo-y-seguridad-datos.md), para no decidirlo dos veces.

**Afecta a otros tickets**: complementa el ticket 13 (el Régimen se puede cambiar y cada Venta guarda el suyo) y el ticket 12 (el Cajero se crea solo con nombre y PIN).
