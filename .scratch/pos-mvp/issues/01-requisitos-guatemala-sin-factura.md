# Qué exige Guatemala para vender sin factura y qué guardar para emitir FEL después

Type: research
Status: resolved
Blocked by: —

## Question

¿Qué obligaciones fiscales tiene un negocio pequeño en Guatemala cuando vende sin emitir Factura? Revisar: IVA 12 % (general) frente a Pequeño Contribuyente 5 %, si los precios al público deben incluir IVA, si un Ticket no fiscal es válido o debe decir algo en particular, y qué datos tiene que guardar cada Venta (NIT o CF del Cliente, desglose de impuestos, etc.) para poder certificarla como FEL más adelante a través de un certificador. Resultado: los datos que debe tener el modelo de Venta y las reglas de impuestos que el MVP debe aplicar.

## Answer

Detalle completo, con fuentes y dudas: `.scratch/pos-mvp/research/01-requisitos-guatemala-sin-factura.md` en la rama `research/requisitos-guatemala-sin-factura`. Muchas fuentes son secundarias porque la red bloqueó el portal de la SAT y los textos legales; solo los esquemas FEL de la SAT se leyeron directamente.

- **Vender sin factura no es legal en general.** La Ley del IVA (art. 29) obliga a facturar todas las ventas, también a Consumidor Final, y hoy eso solo puede hacerse con FEL. No emitirla se castiga con el cierre del negocio. El Ticket debe decir "Este documento no es una factura", y el Negocio sigue obligado a emitir su FEL por otro medio.
- **Excepción del Pequeño Contribuyente**: puede juntar las ventas menores de Q50 en una sola factura diaria (art. 49), salvo que el cliente pida la suya.
- **Régimen general**: el IVA del 12 % va siempre incluido en el precio. Por línea: gravable = total / 1.12 e IVA = total − gravable. Se recomienda que "precios incluyen IVA" no sea configurable.
- **Pequeño Contribuyente**: paga 5 % sobre ingresos. Su Ticket no cobra ni desglosa IVA.
- **Consumidor Final (CF)**: solo para ventas menores de Q2,500. Desde ese monto se pide NIT o CUI (dudoso: podría haber cambiado en 2024).
- **Certificar después**: tiene un margen corto (unos 3 a 5 días y dentro del mismo mes), salvo contingencia. Anular solo es posible antes de vencer la declaración del IVA; después se usa nota de crédito.
- **La Venta debe guardar**:
  - UUID creado en el dispositivo, fecha y hora con -06:00, moneda GTQ y una copia del régimen del Negocio.
  - Receptor: tipo, NIT, CUI o CF, y nombre.
  - Por línea: B/S, Cantidad decimal, unidad de máximo 3 caracteres, descripción, precio unitario con IVA, descuento, total, gravable e IVA.
  - Totales, estado y anulación, y un enlace a la Venta original en devoluciones.
  - Campos FEL reservados: estado, tipo, UUID, serie, número, certificador, número de acceso y XML.
- **El Negocio debe guardar**: NIT, razón social, nombre comercial, establecimiento, dirección, régimen de IVA y frase de ISR.
