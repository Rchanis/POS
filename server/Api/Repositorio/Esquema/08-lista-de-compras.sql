-- Nulo: no alerta.
alter table producto add column minimo numeric(14, 3) check (minimo >= 0);

create table viaje (
  negocio_id uuid not null references negocio (id),
  id uuid not null,
  abierto_en timestamp with time zone not null,
  cerrado_en timestamp with time zone,
  primary key (negocio_id, id)
);
-- Uno abierto a la vez, aunque dos dispositivos lo abran al mismo tiempo.
create unique index viaje_abierto on viaje (negocio_id) where cerrado_en is null;

-- Solo lo que una persona cambió de la lista; cada parte con la hora de su último cambio.
create table viaje_linea (
  negocio_id uuid not null,
  viaje_id uuid not null,
  encargo_id uuid,
  linea_id uuid,
  producto_id uuid,
  estado text,
  cantidad_comprada numeric(14, 3) check (cantidad_comprada > 0),
  proveedor_comprado_id uuid,
  precio numeric(14, 2) check (precio > 0),
  marca_en timestamp with time zone,
  proveedor_id uuid,
  proveedor_en timestamp with time zone,
  cantidad numeric(14, 3) check (cantidad > 0),
  agregado boolean,
  de_la_tienda_en timestamp with time zone,
  check ((producto_id is null) = (encargo_id is not null and linea_id is not null)),
  unique nulls not distinct (negocio_id, viaje_id, encargo_id, linea_id, producto_id),
  foreign key (negocio_id, viaje_id) references viaje (negocio_id, id),
  foreign key (negocio_id, encargo_id, linea_id) references encargo_linea (negocio_id, encargo_id, id),
  foreign key (negocio_id, producto_id) references producto (negocio_id, id),
  foreign key (negocio_id, proveedor_comprado_id) references proveedor (negocio_id, id),
  foreign key (negocio_id, proveedor_id) references proveedor (negocio_id, id)
);

-- Las operaciones ya aplicadas, para que repetir una no deshaga lo que vino después.
create table viaje_cambio (
  negocio_id uuid not null references negocio (id),
  id uuid not null,
  primary key (negocio_id, id)
);
