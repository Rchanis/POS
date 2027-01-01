# Spec: MVP del POS para negocios pequeños

Status: ready-for-agent
Labels: ready-for-agent
Fuente: el mapa `.scratch/pos-mvp/map.md` y sus tickets resueltos 01 a 17, `CONTEXT.md`, ADR 0001 y ADR 0002.

## Problem Statement

El dueño de un negocio pequeño en Guatemala (una tienda, una ferretería, una carnicería, un comedor; de 1 a 3 personas) vende cosas en unidades muy distintas: tubo por metro y por pieza de 6 m, clavo por libra y por caja, carne por libra que llega en cajas de kilos, lasaña por porción, refresco por unidad y por fardo. Hoy lleva las Ventas en un cuaderno o en una caja registradora que no entiende esas unidades, no sabe cuánto tiene de cada Producto ni cuánto gana, pierde la pista de lo que le fían los Clientes, y al final del día no sabe si el efectivo de la gaveta cuadra ni si un Cajero se quedó con algo. El internet se cae seguido, el celular o la compu son baratos, y los POS que existen son caros, complicados, pensados para un solo giro o dejan de vender cuando no hay conexión.

Además, la ley obliga a emitir FEL por cada Venta, y el Dueño necesita saber qué le falta facturar aunque lo haga fuera del POS.

## Solution

Un punto de venta en la nube (SaaS), como app nativa (Flutter) para celular, tablet y computadora, que sale primero en Android y Windows. Con él el Negocio:

- Da de alta sus Productos con una Unidad base y, si quiere, Presentaciones y Unidad de almacén con su Equivalencia, de forma que vende cualquier cosa en la unidad que necesita y las Existencias y el Costo se llevan siempre en Unidad base.
- Vende en una pantalla de caja con dos Diseños de caja (Botones con foto o Lista con buscador), con lector de código de barras, Cantidades con decimales o venta por monto, varios métodos de pago combinables (incluido el Fiado) y Ticket impreso en térmica o compartido por WhatsApp o PDF.
- Sigue vendiendo sin internet, sin límite de tiempo: las Ventas, los Abonos y los Turnos se guardan en la Caja y suben solos cuando vuelve la conexión.
- Lleva el Fiado de sus Clientes (Saldo, Abonos, Límite de Fiado, Estado de cuenta por WhatsApp).
- Lleva su inventario: descuento automático de Existencias, Entradas, Ajustes, Conteos a ciegas, Mínimo y alerta de Existencias bajas, Costo promedio y Ganancia.
- Abre y cierra Turnos por Caja con Fondo inicial y Corte de caja a ciegas que muestra faltantes y sobrantes.
- Separa lo que hace un Cajero de lo que hace el Dueño, con Autorización del Dueño por PIN en la misma Caja para anular, devolver, cambiar precios y lo demás reservado.
- Ve cinco reportes y recibe un Resumen diario en su celular.
- Ve en "Para facturar" qué Ventas le falta certificar como FEL fuera del POS, y las marca como facturadas. El Ticket siempre dice "Este documento no es una factura".

Nosotros damos de alta y cobramos a cada Negocio a mano desde un panel interno.

## User Stories

### Alta del Negocio y Guía de inicio

1. Como soporte, quiero crear un Negocio en un panel interno con su nombre, el correo y el teléfono del Dueño y su plan, para que el Dueño reciba un enlace y empiece sin darse de alta solo.
2. Como soporte, quiero marcar en el panel interno si un Negocio pagó, para que el sistema aplique los días de gracia y Solo consulta.
3. Como Dueño titular, quiero recibir un enlace por correo o WhatsApp para poner mi contraseña, para entrar a la app por primera vez.
4. Como Dueño, quiero que la Guía de inicio me pida primero el nombre del Negocio y su Régimen, para que los impuestos se calculen bien desde la primera Venta.
5. Como Dueño, quiero confirmar el aviso "Este sistema no emite facturas. Sigues obligado a emitir tu FEL", para entender que el POS no reemplaza mi facturador, y que mi confirmación quede guardada.
6. Como Dueño, quiero poner mi PIN de 4 dígitos durante la Guía de inicio, para poder autorizar acciones y cambiar de Usuario en la Caja.
7. Como Dueño, quiero registrar mi dispositivo como Caja o como "Solo administrar", para que solo los dispositivos donde se vende tengan Turno y serie de Tickets.
8. Como Dueño, quiero que la primera Caja se llame "Caja 1" con serie C1 y poder cambiarle el nombre, para reconocerla sin configurar nada.
9. Como Dueño, quiero que la guía me sugiera Botones con foto en celular y tablet y Lista con buscador en la compu, para elegir el Diseño de caja sin pensarlo mucho.
10. Como Dueño, quiero abrir el primer Turno en la guía con un Fondo inicial que puede ser Q0, para vender el mismo día.
11. Como Dueño, quiero saltar con "Después" los pasos de Productos, NIT, logo, impresora y Cajeros, para empezar a vender rápido.
12. Como Dueño, quiero que una guía interrumpida retome donde me quedé, para no repetir pasos.
13. Como Dueño, quiero que no se pueda vender en ningún dispositivo mientras falte un paso obligatorio, para no tener Ventas con datos fiscales incompletos.
14. Como Dueño cuyo primer dispositivo es "Solo administrar", quiero que la guía termine sin Turno y que "Registrar una Caja" quede primero en Primeros pasos, para hacer el Diseño de caja y el Turno en la Caja real.
15. Como Dueño, quiero una lista de Primeros pasos en mi inicio con lo que me salté, que se marque sola al completarse y que pueda ocultar, para no olvidar lo pendiente.
16. Como Dueño, quiero que mi Negocio arranque con Efectivo, Tarjeta, Transferencia y Fiado encendidos y sin Comprobante de pago, para no configurar métodos de pago al inicio.
17. Como Dueño, quiero que mi Negocio arranque vacío, con las Unidades de medida predefinidas y sin categorías ni datos de prueba, para no borrar nada inventado.
18. Como Dueño, quiero cambiar el Régimen después, con aviso y con conexión, y que aplique solo a las Ventas desde ese momento, para corregirlo sin alterar Ventas pasadas.
19. Como Dueño, quiero conectar mi impresora térmica e imprimir un Ticket de prueba, para confirmar que imprime bien antes de vender.

### Usuarios, PIN y cuentas

20. Como Dueño, quiero entrar con correo y contraseña, o con Google, para tener una cuenta que pueda recuperar.
21. Como Dueño, quiero recuperar mi contraseña con un enlace a mi correo, para no depender de soporte.
22. Como Dueño que perdió también su correo, quiero que soporte me recupere la cuenta verificando DPI y NIT, para no perder mi Negocio.
23. Como Dueño, quiero recibir un aviso en mi correo cada vez que un dispositivo nuevo entra como Dueño, para enterarme si alguien más entró.
24. Como Dueño, quiero crear Cajeros solo con nombre y PIN, para que mis empleados empiecen sin correo ni contraseña.
25. Como Dueño, quiero invitar a otro Dueño por correo o teléfono, para que mi socio o mi pareja tenga los mismos permisos con su propia cuenta.
26. Como Dueño, quiero desactivar a un Cajero que se fue sin borrarlo, para que lo que hizo quede a su nombre.
27. Como Dueño, quiero reiniciar el PIN de un Cajero que lo olvidó, para que siga trabajando.
28. Como Usuario, quiero cambiar mi propio PIN, para mantenerlo en secreto.
29. Como Dueño, quiero que dos Usuarios del mismo Negocio no puedan tener el mismo PIN, para que el PIN identifique a la persona.
30. Como Dueño, quiero que tras 5 intentos fallidos de PIN ese Usuario quede bloqueado 5 minutos en esa Caja, para frenar a quien adivina PINs.
31. Como Dueño, quiero poder desactivar a otro Dueño pero nunca al Dueño titular, y que siempre quede al menos un Dueño activo, para que nadie me quite mi Negocio.
32. Como Cajero, quiero entrar en una Caja eligiendo mi nombre y escribiendo mi PIN, para empezar a vender sin contraseñas.
33. Como Cajero, quiero que mi primer inicio de sesión en una Caja necesite internet y los siguientes solo mi PIN, para cambiarme de Usuario aunque no haya conexión.
34. Como Cajero, quiero un botón visible "Cambiar Usuario" que deje la Caja esperando PIN, para pasarle la Caja a un compañero.
35. Como Dueño, quiero que si desactivo a un Cajero o le cambio el PIN, una Caja sin internet se entere al sincronizar, y que lo hecho mientras tanto quede a su nombre.

### Productos, unidades y catálogo

36. Como Dueño, quiero que cada Producto tenga una Unidad base, fija una vez que tiene movimientos, para que Existencias y Costo se lleven siempre en la misma unidad.
37. Como Dueño, quiero agregar Presentaciones con su Unidad de medida, Equivalencia, precio y código de barras propios, para vender el tubo por metro y por pieza de 6 m.
38. Como Dueño, quiero que el precio de una Presentación se sugiera como precio base por Equivalencia y poder cambiarlo con un aviso suave ("al precio normal serían Q72"), para dar precio por mayor sin reglas de descuento.
39. Como Dueño, quiero una Unidad de almacén opcional con su Equivalencia, para ver y contar mis Existencias como "3 cajas y 12 lb".
40. Como Dueño, quiero unidades predefinidas (pieza, metro, centímetro, pie, pulgada, kilo, libra, onza, gramo, quintal, litro y galón) con sus conversiones estándar, para no escribir Equivalencias conocidas.
41. Como Dueño, quiero crear Unidades de medida propias (porción, bandeja, caja, rollo, docena), con o sin decimales, para vender cosas que no tienen unidad estándar.
42. Como Dueño, quiero que al agregar una unidad estándar como Presentación la Equivalencia se llene sola, para no equivocarme con kilos y libras.
43. Como Dueño, quiero que cada Unidad de medida diga si acepta decimales, hasta 3, para que no se venda 1.5 piezas pero sí 2.5 metros.
44. Como Dueño, quiero dar de alta mi primer Producto con un asistente de 7 pasos que usa su nombre en cada pregunta, para entenderlo sin ayuda.
45. Como Dueño, quiero que el asistente me sugiera la Unidad base según el nombre (tubo → metro, carne → libra), para avanzar con un toque.
46. Como Dueño, quiero que el asistente me ofrezca solo las Presentaciones que aplican a esa Unidad base y pregunte la Equivalencia solo cuando no hay conversión estándar, para no ver opciones sin sentido.
47. Como Dueño, quiero que me pregunten el Costo en la unidad en que me llega del proveedor ("¿cuánto le cuesta la pieza?") y que el sistema calcule el Costo por Unidad base, para no hacer cuentas.
48. Como Dueño, quiero escribir opcionalmente cuánto tengo ahora en Unidad de almacén más Unidad base, y que se registre como Entrada inicial, para empezar con Existencias correctas.
49. Como Dueño, quiero que solo nombre, Unidad base y precio sean obligatorios, para guardar un Producto aunque no sepa lo demás.
50. Como Dueño, quiero editar un Producto en una pantalla de frases ("Vendo Tubo PVC por metro a Q12 el metro") con una vista de cómo lo verá el Cajero, para entender el efecto de cada cambio.
51. Como Dueño, quiero marcar un Producto para no llevar Existencias, para vender comida preparada o servicios sin que descuenten ni alerten.
52. Como Dueño, quiero activar "Precio al vender" en un Producto, con un precio sugerido opcional, para que el Cajero escriba el precio de un servicio o un corte especial.
53. Como Dueño, quiero organizar mis Productos en categorías, para encontrarlos y mostrarlos en la caja.
54. Como Dueño, quiero importar mi catálogo desde un .xlsx o .csv con una fila por forma de venta, para cargar miles de Productos de una vez.
55. Como Dueño, quiero descargar una plantilla con encabezados y tres filas de ejemplo (tubo, clavo, refresco), para saber cómo llenar mi planilla.
56. Como Dueño, quiero una vista previa obligatoria que marque las filas con error y me deje importar solo las buenas, para no ensuciar mi catálogo.
57. Como Dueño, quiero descargar un archivo con las filas con error y su motivo, para corregirlas y subirlas de nuevo.
58. Como Dueño, quiero que los Productos que ya existen (por código o por nombre exacto) aparezcan como "ya existe" y elegir para todos actualizar o saltar, para no duplicar.
59. Como Dueño, quiero que la importación nunca cambie las Existencias de un Producto que ya existe, para que el inventario solo se mueva con Entradas, Ajustes y Conteos.
60. Como Dueño, quiero que se reconozcan abreviaturas comunes ("pza", "mts", "lb.") y que las palabras desconocidas me las pregunte una sola vez para asignarlas o crearlas, para importar planillas escritas a mano.
61. Como Dueño, quiero que las categorías que no existen se creen solas al importar, para no crearlas antes.
62. Como Dueño, quiero exportar mi catálogo en el mismo formato de la planilla, con Costo y Existencias actuales, para revisarlo en Excel o cambiar precios en bloque y volver a importarlo.
63. Como Dueño, quiero hacer un Alta rápida escaneando un código desconocido y escribiendo solo nombre, precio y Unidad base, también sin conexión, para vender aunque el Producto no esté dado de alta.
64. Como Dueño, quiero una lista "Por completar" con los Productos de Alta rápida y los que no tienen Costo o Existencias, para terminarlos después.
65. Como Dueño, quiero un ajuste "Alta rápida al vender", apagado por defecto, que permita al Cajero hacer el Alta rápida con mi Autorización, para decidir si confío en eso.

### Vender en la caja

66. Como Dueño, quiero elegir para cada Caja su Diseño de caja (Botones con foto o Lista con buscador), para que la tablet del mostrador use botones y la compu use la lista.
67. Como Dueño, quiero ajustar en Botones con foto el tamaño de los botones, foto o solo color, y el orden arrastrándolos, para acomodar la caja a mi negocio.
68. Como Dueño, quiero elegir en Lista con buscador si se muestran las Existencias, para que la lista no se llene de datos que no uso.
69. Como Cajero, quiero tocar un Producto por pieza sin Presentaciones y que se agregue 1, para vender rápido.
70. Como Cajero, quiero que en los demás Productos se abra una hoja para elegir la forma (por metro o pieza de 6 m) y escribir la Cantidad con un teclado numérico con decimales, para vender cualquier unidad.
71. Como Cajero, quiero cambiar en esa hoja entre Cantidad y Monto (Q) en unidades con decimales, para vender "Q20 de clavo" y que el sistema calcule 0.714 lb.
72. Como Cajero, quiero buscar Productos por nombre o código en los dos Diseños de caja, para encontrar lo que no está a la vista.
73. Como Cajero, quiero que el lector de código de barras agregue 1 de la forma de ese código en los dos diseños sin tocar nada, para vender escaneando.
74. Como Cajero, quiero que un código no registrado me diga "código no registrado" y me deje buscar por nombre, para seguir vendiendo.
75. Como Cajero, quiero ver la Venta en curso a la derecha en tablet y compu, y en una barra abajo en celular ("3 líneas · Q197.00 · Cobrar"), para saber siempre cuánto llevo.
76. Como Cajero, quiero tocar una línea para cambiar su Cantidad o quitarla, y vaciar la Venta en curso antes de cobrar, para corregir errores sin pedir permiso.
77. Como Cajero, quiero escribir el total de la línea de un Producto con Precio al vender, partiendo del sugerido, y que no acepte Q0, para cobrar servicios.
78. Como Cajero, quiero agregar una nota opcional a una línea con Precio al vender ("flete a zona 7") que salga en el Ticket, para explicar el cobro.
79. Como Cajero, quiero cambiar el precio de una línea o dar un descuento con Autorización del Dueño, y que la línea guarde el precio de lista, el cobrado y quién autorizó, para atender casos especiales con control.
80. Como Cajero, quiero que la Venta sea a Consumidor Final por defecto y poder escribir opcionalmente NIT o CUI y nombre, para no frenar la fila.
81. Como Cajero, quiero que la caja me avise cuando la Venta llega a Q2,500 o más que hace falta NIT o CUI, sin bloquear, para cumplir la regla de CF.
82. Como Cajero, quiero cobrar con uno o varios métodos de pago en la misma Venta y ver el vuelto en efectivo, para aceptar pagos mixtos.
83. Como Cajero, quiero capturar el Comprobante de pago (foto o número de referencia) cuando el Dueño lo pide para ese método, también sin conexión, para respaldar transferencias.
84. Como Cajero, quiero vender aunque las Existencias queden en negativo, para no perder la Venta por un inventario desactualizado.
85. Como Cajero, quiero que al cobrar se imprima el Ticket en la térmica o se comparta por WhatsApp o PDF, para entregarlo al Cliente.
86. Como Cliente, quiero un Ticket con el logo y nombre del Negocio, el número de Ticket, las líneas con Cantidad y unidad, el total, el método de pago y la leyenda "Este documento no es una factura", para saber qué compré.
87. Como Dueño en Régimen General, quiero que el Ticket desglose el IVA incluido (gravable = total / 1.12), para mostrar el impuesto correctamente.
88. Como Dueño Pequeño Contribuyente, quiero que el Ticket no desglose IVA, para cumplir mi Régimen.
89. Como Dueño, quiero que cada Caja numere sus Tickets en su propia serie ("C1-0042"), fija desde que se imprime, para que dos Cajas sin conexión no choquen.
90. Como Cajero, quiero que el Ticket lleve un código de barras con su número, para encontrar la Venta escaneándolo al anular o devolver.
91. Como Cajero, quiero ver y reimprimir o compartir las Ventas del Turno abierto de mi Caja, para dar una copia del Ticket.
92. Como Dueño, quiero que cada Venta guarde quién la hizo, el precio cobrado, el Costo del momento por línea y una copia del Régimen, para que nada cambie al sincronizar ni al cambiar precios o Costos después.

### Sin internet y sincronización

93. Como Cajero, quiero buscar Productos, vender de contado y al Fiado, recibir Abonos, capturar Comprobantes e imprimir Tickets sin internet, para no detener el negocio.
94. Como Cajero, quiero que la Caja suba cada Venta apenas hay internet, sin hacer nada, para que el Dueño vea todo pronto.
95. Como Cajero, quiero un aviso visible "tienes X Ventas pendientes de subir" a las 24 horas sin sincronizar, para buscar conexión.
96. Como Cajero, quiero que lo que pide conexión (Entradas, Ajustes, crear o editar Productos y Clientes, reportes, configuración, Anulaciones y Devoluciones) me diga claramente que necesita internet, para no perder tiempo.
97. Como Dueño, quiero que si dos Cajas venden las últimas Existencias sin conexión las dos Ventas valgan y las Existencias negativas aparezcan en Existencias bajas, para ajustarlas después.
98. Como Dueño, quiero que la primera vez en una Caja se bajen con internet el catálogo, los Clientes, la configuración y los PIN de los Dueños, para que luego funcione sin conexión.
99. Como Dueño, quiero que una foto de Comprobante perdida antes de subir deje la Venta marcada "comprobante pendiente", para saber qué revisar.
100. Como Dueño, quiero que los reportes avisen arriba qué Caja tiene Ventas o cortes sin subir ("Caja 2 sin sincronizar desde las 3:15 PM"), para no fiarme de cifras incompletas.

### Clientes y Fiado

101. Como Cajero, quiero registrar un Cliente con nombre y teléfono obligatorios y NIT/CUI y nota opcionales, con conexión, para venderle al Fiado o facturarle.
102. Como Cajero, quiero un aviso "Ya existe un Cliente con este teléfono. ¿Es el mismo?" al repetir un teléfono, para no duplicar Clientes sin querer.
103. Como Dueño, quiero ser el único que activa "Puede fiar" en un Cliente, para controlar a quién se le fía.
104. Como Dueño, quiero poner un Límite de Fiado opcional por Cliente y elegir para el Negocio si al pasarlo se avisa o se bloquea, para controlar el riesgo.
105. Como Cajero, quiero vender al Fiado a un Cliente con "Puede fiar", combinando el Fiado con otros métodos de pago, para que pague una parte y deba el resto.
106. Como Cajero, quiero que cuando el Límite bloquea solo se frene la parte fiada que pasa del límite, para cobrar el resto con otro método.
107. Como Cajero, quiero que el Dueño autorice con su PIN pasar el Límite bloqueado, y que la Venta quede marcada "autorizada sobre el límite", para no perder la Venta.
108. Como Cajero, quiero que el Dueño active en el momento con su PIN el Fiado de un Cliente nuevo, para atenderlo sin esperar.
109. Como Cajero sin internet, quiero ver el Saldo del Cliente con su fecha ("Saldo al 15/12 6:40 AM") y que el Límite solo avise, para seguir vendiendo.
110. Como Dueño, quiero que si al sincronizar un Cliente resultó sobre su Límite o con Saldo negativo me llegue un aviso, para revisarlo.
111. Como Cliente, quiero que el Ticket de una Venta fiada muestre lo fiado y mi Saldo nuevo, para saber cuánto debo.
112. Como Cajero, quiero un botón "Abono" en la caja y en la ficha del Cliente para registrar monto y método de pago, para que el Cliente pague lo que debe.
113. Como Cajero, quiero que con conexión no se acepte un Abono mayor que el Saldo, para dar vuelto en vez de crear Saldo a favor por error.
114. Como Cliente, quiero un Ticket de Abono con el Saldo anterior, el monto abonado y el Saldo nuevo, numerado en la serie de la Caja, para tener constancia.
115. Como Dueño, quiero ver el Estado de cuenta de un Cliente con Fiados, Abonos, anulaciones y devoluciones en orden y el Saldo después de cada uno, para explicarle su deuda.
116. Como Dueño, quiero un botón "Enviar estado de cuenta" que lo comparta por WhatsApp como texto desde la última vez que el Saldo quedó en cero (máximo 90 días, o Saldo y últimos 10 movimientos si es largo), para cobrar sin papel.
117. Como Dueño, quiero que un Saldo negativo se muestre como Saldo a favor y se use en la próxima compra al Fiado de ese Cliente, para no perder ese dinero.
118. Como Dueño, quiero que no se pueda borrar un Cliente con Saldo distinto de cero y que uno con Saldo cero se pueda desactivar conservando su historial, para no perder deudas.
119. Como Dueño, quiero una pantalla "Fiados" con los Clientes con Saldo ordenados por monto, los días desde su último Abono y una marca en los que pasaron su Límite, para saber a quién cobrar.

### Turno y Corte de caja

120. Como Cajero, quiero que el primer intento de vender sin Turno abierto me pida solo el Fondo inicial y siga con la Venta, para abrir sin pasos extra.
121. Como Dueño, quiero que cada Caja tenga a lo más un Turno abierto y que toda Venta, Abono, Devolución y Entrada o Salida de efectivo pertenezca a uno, para cuadrar la gaveta.
122. Como Cajero, quiero trabajar en el mismo Turno que un compañero cambiándonos con PIN, para no cortar en cada cambio de persona.
123. Como Cajero, quiero registrar Entradas y Salidas de efectivo con monto y motivo libre, para que el cuadre refleje el sencillo que metí o lo que se le pagó al repartidor.
124. Como Cajero, quiero un aviso "Turno abierto desde ayer, ¿hacer el corte?" que me deje seguir, para no olvidar cortar sin que me bloquee.
125. Como Cajero, quiero hacer el Corte de caja contando el efectivo a ciegas, escribiendo solo el total, y ver al guardar "Cuadra", "Faltante Q12.50" o "Sobrante Q5", para cerrar con honestidad.
126. Como Dueño, quiero que el esperado sea Fondo inicial + efectivo de Ventas (neto del vuelto) + Abonos en efectivo + Entradas de efectivo − Salidas de efectivo − Devoluciones en efectivo, para comparar con lo contado.
127. Como Dueño, quiero que el corte muestre los totales de los otros métodos de pago con su número de operaciones y señale las Ventas con comprobante pendiente, para revisarlos.
128. Como Dueño, quiero que los Abonos aparezcan en su línea "Abonos de Fiado" y lo fiado aparte como "Vendido al Fiado" sin sumar al dinero, para no confundir ventas con cobros.
129. Como Cajero, quiero indicar cuánto se queda en la Caja y que se proponga como Fondo inicial del siguiente Turno, anotando la diferencia si no coincide, para seguir la cadena del efectivo.
130. Como Cajero, quiero abrir y cortar el Turno sin internet, para cerrar aunque se caiga la conexión.
131. Como Dueño, quiero que el corte no se pueda editar y poder agregarle una nota, para que quede un registro confiable con aclaraciones.
132. Como Cajero, quiero imprimir o compartir un Ticket de corte con Caja, apertura y cierre, Fondo inicial, totales por método, Abonos, Fiado, Entradas y Salidas de efectivo, anuladas, devoluciones, esperado, contado, diferencia, lo que se queda y el rango de Tickets, sin Costo ni margen, para entregar el turno.
133. Como Dueño, quiero ver el desglose por Cajero dentro del corte, para saber quién vendió qué en el Turno.

### Anulaciones y Devoluciones

134. Como Cajero, quiero iniciar una Anulación o Devolución buscando la Venta por escaneo del Ticket, número, Cliente o Ventas recientes, y que el Dueño la autorice con su PIN, para atender al Cliente sin cambiar de Usuario.
135. Como Dueño, quiero anular una Venta entera solo mientras su Turno siga abierto, con motivo obligatorio, y que todo regrese a Existencias, para corregir errores de captura.
136. Como Dueño, quiero que una Venta anulada no se borre, quede marcada "anulada", salga "ANULADA" al reimprimirla y su número no se reutilice, para tener rastro.
137. Como Dueño, quiero registrar una Devolución total o parcial, por línea y por Cantidad, sin plazo duro pero con aviso si la Venta tiene más de 30 días, para atender reclamos.
138. Como Dueño, quiero que no se pueda devolver más de lo vendido menos lo ya devuelto y que lo devuelto se valúe al precio cobrado proporcional, para no pagar de más.
139. Como Dueño, quiero decidir por línea si lo devuelto regresa a Existencias al Costo guardado o va a pérdida como Merma o vencido o Daño, para que el inventario y las mermas sean reales.
140. Como Dueño, quiero que lo devuelto reste primero lo fiado del Saldo y lo que sobra se devuelva por el mismo método (o en efectivo) o quede como Saldo a favor, para devolver el dinero correctamente.
141. Como Dueño, quiero que la Devolución salga del Turno abierto de la Caja donde se hace, en su línea "Devoluciones" por método, sin tocar cortes cerrados, para que el cuadre sea correcto.
142. Como Cliente, quiero un Ticket de devolución con el número del Ticket original, lo devuelto, el monto, el método y mi Saldo nuevo si hubo Fiado, para tener constancia.
143. Como Dueño, quiero que Anulaciones y Devoluciones pidan conexión y solo apliquen a Ventas ya subidas, para que Saldo y Existencias no se desincronicen.
144. Como Dueño, quiero que al anular o devolver una Venta facturada el POS me avise que debo anular la FEL o emitir nota de crédito, y deje un pendiente en "Para facturar", para cumplir con la SAT.
145. Como Dueño, quiero que un cambio de producto sea una Devolución más una Venta nueva, para no aprender un flujo aparte.

### Inventario

146. Como Cajero o Dueño, quiero registrar una Entrada de varias líneas escaneando o buscando, en cualquier unidad del Producto, con "de quién viene" y nota opcionales, para subir las Existencias cuando llega mercadería.
147. Como Dueño, quiero corregir en la Entrada la Equivalencia real (la caja trajo 41.3 kg) y que las Existencias suban por la Cantidad real, para no arrastrar errores.
148. Como Cajero, quiero registrar Entradas solo con Cantidades, sin ver ni escribir Costo, para ayudar sin ver información del Dueño.
149. Como Dueño, quiero completar el Costo de las líneas en "Entradas sin costo" y que se promedie en ese momento, para mantener el Costo al día.
150. Como Dueño, quiero que el Costo sea promedio por Unidad base y que se reemplace si las Existencias están en cero o negativo al llegar la Entrada, para tener un Costo realista.
151. Como Dueño, quiero ver el margen nuevo de cada línea al registrar una Entrada, con aviso si baja y opción de editar el precio ahí mismo, para reaccionar a aumentos del proveedor.
152. Como Dueño, quiero anular una Entrada entera (no editarla), que reste sus Existencias y quede en el historial, para corregir una Entrada equivocada.
153. Como Dueño, quiero cambiar el Costo a mano desde el Producto y que quede en el historial, para corregir un Costo mal calculado.
154. Como Dueño, quiero hacer Ajustes con motivos fijos (Conteo físico, Merma o vencido, Daño, Robo o faltante, Consumo propio, Devolución a proveedor, Otro con nota) valuados al Costo del momento, para corregir Existencias y saber cuánto pierdo.
155. Como Dueño, quiero hacer un Conteo parcial eligiendo Productos por categoría, escaneo, Existencias bajas o todos, sin detener la venta, para revisar mi inventario.
156. Como Dueño, quiero que la diferencia del Conteo se calcule contra las Existencias del momento en que se contó cada Producto, para que lo vendido después no la altere.
157. Como Cajero, quiero contar a ciegas, escribiendo en Unidad de almacén más base, y mandar el conteo a revisar por partes, para que el Dueño lo apruebe.
158. Como Dueño, quiero revisar un Conteo del Cajero y aplicarlo todo o Producto por Producto, creando un Ajuste con motivo Conteo físico por cada diferencia, para decidir qué corregir.
159. Como Dueño, quiero guardar el avance de un Conteo largo y seguirlo después o desde otra Caja, para contar una ferretería en varios días.
160. Como Dueño, quiero pedir o programar un Conteo (una vez, cada semana o cada mes) que aparezca como tarjeta en el inicio de la Caja y quede "atrasado" si vence, sin acumularse, para que los Cajeros cuenten con regularidad.
161. Como Dueño, quiero poner un Mínimo opcional por Producto y ver la lista "Existencias bajas" con los que están en o bajo su Mínimo y los negativos, con un contador en mi inicio, para reponer a tiempo.
162. Como Dueño o Cajero, quiero ver el historial de un Producto (Ventas, Entradas, Ajustes, anulaciones, devoluciones, cambios de Costo) con quién lo hizo y las Existencias después de cada uno, viendo el Costo solo si soy Dueño, para entender cada movimiento.

### Para facturar

163. Como Dueño en Régimen General, quiero ver en "Para facturar" todas las Ventas pendientes por día con su desglose, para emitir su FEL fuera del POS.
164. Como Dueño Pequeño Contribuyente, quiero ver el total de las Ventas menores de Q50 para la Factura diaria y aparte las de Q50 o más y las que tienen NIT o CUI, para facturar lo que la ley pide.
165. Como Dueño, quiero marcar cada Venta o Factura diaria como "facturada", con el número de FEL opcional, para llevar el seguimiento.
166. Como Dueño, quiero que la pantalla destaque lo que lleva más tiempo pendiente según el plazo de 10 días, para no pasarme.
167. Como Dueño, quiero marcar hechos los pendientes "Anular FEL" o "Nota de crédito", para cerrar el seguimiento de las Ventas facturadas que anulé o devolví.

### Reportes y Resumen diario

168. Como Dueño, quiero una pantalla "Reportes" en cualquier dispositivo, pensada primero para celular, con periodos (Hoy, Ayer, Esta semana, Este mes, Mes pasado, rango) y filtros de Caja y Cajero, para revisar mi negocio donde esté.
169. Como Dueño, quiero un Resumen de ventas con Ventas, Devoluciones, Ventas netas, número de Ventas, desglose por método de pago (con el Fiado como uno más) y aparte "Cobrado de Fiados", para saber cuánto vendí y cuánto dinero entró.
170. Como Dueño, quiero Productos más vendidos por monto o por Ganancia, con Cantidad en Unidad base y en Unidad de almacén, sumando las Presentaciones a su Producto, para saber qué se mueve.
171. Como Dueño, quiero un reporte de Ganancia que reste el Costo guardado y deje fuera las líneas sin Costo mostrándolas aparte, para no inflar el margen.
172. Como Dueño, quiero un reporte de Cortes de caja con esperado, contado, diferencia y nota, y el total de faltantes y sobrantes por Cajero, para detectar problemas.
173. Como Dueño, quiero un reporte de Anulaciones y Devoluciones con quién pidió y quién autorizó, para vigilar las Autorizaciones.
174. Como Dueño, quiero que una Venta cuente en el día de su fecha y hora, que la anulada no cuente y que la Devolución reste en su propia fecha, para que los periodos cerrados no cambien.
175. Como Dueño, quiero descargar cada reporte en Excel y compartir el Resumen de ventas por WhatsApp como texto, para mandárselo a mi contador o socio.
176. Como Dueño, quiero abrir Existencias bajas, Fiados y Para facturar desde Reportes, para tener todo en un lugar.
177. Como Dueño, quiero recibir un Resumen diario como notificación a la hora que elijo (9:00 p. m. por defecto), apagable, con Ventas netas, número de Ventas, Ganancia, diferencias de cortes, Anulaciones y Devoluciones, Existencias bajas y Turnos abiertos, para enterarme sin abrir la app.
178. Como Dueño, quiero ver el detalle de una Venta con su Comprobante de pago y un filtro "Ventas sin comprobante", para revisar pagos dudosos.
179. Como Cajero, quiero no ver reportes, Costo ni margen, para que la información del Dueño quede protegida.

### Dispositivos, respaldo y pago

180. Como Dueño, quiero una pantalla Dispositivos con cada Caja y dispositivo de solo administrar, su última sincronización y el último Ticket recibido, para saber qué falta si se pierde uno.
181. Como Dueño, quiero Dar de baja un dispositivo perdido o robado, y que al reconectarse suba sus Ventas pendientes y luego borre sus datos, para cortar el acceso sin perder Ventas.
182. Como Dueño, quiero que las Ventas que suban tarde desde un dispositivo dado de baja valgan y queden marcadas, para no perder dinero registrado.
183. Como Dueño, quiero Reemplazar Caja en un dispositivo nuevo, heredando nombre y Diseño de caja con una serie nueva ("C2B-0001"), para seguir vendiendo sin choques de numeración.
184. Como Dueño, quiero hacer un Corte forzado del Turno abierto de una Caja perdida contando lo que quedó en la gaveta, para cerrar sus cuentas.
185. Como Dueño, quiero exportar toda mi información a un Excel con una hoja por tema, para tener mi propio respaldo o irme si quiero.
186. Como Dueño que no pagó, quiero 10 días de gracia vendiendo normal con aviso, para ponerme al día sin interrumpir el negocio.
187. Como Dueño en Solo consulta, quiero ver y exportar todo aunque no pueda vender ni abrir Turno, y que las Cajas terminen de subir sus Ventas, para no perder mi información.
188. Como Dueño, quiero avisos al correo a los 60 y 85 días de Solo consulta antes de que se borren mis datos a los 90, y que todo vuelva si pago antes, para tener oportunidad de reaccionar.
189. Como soporte, quiero un respaldo diario del servidor guardado 30 días, para recuperar un desastre.

### Idioma y presentación

190. Como Dueño, quiero ver fechas, números y moneda en formato de Guatemala (Q1,234.50, día/mes/año), para leerlos sin confusión.
191. Como equipo, queremos que todo texto de pantalla y del Ticket sea traducible desde el inicio, para lanzar otros idiomas sin reescribir.

## Implementation Decisions

### Arquitectura

- **App nativa Flutter** (ADR 0001), una sola base de código para celular, tablet y computadora. Lanzamiento en Android (Google Play) y Windows (Microsoft Store); iPhone/iPad y Mac después con el mismo código. Sin versión web ni code push en el MVP.
- **API propia** (ADR 0002): la app nunca habla con la base de datos ni usa kits de un proveedor (Firebase, Supabase). Toda lectura o escritura del servidor pasa por una **capa de repositorios** con interfaz propia; las reglas del negocio dependen de esa interfaz. Fuera de la capa, solo SQL relacional estándar. Se empieza con PostgreSQL.
- **El servidor es la fuente de verdad.** La base local de cada Caja es copia (catálogo, Clientes, configuración, PIN de Usuarios) y cola de lo hecho sin conexión; va detrás de su propia interfaz.
- **Panel interno** para soporte: crear Negocios, marcar pagos, cambiar el Dueño titular, recuperar cuentas.

### Módulos

Se construyen como módulos profundos, con interfaz chica y la lógica adentro:

1. **Medidas** (puro, compartido por la Caja y el servidor en concepto): Unidades de medida predefinidas y propias, conversiones estándar, Equivalencias, decimales permitidos por unidad (hasta 3), conversión entre Unidad base, Unidad de almacén y Presentación, formato "3 cajas y 12 lb", venta por monto (Cantidad = monto ÷ precio, redondeada a los decimales de la unidad).
2. **Precio e impuestos** (puro): total de línea con la Cantidad exacta redondeado al centavo al final de la línea; precio de Presentación sugerido = precio base × Equivalencia; IVA incluido siempre; en Régimen General gravable = total / 1.12 e IVA = total − gravable por línea; Pequeño Contribuyente sin desglose; aviso de CF desde el tope (Q2,500, parámetro).
3. **Motor de la Caja** (en la app, debajo de la pantalla): Venta en curso, cobro con varios métodos, Fiado contra Saldo conocido, Abonos, Turno, Entradas y Salidas de efectivo, Corte de caja, numeración de la serie de la Caja, Autorización del Dueño por PIN, cambio de Usuario y bloqueo de PIN, y la **cola de sincronización**. Funciona igual con y sin conexión para lo permitido sin internet, y rechaza lo que pide conexión.
4. **Sincronización**: la Caja sube cada operación apenas hay internet, en orden, con un identificador creado en el dispositivo (UUID) para que reintentar no duplique. El servidor acepta Ventas aunque dejen Existencias negativas o Saldos sobre el Límite, nunca recalcula precios y avisa al Dueño de los excesos. La Caja baja catálogo, Clientes, configuración y PIN de Dueños y Cajeros.
5. **Ventas** (servidor): registro de Ventas subidas, Anulación, Devolución, búsqueda por número de Ticket, Cliente o fecha, "Para facturar".
6. **Clientes y Fiado** (servidor): Clientes, "Puede fiar", Límite de Fiado, Saldo, Abonos, Saldo a favor, Estado de cuenta.
7. **Inventario** (servidor): Existencias por Producto en Unidad base, Entradas, Ajustes, Conteos, Costo promedio, Mínimo, Existencias bajas, historial por Producto.
8. **Catálogo** (servidor): Productos, Presentaciones, categorías, Alta rápida, "Por completar", Importación de catálogo y exportación.
9. **Negocio y Usuarios** (servidor): Negocio, Régimen, Guía de inicio, Primeros pasos, Usuarios, PIN, roles, dispositivos (Caja y Solo administrar), Dar de baja, Reemplazar Caja, estado de pago (normal, gracia, Solo consulta, borrado).
10. **Reportes** (servidor): los cinco reportes, exportación a Excel, texto para WhatsApp, Resumen diario por notificación.
11. **Documentos**: armado de Ticket, Ticket de Abono, Ticket de devolución y Ticket de corte, como modelo independiente del medio, que luego se imprime en térmica (Bluetooth clásico y BLE, USB, red; 32 o 48 columnas) o se comparte por WhatsApp o PDF. Todos los Tickets llevan la leyenda fija "Este documento no es una factura" (depende del país, no solo del idioma).

### Reglas de dominio que fijan el comportamiento

**Unidades y Costo**

- Cada Producto tiene una Unidad base, fija una vez que tiene movimientos. Existencias y Costo se guardan siempre en Unidad base. Al vender una Presentación se descuenta su Equivalencia.
- La Entrada usa cualquier unidad que el Producto ya tiene o una estándar convertible; la Equivalencia guardada es sugerencia y la Entrada guarda la Cantidad real.
- Costo promedio: (Existencias × Costo + Cantidad entrada × Costo entrada) ÷ (Existencias + Cantidad entrada). Si las Existencias son cero o negativas, el Costo de la Entrada reemplaza al anterior. Se guarda también el último costo.
- Una línea de Entrada sin Costo no cambia el Costo; al completarse se promedia contra las Existencias y el Costo de ese momento. Anular una Entrada no recalcula el Costo hacia atrás.
- Cada línea vendida, cada Ajuste y cada Devolución guardan el Costo del momento. El Costo de una Presentación es Costo base × Equivalencia.
- Productos que no llevan Existencias no descuentan, no alertan y no entran en Conteos.

**Venta**

- La Venta guarda: UUID del dispositivo, fecha y hora con -06:00, moneda GTQ, copia del Régimen, Caja, Turno, Usuario, número de Ticket de la serie de la Caja, receptor (CF, NIT o CUI, nombre), líneas (Producto, Presentación, Cantidad decimal, unidad de hasta 3 caracteres, descripción, nota, precio de lista, precio cobrado, descuento, total, gravable, IVA, Costo guardado, quién autorizó el cambio de precio), pagos por método con su Comprobante, totales, estado (vigente, anulada) y marcas ("autorizada sobre el límite", "comprobante pendiente", "subida desde un dispositivo dado de baja"). Reserva los campos FEL: estado, tipo, UUID, serie, número, certificador, número de acceso y XML. La Devolución enlaza su Venta original.
- El Negocio guarda NIT, razón social, nombre comercial, establecimiento, dirección, Régimen y frase de ISR, más la confirmación del aviso "no emite facturas".
- La Venta conserva el precio con que se cobró; sincronizar nunca la recalcula.
- La serie de Tickets es por Caja ("C1-0042"), fija desde el primer Ticket impreso; Reemplazar Caja empieza una serie nueva ("C2B-0001"). Ticket, Ticket de Abono y Ticket de devolución comparten la serie de la Caja. Un número anulado no se reutiliza.

**Turno y Corte de caja**

- A lo más un Turno abierto por Caja. Sin Turno no se vende, no se recibe Abono, no se registra Devolución ni Entrada o Salida de efectivo.
- Esperado en efectivo = Fondo inicial + efectivo de Ventas (neto del vuelto) + Abonos en efectivo + Entradas de efectivo − Salidas de efectivo − Devoluciones en efectivo. Las Ventas anuladas del Turno no cuentan.
- Conteo a ciegas de un solo total; la diferencia se guarda y no bloquea. El corte no se edita; solo admite notas del Dueño. Lo que se queda en la Caja se propone como Fondo inicial del siguiente Turno.
- La Devolución entra en el Turno abierto de la Caja donde se hace; los cortes cerrados no se tocan.
- Corte forzado: lo hace el Dueño desde el servidor para la Caja perdida o dada de baja, con las Ventas que subieron.

**Fiado**

- Fiado es un método de pago combinable. Al bloquear por Límite, solo se frena la parte fiada que lo pasa. Sin conexión el Límite solo avisa.
- Abono al Saldo total; con conexión no puede pasar el Saldo. Un Saldo negativo es Saldo a favor, que se usa en la próxima compra al Fiado.
- Anular o devolver una Venta fiada resta primero lo fiado del Saldo con un movimiento visible.

**Anulación y Devolución**

- Anulación: Venta entera, solo con su Turno abierto, con conexión, con motivo, todo regresa a Existencias al Costo guardado.
- Devolución: por línea y Cantidad, en la unidad vendida, hasta lo vendido menos lo ya devuelto, al precio cobrado proporcional; aviso a los 30 días (parámetro). Cada línea regresa a Existencias al Costo guardado sin tocar el Costo promedio, o va a pérdida con motivo Merma o vencido o Daño. Dinero: primero lo fiado, luego el mismo método (o efectivo) o Saldo a favor si el Cliente tiene "Puede fiar".
- Si la Venta estaba facturada, se crea un pendiente "Anular FEL" o "Nota de crédito" en "Para facturar" (o un aviso para corregir la Factura diaria).

**Permisos**

- Dos roles fijos, Dueño y Cajero; varios Dueños posibles, al menos uno activo; el Dueño titular solo cambia por soporte.
- Con Autorización del Dueño (PIN de un Dueño en la misma Caja, también sin conexión salvo lo que ya pide conexión): Anulación, Devolución, pasar el Límite de Fiado bloqueado, activar "Puede fiar" a un Cliente nuevo, cambiar precio o dar descuento, y Alta rápida al vender si el ajuste está encendido. Queda registrado quién pidió y quién autorizó.
- Solo con sesión de Dueño: Ajustes, aplicar Conteos, Costo, Entradas sin costo, Mínimo, catálogo y precios, configuración, Usuarios, "Para facturar", Fiados y Límites, notas al corte, reportes, Dispositivos, exportar, Importación de catálogo, cambiar el Régimen.
- El Cajero no ve Costo, margen ni reportes; ve solo las Ventas del Turno abierto de su Caja, y otras solo por número, escaneo o Cliente.
- PIN de 4 dígitos, único por Negocio; bloqueo de 5 minutos en esa Caja tras 5 intentos fallidos.

**Qué pide conexión**

- Sin conexión: buscar Productos, vender de contado y al Fiado (Clientes registrados), recibir Abonos, Comprobante de pago, Ticket, abrir y cortar Turno, Entradas y Salidas de efectivo, Alta rápida del Dueño, cambio de Usuario por PIN, Autorización del Dueño.
- Con conexión: Entradas de mercadería, Ajustes, Conteos, crear o editar Productos y Clientes, Importación de catálogo, reportes, configuración, Anulaciones y Devoluciones, "Para facturar", primer inicio de sesión de cada Usuario en una Caja.
- Aviso a las 24 horas sin sincronizar.

**Estado de pago del Negocio**

```
normal ──(vence el pago)──▶ gracia (10 días, vende con aviso)
gracia ──(10 días sin pago)──▶ solo_consulta (no vende ni abre Turno; ve, exporta, sube pendientes)
solo_consulta ──(90 días)──▶ borrado   (avisos a los 60 y 85 días)
gracia | solo_consulta ──(paga)──▶ normal
```

**Parámetros ajustables sin cambiar el diseño**: tope de CF (Q2,500), plazo para facturar (10 días), aviso de Devolución (30 días), aviso sin sincronizar (24 h), días de gracia (10), días de Solo consulta (90).

### Contratos de la API (forma, no detalle)

- La API agrupa recursos por Negocio y autentica cada dispositivo registrado (Caja o Solo administrar); un dispositivo dado de baja recibe una respuesta que le ordena subir lo pendiente y borrar sus datos.
- Un endpoint de **subida de la cola** recibe lotes de operaciones de una Caja (Venta, Abono, apertura de Turno, Entrada o Salida de efectivo, Corte de caja, Alta rápida), cada una con su UUID; es idempotente por UUID y responde qué aceptó y qué avisos generó.
- Un endpoint de **bajada** entrega a la Caja los cambios del catálogo, Clientes con Saldo y su fecha, configuración y Usuarios con sus PIN (guardados de forma segura), desde una marca de sincronización.
- Las operaciones con conexión (Anulación, Devolución, Entrada, Ajuste, Conteo, catálogo, reportes, configuración) son llamadas directas que fallan claramente sin conexión.

## Testing Decisions

- **Qué es una buena prueba**: entra por una interfaz pública y comprueba comportamiento observable (cifras, documentos, estados, errores), nunca detalles internos. Usa los ejemplos del dominio (tubo por metro y pieza de 6 m, clavo por libra y caja de 50 lb, carne en cajas de kilos vendida por libra, refresco y fardo de 12, lasaña por porción) para que las pruebas se lean como las reglas de los tickets.
- **Fronteras de prueba** (confirmadas con Raul el 16/12/2026):
  1. **La API propia**: la mayoría de las reglas del servidor (Fiado, inventario y Costo, Anulación y Devolución, permisos, Para facturar, reportes, importación, estado de pago, sincronización) se prueban llamando a la API como lo hará la app, contra una versión en memoria y contra PostgreSQL de la capa de repositorios.
  2. **El motor de la Caja**: lo que pasa en el dispositivo (Venta en curso, precio e impuestos, venta por monto, Fiado contra Saldo conocido, Turno y Corte de caja, numeración, Autorización por PIN y bloqueo, cola sin conexión) se prueba por la interfaz del motor, debajo de la pantalla, con una API falsa que puede estar "sin conexión".
  3. **La batería de la capa de repositorios** que ya exige el ADR 0002: las mismas pruebas corren contra cada versión de la capa (en memoria y PostgreSQL).
- **Escenarios de punta a punta imprescindibles**: dos Cajas venden las últimas Existencias sin conexión y ambas Ventas valen; un Abono sin conexión deja Saldo a favor al sincronizar; reintentar la subida no duplica Ventas; una Devolución de una Venta mixta (efectivo y Fiado) resta primero lo fiado y cuadra el corte del Turno actual; Reemplazar Caja no choca con Ventas viejas que suben tarde.
- **Pantallas**: pruebas de widgets de Flutter solo donde la disposición es una decisión (Venta en curso a un lado o abajo según el ancho, hoja de Cantidad con cambio Cantidad / Monto). Las impresoras se prueban a mano con 2 o 3 modelos baratos que se venden en Guatemala (Bluetooth clásico o BLE, tildes y ñ, 32/48 columnas).
- **Prior art**: el repo todavía no tiene código ni pruebas. Las primeras pruebas de cada frontera sirven de modelo para las demás.

## Out of Scope

- Certificar Facturas (FEL) desde el POS: será el primer mapa después del MVP. En el MVP el Negocio factura fuera y el POS guarda los campos FEL reservados.
- Varias sucursales por Negocio.
- Órdenes de compra. Los Proveedores, Encargos y Lista de compras van en su propio spec (`.scratch/encargos-y-compras/spec.md`).
- Cobro automático de la suscripción, pasarela de pagos y planes de autoservicio; los planes y precios están sin definir.
- Balanza conectada y gaveta de dinero.
- Campos personalizados por Producto.
- Aprobación a distancia desde el celular del Dueño.
- Versión web, code push y lanzamiento en iPhone/iPad y Mac.
- Plantillas de catálogo por giro, deshacer una importación, recetas que descuentan ingredientes, conteo rotativo.
- Portal del Cliente, recordatorios automáticos de Fiado, WhatsApp automático, PDF de reportes, ventas por hora o día de la semana.
- Verificación en dos pasos, bloqueo por inactividad, restauración de respaldos por el Dueño.
- Gastos contables (las Salidas de efectivo no lo son).
- Notificaciones push de Existencias bajas o de Conteos; el único push del MVP es el Resumen diario.

## Further Notes

- Este spec junta las decisiones de los tickets 01 a 17 del mapa `.scratch/pos-mvp/map.md`; ante una duda de detalle, manda el ticket.
- Prototipos desechables de referencia: alta de Producto (ticket 03) y pantalla de caja (ticket 07, también en los archivos del proyecto como `prototypes/pantalla-caja-prototype.html`). Solo deciden la disposición; se construye en Flutter.
- Pendiente de verificar en desarrollo: impresión en iPhone solo con BLE, red o MFi.
- Planes y precios (cuántos Usuarios por plan, límites) siguen sin definir y no bloquean el desarrollo.
- El MVP sale solo en español, pero los textos se escriben traducibles desde el primer día.
- Siguiente paso sugerido: dividir este spec en tickets de implementación, empezando por los módulos puros (Medidas, Precio e impuestos) y el motor de la Caja.
