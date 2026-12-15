# Reglas del Fiado

Type: grilling
Status: open
Blocked by: —

## Question

¿Cómo funciona el Fiado en el MVP? Definir: qué datos mínimos del Cliente se piden, si hay un límite de Saldo por Cliente, quién puede fiar (¿también el Cajero?), cómo se registra un Abono, si un Abono se aplica a Ventas específicas o al Saldo total, qué ve el Cliente (estado de cuenta por WhatsApp) y qué pasa al anular una Venta fiada.

## Comments

- Del ticket 04 (Qué funciona sin internet): se puede fiar y recibir Abonos sin conexión, solo a Clientes ya registrados. Sin conexión el Saldo se muestra con su fecha; si aquí se decide un límite de Fiado, se revisa contra el Saldo conocido y, si al sincronizar resulta excedido, se avisa al Dueño (no se bloquea).
