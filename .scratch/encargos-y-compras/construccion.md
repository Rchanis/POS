# Cómo se construyen estos 13 tickets

Raul decidió (01/01/2027) construir Encargos y compras **sin hacer antes los tickets del MVP**, cada ticket en su propia sesión. Este documento dice cómo, para que las 13 partes encajen.

## Reglas

1. **Los bloqueos "MVP" no detienen el trabajo.** Los bloqueos entre estos 13 tickets sí.
2. **Base mínima.** Si el ticket necesita algo del MVP que no existe (Clientes, Ventas, Turno, Existencias), se hace solo lo más chico que el ticket usa, con los nombres de `CONTEXT.md` y las reglas del spec del MVP, para que el ticket del MVP lo amplíe después y no lo tire. Nada que ningún criterio pida.
3. **No fingir.** Un criterio que depende de una parte del MVP que no se construyó queda sin marcar en el ticket, con una línea que diga qué falta. Uno marcado está probado.
4. **Solo desarrollo.** No hay inicio de sesión todavía: un Negocio y Usuarios (Dueño y Cajero) sembrados, y la app elige con cuál entra. El servidor escucha solo en localhost y se niega a arrancar así fuera del ambiente de desarrollo. Los permisos sí se revisan en el servidor con ese Usuario.
5. **ADR 0001, 0002 y 0003 mandan.** App en Flutter en `app/`, servidor en .NET 10 con ASP.NET Core en `server/`, capa de repositorios en memoria y PostgreSQL con la misma batería de pruebas. Todo por Negocio. Textos en archivos traducibles, formato Q1,234.50 y día/mes/año.
6. **Fronteras de prueba:** las tres del spec (API propia, motor de la Caja, batería de repositorios). Primero la prueba, después el código.
7. **Diseño:** el de `prototypes/demo-encargos.html`, que es la referencia de pantallas y textos. Es desechable: se mira, no se copia su código.
8. **Dinero** en decimales exactos, nunca en punto flotante.

## Ramas

- Rama que junta todo: `claude/loving-planck-ouxh6h`. Cada ticket sale de ella en `claude/encargos-NN` y vuelve cuando la sesión que coordina la revisa y prueba.
- Un ticket cambia su propio archivo en `issues/`: marca criterios y, al terminar, `**Status:** done`.

## Orden

| Tanda | Tickets | Cuándo |
|---|---|---|
| 1 | 01 (con la base del proyecto) | ya |
| 2 | 02, 07 | con 01 |
| 3 | 03, 04, 08 | con 02; 08 también con 07 |
| 4 | 05, 09, 10, 12 | 05 con 03 y 04; 09 con 08; 10 con 04 y 08; 12 con 07 y 08 |
| 5 | 06, 11, 13 | 06 con 05 (Saldo del Cliente) y 10 (Costo de lo apartado); 11 con 09 y 10; 13 con 09 y 12 |
