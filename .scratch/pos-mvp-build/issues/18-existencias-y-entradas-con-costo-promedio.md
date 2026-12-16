# 18: Existencias y Entradas con Costo promedio

**What to build:** Las Ventas descuentan Existencias en Unidad base al llegar al servidor (las negativas valen). El Dueño registra una Entrada de varias líneas en cualquier unidad del Producto, con Costo, de quién viene y nota; el Costo se promedia. Cada Producto tiene su historial. Un Producto puede marcarse para no llevar Existencias.

**Blocked by:** 06 (Subir las Ventas al servidor), 12 (Presentaciones, Unidad de almacén y Unidades propias)

**Status:** ready-for-agent

- [ ] Vender una Presentación descuenta su Equivalencia en Unidad base
- [ ] Las Existencias pueden quedar negativas sin frenar la Venta
- [ ] Entrada de varias líneas, escaneando o buscando, en cualquier unidad del Producto o estándar convertible
- [ ] Costo promedio = (Existencias × Costo + Cantidad × Costo entrada) ÷ (Existencias + Cantidad); con Existencias ≤ 0 el Costo de la Entrada reemplaza; se guarda el último costo
- [ ] Cada línea vendida guarda el Costo del momento; el de una Presentación es Costo base × Equivalencia
- [ ] Los Productos sin Existencias no descuentan
- [ ] Historial por Producto con quién lo hizo y las Existencias después de cada movimiento
- [ ] Escenario de punta a punta: dos Cajas venden las últimas Existencias sin conexión y ambas Ventas valen
- [ ] Las Entradas piden conexión
