# 12: Presentaciones, Unidad de almacén y Unidades propias

**What to build:** El Dueño edita un Producto en una pantalla de frases ("Vendo Tubo PVC por metro a Q12 el metro") con una vista de cómo lo verá el Cajero. Agrega Presentaciones con su unidad, Equivalencia, precio y código; una Unidad de almacén opcional; y crea Unidades de medida propias.

**Blocked by:** 02 (Medidas y Precio e impuestos), 03 (Producto simple por pieza)

**Status:** ready-for-agent

- [ ] Agregar una Presentación en unidad estándar llena la Equivalencia sola
- [ ] El precio de la Presentación se sugiere como precio base × Equivalencia; cambiarlo muestra el aviso suave ("al precio normal serían Q72")
- [ ] Unidad de almacén opcional con su Equivalencia
- [ ] Unidades de medida propias (porción, bandeja, caja…) con o sin decimales
- [ ] La Unidad base no se puede cambiar una vez que el Producto tiene movimientos
- [ ] La vista del Cajero se actualiza con cada cambio
- [ ] Los cambios bajan a la Caja en la siguiente sincronización
