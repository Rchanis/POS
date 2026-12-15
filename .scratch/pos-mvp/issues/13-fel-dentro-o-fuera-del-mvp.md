# ¿La FEL sigue fuera del MVP?

Type: grilling
Status: resolved
Blocked by: —

## Question

La investigación del ticket 01 indica que en Guatemala hay que facturar todas las ventas, también a Consumidor Final, y que esa factura solo puede ser FEL. Vender "sin factura" sería ilegal para la mayoría de los Negocios. Con eso en mente:

- ¿La FEL sigue fuera del MVP (el Negocio factura por otro medio, por ejemplo el portal gratuito de la SAT, y el POS solo le facilita los datos: el total diario del Pequeño Contribuyente y los datos de cada Venta)?
- ¿O entra al MVP como complemento, aunque sea básico?
- ¿Cómo se comunica al Negocio que el Ticket no es una factura?

También hay que confirmar con un contador guatemalteco las dudas marcadas en la investigación (tope de CF, plazo para certificar después) y decidir si "precios incluyen IVA" deja de ser configurable.

## Answer

**La FEL queda fuera del MVP, pero con fecha**: es el primer mapa después del MVP. El Negocio emite su FEL fuera del POS (con el facturador de la SAT o con su certificador), y el POS le facilita los datos y el seguimiento. Desde el MVP, la Venta guarda todos los campos que pide el ticket 01, incluidos los campos FEL reservados.

- **El Ticket no es una Factura.** Todos los Tickets llevan la leyenda fija "Este documento no es una factura", que no se puede configurar. Al configurar el Negocio aparece un aviso: "Este sistema no emite facturas. Sigues obligado a emitir tu FEL". El Dueño lo confirma al dar de alta el Negocio, y esa confirmación queda guardada.
- **Precios siempre con impuestos incluidos.** "Precios incluyen IVA" deja de ser configurable.
- **Dos Regímenes.** El Negocio indica el suyo al darse de alta:
  - General (12 %): el Ticket desglosa el IVA por línea (gravable = total / 1.12).
  - Pequeño Contribuyente (5 %): el Ticket no desglosa el IVA, y el POS ofrece la Factura diaria.
- **Datos del Cliente en la caja.** Por defecto, la Venta es a Consumidor Final (CF) y no pide nada. Hay un campo opcional para NIT o CUI y nombre. Si la Venta llega a Q2,500 o más, la caja **avisa** que hace falta NIT o CUI, pero no bloquea la Venta.
- **Pantalla "Para facturar" con seguimiento.** Muestra lo pendiente por día:
  - Pequeño Contribuyente: el total de las Ventas menores de Q50 para la Factura diaria, más la lista de las Ventas de Q50 o más y de las que tienen NIT o CUI.
  - Régimen General: todas las Ventas, con su desglose.

  Cada Venta, y cada Factura diaria, se puede marcar como "facturada", con el número de la FEL si se quiere. La pantalla destaca lo que lleva más tiempo pendiente.
- **Las dudas fiscales las resolvió el usuario**, así que no hace falta un ticket de contador:
  - el tope de CF sigue en **Q2,500**;
  - el plazo para certificar después es de **10 días**, que reemplaza al de 3 a 5 días de la investigación del ticket 01;
  - el enfoque de Ticket no fiscal y FEL emitida fuera del POS **es aceptable**.

  El tope y el plazo se guardan como parámetros que se pueden ajustar sin cambiar el diseño.
- **Glosario**: se actualizó **Factura** y se agregaron **Régimen**, **Consumidor Final** y **Factura diaria** en `CONTEXT.md`.
- **Afecta a otros tickets**:
  - Anulaciones y devoluciones (11): qué pasa al anular una Venta ya marcada como facturada.
  - Permisos (12): marcar como facturada es acción del Dueño.
