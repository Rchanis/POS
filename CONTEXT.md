# POS para negocios pequeños

Punto de venta en la nube (SaaS) para negocios pequeños en Guatemala (tiendas, ferreterías, carnicerías, comida) que venden cualquier producto en la unidad que necesiten y llevan su inventario sin complicarse.

## Lenguaje

### Negocio y personas

**Negocio**:
La empresa que contrata y paga el SaaS; tiene sus propios productos, usuarios e inventario.
_Avoid_: Cliente (para este concepto), tenant, cuenta, tienda

**Usuario**:
Persona que entra al sistema en nombre de un Negocio, como Dueño o Cajero.
_Avoid_: Cuenta, empleado

**Dueño**:
Usuario con control total del Negocio, incluidos costos, configuración y anulaciones.
_Avoid_: Admin, administrador

**Cajero**:
Usuario que registra Ventas, sin acceso a costos; anula, devuelve o cambia precios solo con Autorización del Dueño.
_Avoid_: Vendedor, operador

**Dueño titular**:
El Dueño que firmó el alta del Negocio; solo soporte puede cambiarlo, y los demás Dueños no pueden desactivarlo.
_Avoid_: Dueño principal, administrador de la cuenta

**Autorización del Dueño**:
Permiso que un Dueño da en el momento, con su PIN en la misma Caja, para que un Cajero haga una acción reservada al Dueño; queda registrado quién la pidió y quién la autorizó.
_Avoid_: Aprobación, override, permiso de supervisor

**Régimen**:
Régimen del IVA del Negocio, General o Pequeño Contribuyente, que decide cómo se calcula y se muestra el impuesto.
_Avoid_: Tipo de contribuyente, categoría

**Guía de inicio**:
Pasos guiados que el Dueño sigue al dar de alta su Negocio, con unos obligatorios antes de vender y otros que puede dejar para después.
_Avoid_: Onboarding, asistente de alta, configuración inicial

**Primeros pasos**:
Lista en el inicio del Dueño con lo que se saltó en la Guía de inicio, que se marca sola al completarse.
_Avoid_: Checklist, pendientes, tareas

**Función opcional**:
Parte del sistema que el Dueño enciende o apaga para su Negocio (Encargos, Compras, Códigos del proveedor); apagada no aparece en ninguna pantalla, pero no borra nada.
_Avoid_: Módulo, plan, permiso

**Cliente**:
Persona que le compra al Negocio; registrarlo es opcional salvo para comprar al Fiado, que además requiere que el Dueño lo habilite.
_Avoid_: Comprador, consumidor

**Consumidor Final (CF)**:
Cliente que no da NIT ni CUI al comprar.
_Avoid_: Cliente genérico, mostrador

### Productos y medidas

**Producto**:
Algo que el Negocio vende y cuyas Existencias normalmente controla; puede marcarse para no llevar Existencias (un plato preparado, un servicio).
_Avoid_: Artículo, ítem, SKU

**Precio al vender**:
Casilla de un Producto con la que el Cajero escribe el precio al agregarlo a la Venta, partiendo de un precio sugerido opcional, sin Autorización del Dueño.
_Avoid_: Precio libre, precio abierto, producto de servicio

**Importación de catálogo**:
Carga de Productos y sus Presentaciones desde una planilla (Excel o CSV), con vista previa que el Dueño confirma antes de guardar.
_Avoid_: Carga masiva, migración

**Alta rápida**:
Crear un Producto con solo código de barras, nombre, precio y Unidad base, que queda en "Por completar" para terminarlo después.
_Avoid_: Producto temporal, producto rápido

**Unidad de medida**:
La unidad en la que se expresa una Cantidad de un Producto: pieza, metro, kilo, libra, porción, etc.
_Avoid_: Medida, presentación, UM

**Unidad base**:
La Unidad de medida en la que un Producto lleva sus Existencias y su Costo; es también su unidad de venta principal.
_Avoid_: Unidad principal, unidad de inventario

**Unidad de almacén**:
Unidad opcional de un Producto, con su Equivalencia, para ver y contar sus Existencias (162 lb = "3 cajas y 12 lb").
_Avoid_: Empaque, bulto

**Presentación**:
Otra forma de vender un Producto, con su propia Unidad de medida, Equivalencia y precio (la pieza de 6 m de un tubo que se vende por metro).
_Avoid_: Variante, empaque, unidad de venta secundaria

**Equivalencia**:
Cuántas Unidades base hay en una unidad de almacén, de Presentación o de compra (1 caja = 50 lb).
_Avoid_: Factor, conversión

**Cantidad**:
Cuánto de un Producto, expresado en su Unidad de medida; puede llevar decimales (2.5 metros).
_Avoid_: Unidades, piezas (cuando no lo son)

### Ventas y dinero

**Caja**:
Cada dispositivo registrado donde un Negocio vende, con su propia serie de números de Ticket (Caja 1, Caja 2); un dispositivo donde el Dueño solo administra no es Caja.
_Avoid_: Dispositivo, terminal, punto de venta

**Dar de baja**:
Quitarle a un dispositivo (Caja o de solo administrar) el acceso al Negocio, por pérdida, robo o cambio; al volver a conectarse sube sus Ventas pendientes y borra sus datos.
_Avoid_: Bloquear, borrar dispositivo, desvincular

**Reemplazar Caja**:
Registrar un dispositivo nuevo en lugar de una Caja dada de baja: hereda su nombre y Diseño de caja y empieza una serie nueva de Tickets.
_Avoid_: Migrar Caja, mover Caja

**Solo consulta**:
Estado de un Negocio que dejó de pagar después de los días de gracia: no vende ni abre Turno, pero el Dueño ve y exporta su información.
_Avoid_: Suspendido, bloqueado, modo lectura

**Diseño de caja**:
La forma en que una Caja muestra los Productos para vender: Botones con foto o Lista con buscador; la elige el Dueño para cada Caja.
_Avoid_: Tema, plantilla, modo

**Venta**:
Operación registrada en caja en la que un Cliente se lleva Productos a cambio de un pago o de Fiado.
_Avoid_: Transacción, orden, pedido, factura

**Ticket**:
Documento no fiscal de una Venta, impreso o compartido (WhatsApp, PDF).
_Avoid_: Recibo, factura, comprobante

**Anulación**:
Deshacer una Venta entera porque fue un error o el Cliente se arrepintió al momento; la Venta queda marcada como anulada, no se borra, y todo regresa a Existencias.
_Avoid_: Cancelación, borrar venta, void

**Devolución**:
Registro de los Productos de una Venta que el Cliente regresa, total o parcial, con el dinero que se le devuelve; la Venta sigue existiendo.
_Avoid_: Reembolso, nota de crédito (esa es de la Factura), cambio

**Ticket de devolución**:
Documento no fiscal de una Devolución, con el número del Ticket original, lo devuelto y cómo se devolvió el dinero.
_Avoid_: Nota de crédito, recibo de devolución

**Comprobante de pago**:
Foto o número de referencia que respalda el pago de una Venta (por ejemplo, una transferencia), cuando el Dueño lo pide para ese método de pago.
_Avoid_: Evidencia, voucher, Ticket

**Factura**:
Documento fiscal certificado ante la SAT (FEL) que el Negocio emite por cada Venta; en el MVP se emite fuera del POS.
_Avoid_: Ticket, comprobante

**Factura diaria**:
Factura única con la que el Pequeño Contribuyente junta sus Ventas menores de Q50 de un día.
_Avoid_: Factura resumen, factura global

**Fiado**:
Venta a crédito a un Cliente de confianza, que aumenta su Saldo.
_Avoid_: Crédito, cuenta por cobrar

**Saldo**:
Lo que un Cliente le debe al Negocio por Fiados menos sus Abonos.
_Avoid_: Deuda, balance

**Abono**:
Pago de un Cliente que reduce su Saldo.
_Avoid_: Pago parcial, cuota

**Saldo a favor**:
Saldo negativo de un Cliente, que nace de una anulación o devolución, de un Abono registrado sin conexión o del Anticipo de un Encargo cancelado, y que se usa en su próxima compra al Fiado o como Anticipo de otro Encargo.
_Avoid_: Crédito, anticipo

**Límite de Fiado**:
Saldo máximo que el Dueño le permite a un Cliente; al pasarlo, la caja avisa o bloquea según lo configure el Negocio.
_Avoid_: Línea de crédito, cupo

**Estado de cuenta**:
Lista en orden de los Fiados, Abonos y anulaciones de un Cliente, con el Saldo después de cada uno.
_Avoid_: Historial, extracto

**Ticket de Abono**:
Documento no fiscal de un Abono, con el Saldo anterior, el monto abonado y el Saldo nuevo.
_Avoid_: Recibo, comprobante de abono

**Turno**:
Lo que va de la apertura de una Caja, con su Fondo inicial, hasta su Corte de caja; cada Caja tiene a lo más un Turno abierto y toda Venta pertenece a uno.
_Avoid_: Sesión, jornada, caja abierta

**Fondo inicial**:
Efectivo con el que arranca un Turno, para dar vuelto.
_Avoid_: Base, sencillo, fondo de caja

**Entrada de efectivo**:
Dinero que se mete a la gaveta durante un Turno sin ser Venta ni Abono, con su motivo.
_Avoid_: Ingreso, depósito (y no confundir con la Entrada de mercadería)

**Salida de efectivo**:
Dinero que se saca de la gaveta durante un Turno, con su motivo (retiro del Dueño, pago a un repartidor).
_Avoid_: Gasto, retiro, egreso

**Corte de caja**:
Cierre de un Turno en el que se cuenta el efectivo a ciegas, se compara con el esperado y queda guardado el faltante o sobrante; no se edita.
_Avoid_: Cierre, arqueo, cuadre

**Corte forzado**:
Corte de caja que hace el Dueño para cerrar el Turno abierto de una Caja perdida o dada de baja, contando el efectivo que quedó en la gaveta.
_Avoid_: Cierre forzado, corte manual

**Ticket de corte**:
Documento impreso o compartido con el resumen de un Corte de caja.
_Avoid_: Reporte Z, comprobante de cierre

**Resumen de ventas**:
Reporte del Dueño con lo vendido en un periodo: Ventas, Devoluciones, Ventas netas y su desglose por método de pago, y aparte lo cobrado en Abonos.
_Avoid_: Reporte de ventas, cierre del día

**Ventas netas**:
Lo vendido en un periodo, sin las Ventas anuladas y menos las Devoluciones hechas en ese periodo; incluye lo vendido al Fiado.
_Avoid_: Ingresos, total vendido

**Ganancia**:
Ventas netas menos el Costo guardado en cada línea vendida; las líneas sin Costo no entran.
_Avoid_: Utilidad, margen (para el monto)

**Resumen diario**:
Notificación que cada Dueño recibe a la hora que elige con las cifras clave del día.
_Avoid_: Reporte diario, alerta

### Encargos y compras

**Encargo**:
Lo que un Cliente pide y el Negocio todavía no le entrega, sea un Producto o algo descrito con palabras; se vuelve Venta hasta que el Cliente lo recibe, y su precio puede cambiar hasta entonces.
_Avoid_: Pedido, orden, apartado, reserva

**Anticipo**:
Dinero que un Cliente deja por un Encargo antes de recibirlo; el monto lo decide el Negocio cada vez y no cuenta como Venta hasta la entrega.
_Avoid_: Abono (ese paga Fiado), depósito, enganche, seña

**Lista de compras**:
Lo que falta comprar, agrupado por proveedor, que junta los Encargos abiertos y los Productos con Existencias bajas; se va marcando lo que ya se compró.
_Avoid_: Orden de compra, pedido a proveedor

**Viaje de compras**:
Ida a la capital a comprar lo de la Lista de compras, con sus gastos (gasolina, comida) registrados aparte del Costo de los Productos.
_Avoid_: Ruta, gira

**Revisión de precios**:
Repaso de lo comprado, normalmente después de comprar, en el que se escribe lo que costó cada cosa, se ve qué cambió y se decide si cambia el precio al Cliente.
_Avoid_: Verificación, auditoría de precios

**Proveedor**:
A quien el Negocio le compra; un Producto puede tener varios, y una misma empresa cuenta como dos si se le compra de dos formas (PriceSmart empresas y PriceSmart como socio normal).
_Avoid_: Distribuidor, vendedor, tienda

**Código del proveedor**:
Código con el que un Proveedor identifica un Producto en su propio sistema (el número de artículo de PriceSmart); sirve para encontrarlo y confirmar su precio con ese Proveedor, y puede ser distinto en cada uno.
_Avoid_: Código de barras, SKU, código interno

**Precio confirmado**:
Lo que el Dueño vio que cuesta algo con un Proveedor, con su fecha y sin comprarlo todavía; sirve para comparar cuando se compre, no cambia el Costo ni el último precio pagado, y deja de usarse al registrar un precio pagado en ese Proveedor.
_Avoid_: Cotización, precio de lista

### Inventario

**Existencias**:
La Cantidad disponible de un Producto en el Negocio.
_Avoid_: Stock, inventario (para la cifra)

**Entrada**:
Registro de mercadería que llega al Negocio y aumenta Existencias.
_Avoid_: Compra, recepción, ingreso

**Ajuste**:
Corrección de Existencias por conteo físico, merma, robo o daño, con su motivo.
_Avoid_: Corrección, movimiento

**Conteo**:
Registro de las Cantidades contadas a mano de varios Productos, del que salen Ajustes con motivo Conteo físico cuando el Dueño lo aplica; puede pedirlo o programarlo el Dueño.
_Avoid_: Inventario físico, toma de inventario, auditoría

**Mínimo**:
Existencias de un Producto en o bajo las cuales aparece en la alerta de Existencias bajas.
_Avoid_: Stock mínimo, punto de reorden

**Costo**:
Lo que le cuesta al Negocio una Unidad base de un Producto, promediado entre sus Entradas; base del margen.
_Avoid_: Precio de compra
