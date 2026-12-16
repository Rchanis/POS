# Servidor en .NET con ASP.NET Core

La API propia (ADR 0002) se escribe en C# con ASP.NET Core sobre la versión LTS vigente de .NET (hoy .NET 10, con soporte hasta noviembre de 2028), y se sube de LTS en LTS. Se eligió por sostenibilidad: soporte largo y predecible de Microsoft, tipado fuerte, buen rendimiento, herramientas maduras para PostgreSQL y pruebas, y es el lenguaje que Raul prefiere mantener. Se mantiene simple (KISS): un solo proyecto de API, las reglas del negocio en clases normales que dependen de la interfaz de la capa de repositorios, sin capas ni librerías que no pida un ticket. El costo aceptado: el servidor y la app (Dart) no comparten código, así que los módulos puros como Medidas y Precio e impuestos viven en la app y el servidor no recalcula precios (la Venta conserva lo cobrado); donde el servidor necesite la misma regla, la misma batería de ejemplos del dominio prueba las dos versiones.

## Considered Options

- **Dart en el servidor**: compartiría Medidas con la app, pero su ecosistema de servidor es chico y menos probado.
- **Node.js / TypeScript**: ecosistema enorme, pero más cambiante y con menos garantías de tipado y soporte a largo plazo.
- **.NET con ASP.NET Core** (elegida).
