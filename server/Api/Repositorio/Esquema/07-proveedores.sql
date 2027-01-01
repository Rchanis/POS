create table proveedor (
  negocio_id uuid not null references negocio (id),
  id uuid not null,
  nombre text not null,
  telefono text not null,
  nota text not null,
  primary key (negocio_id, id)
);

-- Lo que un Producto tiene con cada Proveedor.
create table producto_proveedor (
  negocio_id uuid not null,
  producto_id uuid not null,
  proveedor_id uuid not null,
  ultimo_precio numeric(14, 2),
  ultimo_precio_fecha date,
  primary key (negocio_id, producto_id, proveedor_id),
  foreign key (negocio_id, producto_id) references producto (negocio_id, id),
  foreign key (negocio_id, proveedor_id) references proveedor (negocio_id, id)
);

-- Uno por Producto, y siempre uno de los suyos.
create table proveedor_habitual (
  negocio_id uuid not null,
  producto_id uuid not null,
  proveedor_id uuid not null,
  primary key (negocio_id, producto_id),
  foreign key (negocio_id, producto_id, proveedor_id)
    references producto_proveedor (negocio_id, producto_id, proveedor_id)
);

-- Solo Productos que ya tuvieron movimientos. El costo es por Unidad base.
create table existencias (
  negocio_id uuid not null,
  producto_id uuid not null,
  cantidad numeric(18, 3) not null,
  costo numeric(18, 4),
  primary key (negocio_id, producto_id),
  foreign key (negocio_id, producto_id) references producto (negocio_id, id)
);

create table entrada (
  negocio_id uuid not null,
  id uuid not null,
  orden bigint generated always as identity,
  fecha date not null,
  de_quien text not null,
  nota text not null,
  usuario_id uuid not null,
  primary key (negocio_id, id),
  foreign key (negocio_id, usuario_id) references usuario (negocio_id, id)
);

create table entrada_linea (
  negocio_id uuid not null,
  entrada_id uuid not null,
  numero int not null,
  producto_id uuid not null,
  cantidad numeric(14, 3) not null,
  costo numeric(14, 2) not null,
  proveedor_id uuid,
  primary key (negocio_id, entrada_id, numero),
  foreign key (negocio_id, entrada_id) references entrada (negocio_id, id),
  foreign key (negocio_id, producto_id) references producto (negocio_id, id),
  foreign key (negocio_id, proveedor_id) references proveedor (negocio_id, id)
);
