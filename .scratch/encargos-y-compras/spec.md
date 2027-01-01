# Spec: Encargos y compras en la capital

Status: ready-for-agent
Labels: ready-for-agent
Fuente: conversación con Raul (25/12/2026 y 31/12/2026), `CONTEXT.md`, el spec del MVP en `.scratch/pos-mvp/spec.md` y la demo `prototypes/demo-encargos.html`.

## Problem Statement

La tienda de los papás de Raul, en Salamá, Baja Verapaz, no vende solo lo que tiene. Los Clientes piden cosas, ellos van a la capital una o dos veces por semana a comprarlas (sobre todo en PriceSmart, como empresa y como socio normal, y con otros proveedores), y el Cliente paga cuando ya están en la tienda. Si es algo grande, paga la mitad antes. También mantienen Existencias de lo que más se vende. Mientras uno compra, otra persona puede seguir vendiendo.

El MVP cubre la venta de Existencias y el Fiado, pero no tiene dónde anotar lo que un Cliente pidió, el dinero que dejó, qué hay que comprar en el Viaje ni qué precio cambió desde que se le dio al Cliente.

## Solution

Un Encargo guarda lo que el Cliente quiere, su precio (que puede cambiar hasta la entrega) y sus Anticipos. Los Encargos abiertos y las Existencias bajas forman solos la Lista de compras, agrupada por Proveedor. En la tienda del Proveedor se marca lo comprado con un toque; después, en la Revisión de precios, se escribe lo que costó y el sistema dice qué cambió. Al tocar "Llegó", lo de los Clientes queda apartado y lo demás entra a Existencias. Al entregar se usa el Anticipo, se cobra el resto y nace la Venta.

## User Stories

### Encargos

1. Como Cajero, quiero anotar un Encargo con su Cliente y una o varias cosas, para que no se olvide.
2. Como Cajero, quiero anotar algo que no está en el catálogo con una descripción, una foto o un enlace, para no crear un Producto antes de tiempo.
3. Como Cajero, quiero pasar del buscador sin resultados a un Encargo nuevo con lo que escribí, para no repetirlo.
4. Como Dueño, quiero ver un precio sugerido a partir del costo y un porcentaje mío, y poder cambiarlo, para cotizar rápido.
5. Como Dueño, quiero cambiar el precio de un Encargo mientras no se entregue, porque el precio de compra siempre puede cambiar.
6. Como Cajero, quiero ver los Encargos por estado (por comprar, viene en camino, llegó una parte, listo para entregar), para responderle al Cliente.
7. Como Cajero, quiero avisar por WhatsApp que el Encargo llegó y cuánto falta pagar, para que venga por él.

### Anticipos

8. Como Cajero, quiero recibir un Anticipo de cualquier monto, con un botón de 50 %, o dejarlo sin Anticipo, porque se decide cada vez.
9. Como Cliente, quiero dejar varios Anticipos, para ir pagando algo grande.
10. Como Dueño, quiero que el Anticipo en efectivo cuente en la gaveta pero no como Venta, para que el Corte de caja cuadre sin inflar lo vendido.
11. Como Dueño, quiero ver cuánto dinero de Clientes tengo en Anticipos, para no gastarlo como si fuera mío.

### Lista de compras y Viaje

12. Como Dueño, quiero una Lista de compras que junte Encargos y Existencias bajas por Proveedor, para no armarla a mano.
13. Como Dueño, quiero agregar algo a mano y cambiar la Cantidad de lo que es para la tienda.
14. Como Dueño, quiero marcar algo como comprado con un toque, con o sin precio, para no atrasarme en la tienda.
15. Como Dueño, quiero pasar una línea a otro Proveedor y ver el último precio en cada uno, porque lo mismo se compra en PriceSmart empresas o como socio.
16. Como Dueño, quiero marcar "No había", para que quede para el próximo Viaje.
17. Como Dueño, quiero que la lista funcione sin señal y se sincronice después.
18. Como Dueño, quiero anotar el efectivo que saco para el Viaje y sus gastos, para saber cuánto queda de verdad.

### Revisión de precios

19. Como Dueño, quiero que me falte solo escribir los precios que no puse, con el recibo en la mano, al terminar de comprar.
20. Como Dueño, quiero que diga si el precio cambió y cuánto, contra el último precio en ese mismo Proveedor.
21. Como Dueño, quiero escribir el precio todavía en la tienda y preguntarle al Cliente en ese momento, cuando el cambio me parezca grande.
22. Como Dueño, quiero decidir si dejo el precio al Cliente o lo cambio, viendo cuánto gano con cada uno.

### Llegada y entrega

23. Como Dueño, quiero tocar "Llegó" y que lo de Clientes quede apartado y lo demás entre a Existencias.
24. Como Cajero, quiero entregar solo lo que llegó y dejar abierto lo demás.
25. Como Cajero, quiero que al entregar se use primero el Anticipo y me diga cuánto cobrar.
26. Como Cajero, quiero dejar el resto al Fiado si el Cliente tiene "Puede fiar".
27. Como Dueño, quiero cancelar un Encargo y decidir qué pasa con el Anticipo, y que lo ya comprado pase a Existencias.

### Código del proveedor

28. Como Dueño, quiero guardar el código con el que cada Proveedor conoce un Producto, para encontrarlo rápido.
29. Como Dueño, quiero ver ese código en la Lista de compras y en la Revisión de precios, para buscarlo en la tienda y en el recibo.
30. Como Dueño, quiero abrir la página del Proveedor desde el código, para confirmar el precio antes de comprar o de cotizar.
31. Como Dueño, quiero escribir el código en un Encargo de algo que no es Producto, para no tener que darlo de alta.
32. Como Dueño, quiero encontrar un Producto escribiendo el Código del proveedor.

### Funciones opcionales

33. Como Dueño de una tienda normal, quiero no ver Encargos, Compras ni Códigos del proveedor, para que el sistema siga sencillo.
34. Como Dueño, quiero encender solo las que uso, y apagarlas sin perder lo registrado.

## Implementation Decisions

- **Código del proveedor:** opcional, texto (puede llevar ceros al inicio), uno por cada par Producto y Proveedor. Una línea de Encargo que no es Producto guarda el suyo. No es el código de barras ni sirve para escanear en la caja. Entre PriceSmart empresas y PriceSmart socio se propone el mismo código, y se puede cambiar.
- **Enlace de búsqueda:** cada Proveedor puede tener una dirección con `{codigo}`, que el Dueño configura; solo se aceptan direcciones https y el código se escapa al armarla. Sin dirección, el código se muestra y se puede copiar.
- **Dirección de PriceSmart Guatemala** (probada el 31/12/2026): `https://www.pricesmart.com/es-gt/producto/x/{codigo}` lleva directo a la página del artículo con su precio; un código que no existe da "no encontrado". Es una dirección observada, no documentada por PriceSmart, y por eso es configurable. No se sabe si el precio de la página es el mismo que da PriceSmart empresas.
- **Confirmar precio es manual:** el sistema abre la página del Proveedor, la persona lee el precio y lo escribe. No se consulta ni se copia la página automáticamente. El precio confirmado guarda su fecha y sirve de costo estimado; no cambia el Costo ni cuenta como último precio pagado.
- **Funciones opcionales, por Negocio:** Encargos; Compras (Proveedores, Lista de compras, Viaje y Revisión de precios); y Códigos del proveedor, que necesita Compras. Un Negocio nuevo empieza con las tres apagadas. Solo el Dueño las cambia, en la configuración, y bajan a cada Caja con ella.
- **Apagar una función** la quita de menús, pantallas y avisos y no borra nada; al encenderla vuelve todo. Encargos no se puede apagar con Encargos abiertos ni Compras con un Viaje que tiene cosas compradas. Con Compras apagada, los Encargos siguen funcionando y se marcan "Llegó" uno por uno.

- **Encargo separado de Venta.** No descuenta Existencias, no lleva número de Ticket de Venta ni cuenta en Ventas netas. Cada entrega crea una Venta normal, con sus líneas, que queda enlazada al Encargo.
- **Estado por línea**, no por Encargo; el del Encargo se deduce. De la demo:

```
pendiente ─(comprado)─▶ comprado ─(Llegó)─▶ tienda ─(entrega)─▶ entregado
pendiente | comprado | tienda ─(cancelar)─▶ cancelado
comprado ─(quitar)─▶ pendiente
```

- **Precio:** siempre estimado hasta la entrega. No hay precio "fijo". El cambio nunca es automático y queda en el historial del Encargo.
- **Precio sugerido:** costo + porcentaje del Negocio, editable. 20 % es un supuesto de la demo, no un dato de la tienda.
- **Aviso de cambio:** cualquier diferencia se muestra, sin mínimo ni alarma. Se compara con el último precio en ese Proveedor o, si no hay, con el costo estimado del Encargo.
- **Anticipo:** documento propio, con método de pago y Comprobante, dentro de un Turno y en la serie de la Caja. No puede pasar de lo que falta. Se usa entero antes de cobrar el resto. En el Corte de caja suma al efectivo esperado en su propia línea, "Anticipos"; al entregar no se vuelve a sumar.
- **Entrega y pago:** el Anticipo usado aparece en la Venta como una forma de pago. El resto usa los métodos de siempre, incluido el Fiado con sus reglas y su Límite.
- **Sobra de Anticipo:** si al cerrar el Encargo queda dinero, se devuelve al Cliente.
- **Cancelar:** si no se consiguió, se devuelve todo el Anticipo. Si el Cliente ya no lo quiere, el Dueño elige devolverlo, dejarlo como Saldo a favor o quedárselo. Lo devuelto en efectivo resta del esperado del Turno; lo que se queda la tienda se registra aparte y no como Venta. Lo que ya se compró entra a Existencias; si no era Producto, se crea "Por completar".
- **Saldo a favor** ahora también nace de un Anticipo y sirve como Anticipo de otro Encargo, aunque el Cliente no tenga "Puede fiar". Amplía la regla del ticket 08 del MVP.
- **Proveedor:** nombre, teléfono y nota. PriceSmart empresas y PriceSmart socio son dos. Cada Producto recuerda su Proveedor habitual y el último precio en cada uno. Reemplaza el texto libre "de quién viene" de la Entrada; esto cambia la decisión 5 del ticket 09 del MVP, que dejaba fuera el catálogo de proveedores.
- **Lista de compras:** se calcula, no se guarda como documento. Se guarda lo marcado, lo agregado a mano y los cambios de Proveedor del Viaje.
- **Viaje de compras:** uno abierto a la vez. "Llegó" lo cierra, crea la Entrada de lo que va a Existencias y abre el siguiente. Lo que no tiene precio queda en "Entradas sin costo".
- **Apartado:** lo que llegó para un Encargo tiene su propio Costo, no entra a las Existencias disponibles y no se puede vender a otro.
- **Dinero del Viaje:** el efectivo sale como Salida de efectivo enlazada al Viaje. Los gastos no se reparten en el Costo de los Productos; se restan de la ganancia esperada del Viaje.
- **Sin conexión:** anotar Encargos de Clientes registrados, recibir Anticipos y marcar la Lista de compras. "Llegó", cancelar y crear Clientes piden conexión, igual que las Entradas y Devoluciones del MVP. La entrega se permite sin conexión solo para lo que la Caja ya sabe que está apartado.
- **Permisos:** el Cajero anota Encargos, recibe Anticipos y entrega; no ve costos, Viajes ni ganancias. Los papás son los dos Dueños. Cancelar un Encargo con Anticipo pide Autorización del Dueño.
- **WhatsApp:** se abre con el mensaje escrito y la persona lo envía. Nada se manda solo.
- **Diseño:** el de la pantalla de caja del ticket 07: barra oscura, contenido a la izquierda y panel a la derecha en computadora; barra abajo en celular.

## Testing Decisions

- Una buena prueba entra por una interfaz pública y comprueba cifras, estados y documentos, no detalles internos.
- Se usan las mismas fronteras del MVP, sin agregar otras: la **API propia** (Encargos, Proveedores, Viaje, llegada, cancelación), el **motor de la Caja** (Anticipos, entrega, corte, cola sin conexión) y la **batería de la capa de repositorios**.
- Escenarios imprescindibles: un Anticipo de Q1,470 y una entrega de Q3,240 cobran Q1,770 y la Venta es de Q3,240; dos entregas usan el Anticipo una sola vez; el corte cuadra con un Anticipo de un Turno y la entrega en otro; lo apartado no se vende a otro; cancelar algo ya comprado lo pasa a Existencias; marcar dos veces sin conexión no duplica la compra.
- Prior art: el repo todavía no tiene código ni pruebas.

## Out of Scope

- Órdenes de compra formales, crédito con proveedores y cuentas por pagar.
- Consultar precios o Existencias de PriceSmart automáticamente; solo se abre su página.
- Repartir los gastos del Viaje en el Costo de cada Producto.
- Más de un Viaje abierto a la vez.
- Que el Cliente haga su Encargo en línea, y mensajes automáticos.

## Further Notes

- **Falta preguntarle a los papás:** cómo ponen el precio de venta; si en PriceSmart empresas piden antes y recogen después (haría falta un estado "ya pedido"), y qué decide si algo se compra como empresa o como socio.
- **Falta confirmar con un contador:** cuándo hay que facturar un Anticipo. El spec solo trata la entrega como Venta y no decide lo fiscal.
- La demo no incluye Fiado, impresión, Corte de caja, permisos ni sincronización entre dispositivos. Es desechable y el producto se construye en Flutter.
