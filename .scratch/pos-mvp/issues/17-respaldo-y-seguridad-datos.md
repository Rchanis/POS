# Respaldo y seguridad de los datos

Type: grilling
Status: resolved
Blocked by:

## Question

¿Qué pasa con los datos del Negocio si se pierde, se roba o se cambia un celular o una compu? Definir: cómo se recupera la cuenta del Dueño, qué pasa con las Ventas sin sincronizar de un dispositivo perdido, cómo se quita el acceso a un dispositivo o a un Cajero que se fue, si el Dueño puede exportar toda su información (y en qué formato), y qué pasa con los datos si el Negocio deja de pagar.

## Answer

Resuelto por conversación con Raul (15/12/2026). Base: ticket 04 (sin conexión, la Caja es copia y cola; el servidor es la fuente de verdad), ticket 06 (app Flutter con base local duradera), ticket 10 (Turno y Corte de caja), ticket 12 (PIN, varios Dueños, "Registrar como Caja" o "Solo administrar") y ticket 15 (exportar el catálogo en el formato de la planilla). Términos nuevos en `CONTEXT.md`: Dueño titular, Dar de baja, Reemplazar Caja, Corte forzado y Solo consulta. Decisión técnica en `docs/adr/0002-base-de-datos-intercambiable.md` (pedida por Raul en esta conversación).

**Cuentas**

1. **Dueño**: entra con correo y contraseña, con "Entrar con Google" como atajo. Recupera la contraseña con un enlace a su correo. Si perdió también el correo, lo recupera soporte a mano verificando su DPI y NIT, como el alta. Sin verificación en dos pasos en el MVP; cada vez que un dispositivo nuevo entra como Dueño, llega un aviso al correo.
2. **Cajero**: sin correo ni contraseña, solo nombre y PIN. Entra únicamente en una Caja que un Dueño ya registró, eligiendo su nombre y escribiendo su PIN. Si lo olvida, el Dueño lo reinicia (ticket 12). Un Cajero que se fue se desactiva, nunca se borra: lo que hizo queda a su nombre y las Cajas se enteran al sincronizar (ticket 12, punto 19).
3. **Varios Dueños**: un Dueño puede desactivar a otro, pero el **Dueño titular** (quien firmó el alta) solo se cambia por soporte. Siempre queda al menos un Dueño activo.

**Dispositivos perdidos, robados o cambiados**

4. **Pantalla Dispositivos** (solo Dueño): cada Caja y cada dispositivo de "Solo administrar", con su última sincronización y el último número de Ticket recibido ("Caja 2: último Ticket C2-0187, hace 3 horas").
5. **Dar de baja**: el servidor deja de aceptar ese dispositivo; si vuelve a conectarse, primero sube sus Ventas pendientes, después cierra sesión y borra sus datos locales. Mientras siga sin internet, quien lo tenga solo entra con un PIN válido (bloqueo tras 5 intentos, ticket 12).
6. **Ventas sin subir**: la Caja sube cada Venta apenas hay internet, para achicar el riesgo. Si el dispositivo se pierde sin volver a conectarse, sus Ventas sin subir se pierden; el último Ticket recibido le dice al Dueño desde dónde faltan. Las que suban tarde desde un dispositivo dado de baja valen y quedan marcadas "subida desde un dispositivo dado de baja".
7. **Reemplazar Caja**: al registrar el dispositivo nuevo, el Dueño elige "Reemplazar Caja 2": hereda el nombre y el Diseño de caja, y sus Tickets siguen con una serie nueva ("C2B-0001") para no chocar con Ventas viejas que suban tarde.
8. **Corte forzado**: si la Caja perdida tenía un Turno abierto, el Dueño lo cierra contando el efectivo que haya en la gaveta. El corte queda marcado "cerrado por el Dueño, dispositivo perdido", con las Ventas que alcanzaron a subir, y tampoco se edita.

**Exportar**

9. El Dueño, con internet y desde cualquier dispositivo, baja un **Excel (.xlsx)** con una hoja por tema: Productos y Presentaciones, Clientes y Saldos, Ventas con sus líneas, Anulaciones y Devoluciones, Entradas y Ajustes, Cortes de caja. Las fotos de Comprobantes de pago no van incluidas. La hoja de Productos usa el formato de la planilla de importación (ticket 15), para poder volver a subirla.

**Si el Negocio deja de pagar**

10. Hasta **10 días de gracia** vendiendo normal, con aviso al Dueño.
11. Después, **Solo consulta**: no se vende ni se abre Turno, pero el Dueño ve todo y exporta, y las Cajas terminan de subir sus Ventas pendientes.
12. A los **90 días** en Solo consulta, los datos se borran, con avisos al correo a los 60 y a los 85 días. Si paga antes, todo vuelve como estaba.

**Respaldo del servidor**

13. Respaldo automático diario, guardado 30 días, solo para recuperar un desastre (por ejemplo, un error nuestro) y restaurado por soporte. El Dueño no tiene "deshacer" ni restauración propia: para eso están la Anulación, la Devolución y el Ajuste.

**Base de datos intercambiable** (pedida por Raul en esta conversación; detalle en el ADR 0002)

14. **La app nunca habla con la base de datos**: la app Flutter solo habla con la API propia del servidor. Queda descartado usar desde la app los kits de Firebase, Supabase u otro servicio que la amarre a un proveedor.
15. **Una capa de acceso a datos en el servidor**: todo lo que se lee o guarda pasa por repositorios con una interfaz propia (guardar Venta, buscar Producto…). Cambiar de base es escribir otra versión de esa capa; las reglas del negocio (Fiado, Existencias, Corte de caja) no se tocan.
16. **Solo lo común entre bases**: SQL relacional estándar, sin funciones exclusivas de una marca fuera de esa capa, y las mismas pruebas corriendo contra cada versión de la capa. La base A es PostgreSQL.
17. **La base local de la Caja** (copia y cola sin conexión) va detrás de su propia interfaz, con la misma idea.
18. Esto hace sencillo cambiar el código; mover los datos de una base a otra sigue siendo una migración que se planea aparte.

**Afecta a otros tickets**: al alta del Negocio (16), que crea al Dueño titular con correo y contraseña y registra la primera Caja; a los permisos (12), con la pantalla Dispositivos, Dar de baja y el desactivar Dueños; al corte de caja (10), con el Corte forzado; a la numeración del ticket 04, con la serie nueva al Reemplazar Caja. La suspensión por falta de pago completa el "alta y cobro a mano" del mapa; los montos y plazos de cobro siguen en la fog de **Planes y precios**.

## Comments

- Del ticket 04: sin conexión se vende sin límite de tiempo, con aviso a las 24 h; cada Caja numera sus Tickets.
- Del ticket 05: en iPhone los datos locales pueden borrarse; solo sirven como caché y cola.
- Del ticket 12: PIN de 4 dígitos con bloqueo tras 5 intentos.
