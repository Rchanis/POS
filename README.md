# POS para negocios pequeños

App en Flutter (`app/`) y servidor en .NET 10 (`server/`) con PostgreSQL. Términos en `CONTEXT.md`, decisiones en `docs/adr/`.

**Solo desarrollo:** todavía no hay inicio de sesión. La app deja elegir entre un Dueño y un Cajero inventados; el servidor escucha solo en `127.0.0.1` y no arranca fuera del ambiente Development.

## Levantar en local

En Ubuntu 24.04, `tools/setup.sh` instala las versiones fijas de Flutter y .NET. En Windows, instale Flutter 3.50.4, el SDK de .NET 10.0.1xx y PostgreSQL 16 o más nuevo.

1. **Base de datos:** `tools/pg.sh` levanta PostgreSQL en `localhost:54329`. Con otro PostgreSQL, ponga su conexión en la variable `ConnectionStrings__Pos`. Para probar sin base, arranque el servidor con `dotnet run --project server/Api -- --ConnectionStrings:Pos=`: guarda en memoria y lo pierde al cerrar.
2. **Servidor:** `dotnet run --project server/Api`. Crea las tablas y los datos de ejemplo, y queda en `http://127.0.0.1:5080`.
3. **App:** en `app/`, `flutter run -d windows`, `flutter run -d linux` o, en un Android conectado, `adb reverse tcp:5080 tcp:5080` y `flutter run`.

Android y Windows son las plataformas de lanzamiento; Linux está solo para ver la app en desarrollo.

## Pruebas

`tools/test.sh` corre formato, análisis y todas las pruebas; `tools/test.sh server` o `tools/test.sh app`, una sola parte. Un solo archivo:

```
cd server && dotnet test --filter FuncionesEnMemoria
cd app && flutter test test/caja_test.dart
```

Las pruebas del servidor usan el PostgreSQL de `tools/pg.sh`, o el de la variable `POS_PRUEBAS_PG`, y crean y borran sus propias bases.

## Cómo agregar algo

- **Dato que se guarda:** su archivo en `server/Api/Repositorio/Esquema/NN-nombre.sql` y su parte de `IRepositorio`, en memoria y en PostgreSQL, en archivos propios (`RepositorioPostgres.Encargos.cs`). Primero, su batería en `server/Pruebas/Repositorio/`, que corre contra las dos.
- **Ruta de la API:** en el grupo de `MapNegocio()`, con `.SoloDueno()` y `.Requiere(Funcion.X)` si toca. Una regla que dice que no lanza `Rechazo("codigo")`; la app lo traduce en `pantallas/errores.dart`.
- **Algo que se puede hacer sin conexión:** una `IOperacionDeCola`. La cola es solo para lo que quedó pendiente sin conexión; con conexión, lo nuevo va por su ruta con `.Requiere`, que es la que rechaza una Función apagada. La operación usa el id que trae del dispositivo como llave, para que repetirla no duplique, y no revisa si la Función está encendida. En la app pasa por `caja.cola.hacer`, con su tipo; quien la agrega registra en `cola.alSubir` qué recordar cuando sube y muestra las suyas con `cola.de(tipo)`, también las que no subieron. Si necesita que otra haya subido antes, lleva sus ids en `despuesDe`; si ya cambió algo en la Caja, pasa un `deshacer`. Abrir Turno, sacar efectivo y cortar van siempre por la cola: ya movieron la gaveta y así conservan su orden.
- **Un documento con número de la serie de la Caja:** su número sale de `CajaRegistrada.numero` en la misma transacción que lo guarda en el dispositivo (`caja/turnos.dart`), y en el servidor se inserta en la tabla `documento`, que no deja repetirlo.
- **Algo que impide apagar una Función:** un `IMotivoParaNoApagar`.
- **En la app:** la lógica va en el motor (`caja/caja.dart`) y se prueba con `ApiFalsa`; las pantallas preguntan `caja.encendida(Funcion.x)` antes de mostrar algo de una Función. Los textos van en `textos/textos_es.arb` y los montos y fechas pasan por `formato.dart`.
- **Un mensaje de WhatsApp:** `abrirMensaje` (`pantallas/mensaje.dart`) lo muestra para corregirlo y abre el chat. Lo envía la persona, y la app nunca dice que se envió.
- **Dinero:** `decimal` en el servidor, `Decimal` en la app y texto (`"1234.50"`) en el JSON.
- **Una regla que está en la app y en el servidor:** sus ejemplos van una sola vez en `ejemplos/` y las pruebas de los dos lados los leen (`ejemplos/encargos.json`, `ejemplos/busqueda.json`, `ejemplos/precio-confirmado.json`).
