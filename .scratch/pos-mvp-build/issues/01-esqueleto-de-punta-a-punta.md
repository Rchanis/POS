# 01: Esqueleto de punta a punta

**What to build:** Un Negocio sembrado a mano en la base. El Dueño abre la app Flutter (Android y Windows), entra con correo y contraseña y ve el nombre de su Negocio, leído por la API propia desde la capa de repositorios. Este ticket deja el camino que todos los demás siguen: servidor en .NET (ADR 0003), capa de repositorios en memoria y PostgreSQL con su batería compartida (ADR 0002), la base local de la Caja detrás de su propia interfaz, textos traducibles y formato de Guatemala desde el primer texto. Mantenerlo simple: la menor cantidad de proyectos, librerías y capas que cumpla los ADR.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] El Dueño sembrado entra con correo y contraseña y ve el nombre de su Negocio en Android y en Windows
- [ ] Una contraseña equivocada muestra un error claro y no entra
- [ ] La API agrupa los recursos por Negocio: un Dueño no puede leer otro Negocio
- [ ] La capa de repositorios tiene versión en memoria y PostgreSQL, y la misma batería de pruebas corre contra las dos
- [ ] Hay una prueba de la API de punta a punta que sirve de modelo para las siguientes
- [ ] Todo texto de pantalla sale de archivos traducibles; el único idioma es español
- [ ] Montos y fechas se muestran como Q1,234.50 y día/mes/año
- [ ] CI corre las pruebas del servidor y de la app en cada PR
- [ ] Un README dice cómo levantar el servidor, la base y la app en local en pocos pasos
