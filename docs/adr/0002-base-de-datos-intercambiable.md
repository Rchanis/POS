# Base de datos intercambiable detrás de una capa propia

El POS debe poder cambiar de base de datos (por ejemplo, de una open source a una cerrada) sin reescribir la app. Por eso la app Flutter nunca habla directo con una base de datos ni usa kits de un proveedor (Firebase, Supabase u otros): solo habla con nuestra propia API. En el servidor, todo lo que se lee o guarda pasa por una capa de repositorios con interfaz propia; las reglas del negocio dependen de esa interfaz, no de la base. Fuera de esa capa solo se usa SQL relacional estándar, y una misma batería de pruebas corre contra cada versión de la capa. La base local de cada Caja va detrás de su propia interfaz con la misma idea. Se empieza con PostgreSQL.

El costo aceptado: escribir y mantener la API y la capa de repositorios, renunciar a la sincronización "gratis" de un servicio como Firebase (la cola sin conexión del ticket 04 se construye a mano) y no aprovechar funciones exclusivas de una base fuera de la capa. Cambiar de base sigue exigiendo migrar los datos; lo que se vuelve sencillo es el código.

## Considered Options

- **Servicio con kit en la app (Firebase, Supabase)**: sincronización sin conexión y autenticación ya hechas, pero la app entera queda amarrada al proveedor.
- **API propia sin capa de repositorios**: menos código al inicio, pero las consultas quedan regadas por las reglas del negocio y cambiar de base sería refactorizar todo.
- **API propia con capa de repositorios y SQL estándar** (elegida).
