# POS para negocios pequeños

Punto de venta para negocios pequeños en Guatemala. El vocabulario está en [`CONTEXT.md`](CONTEXT.md), las decisiones en [`docs/adr/`](docs/adr/) y el plan del MVP en [`.scratch/pos-mvp/spec.md`](.scratch/pos-mvp/spec.md).

- `server/`: la API propia en C# con ASP.NET Core (ADR 0003), con su capa de repositorios en memoria y PostgreSQL (ADR 0002).
- `app/`: la app Flutter para Android y Windows (ADR 0001).

## Levantar todo en local

Hace falta .NET 10 SDK, Flutter estable y PostgreSQL 16 (o Docker).

1. **Base de datos.** Con Docker:

   ```sh
   docker run -d --name pos-db -e POSTGRES_PASSWORD=postgres -p 5432:5432 postgres:16
   docker exec pos-db createdb -U postgres pos
   docker exec pos-db createdb -U postgres pos_test
   ```

   El servidor crea sus tablas solo al arrancar.

2. **Sembrar un Negocio** (mientras no exista el panel interno):

   ```sh
   cd server/Pos.Api
   dotnet run -- sembrar "Ferretería El Clavo" "Don Beto" dueno@elclavo.gt secreta-123
   ```

3. **Servidor.** `dotnet run` dentro de `server/Pos.Api` levanta la API en http://localhost:5137. Para probar sin base: `dotnet run --Repositorios=memoria` (los datos se pierden al cerrar).

4. **App.**

   ```sh
   cd app
   flutter run -d windows                                        # en Windows
   flutter run -d emulator-5554 --dart-define=POS_API=http://10.0.2.2:5137   # en el emulador de Android
   ```

## Configuración del servidor (opcional)

Sin esto el servidor funciona igual; solo faltan los correos reales y Entrar con Google.

| Clave | Para qué |
| --- | --- |
| `Correo:Servidor`, `Correo:Puerto`, `Correo:Usuario`, `Correo:Contrasena`, `Correo:De` | SMTP para recuperar la contraseña, invitaciones de Dueño y avisos de dispositivo nuevo. Sin `Correo:Servidor` el correo queda en el registro del servidor. |
| `Google:ClientIds` | Client ID de OAuth de la app (separados por coma) para verificar "Entrar con Google". Sin esto, `/sesiones/google` responde 501. |
| `App:Url` | Inicio de los enlaces de los correos (por defecto `pos://app`). |
| `Soporte:Clave` | Clave del panel interno de soporte (`/soporte/panel`); va en el encabezado `X-Clave-Soporte`. Sin ella el panel queda cerrado. |
| `Fcm:ProyectoId`, `Fcm:Credenciales` | Firebase Cloud Messaging para el Resumen diario: el id del proyecto y el JSON de una cuenta de servicio con permiso de Firebase Messaging. Sin `Fcm:ProyectoId` la notificación queda en el registro del servidor. La app necesita además su configuración de Firebase (`google-services.json` / `GoogleService-Info.plist`) y una `FuenteDePush` que dé el token (ver `app/lib/notificaciones.dart`). |

Se pasan como variables de entorno (`Correo__Servidor=…`) o en `appsettings.json`.

## Pruebas

```sh
dotnet test server/Pos.slnx     # usa POS_TEST_POSTGRES o Host=localhost;Username=postgres;Password=postgres;Database=pos_test
cd app && flutter test
```

Las pruebas siguen las fronteras del spec:

- **La API**: `server/Pos.Api.Tests/Api/` llama a la API como la app, contra las dos versiones de la capa de repositorios (`ApiDePrueba` es el modelo).
- **La batería de repositorios**: `server/Pos.Api.Tests/Repositorios/`, la misma para cada versión.
- **El motor de la Caja**: `app/test/caja/`, por la interfaz del motor con una API falsa que puede estar "sin conexión".

CI (`.github/workflows/ci.yml`) corre las dos en cada PR.
