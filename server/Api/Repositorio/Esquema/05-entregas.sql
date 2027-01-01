alter table cliente add column puede_fiar boolean not null default false;
-- Nulo: sin Límite.
alter table cliente add column limite numeric(14, 2) check (limite >= 0);
-- Falso: al pasar el Límite de Fiado solo se avisa.
alter table negocio add column limite_bloquea boolean not null default false;

-- El Saldo de un Cliente es la suma de sus movimientos. Negativo: Saldo a favor.
create table movimiento_de_saldo (
  negocio_id uuid not null,
  id uuid not null,
  cliente_id uuid not null,
  en timestamp with time zone not null,
  monto numeric(28, 2) not null,
  primary key (negocio_id, id),
  foreign key (negocio_id, cliente_id) references cliente (negocio_id, id)
);
create index movimiento_de_saldo_por_cliente on movimiento_de_saldo (negocio_id, cliente_id);

create table venta (
  negocio_id uuid not null,
  id uuid not null,
  encargo_id uuid not null,
  turno_id uuid not null,
  vendida_por uuid not null,
  vendida_en timestamp with time zone not null,
  total numeric(28, 2) not null,
  -- Negativo cuando se cobró una línea que otra Caja ya había entregado: ese dinero es del Cliente.
  anticipo_usado numeric(28, 2) not null,
  fiado numeric(28, 2) not null,
  saldo_nuevo numeric(28, 2),
  primary key (negocio_id, id),
  foreign key (negocio_id, id) references documento (negocio_id, id),
  foreign key (negocio_id, encargo_id) references encargo (negocio_id, id),
  foreign key (negocio_id, turno_id) references turno (negocio_id, id),
  foreign key (negocio_id, vendida_por) references usuario (negocio_id, id)
);
create index venta_por_encargo on venta (negocio_id, encargo_id);

-- Su Costo es el de encargo_linea, que se puede completar después de entregar. Nulo: no se sabe.
create table venta_linea (
  negocio_id uuid not null,
  venta_id uuid not null,
  encargo_id uuid not null,
  linea_id uuid not null,
  orden integer not null,
  producto_id uuid,
  descripcion text not null,
  cantidad numeric(14, 3) not null check (cantidad > 0),
  precio numeric(14, 2) not null check (precio > 0),
  repetida boolean not null,
  primary key (negocio_id, venta_id, linea_id),
  foreign key (negocio_id, venta_id) references venta (negocio_id, id),
  foreign key (negocio_id, encargo_id, linea_id) references encargo_linea (negocio_id, encargo_id, id),
  foreign key (negocio_id, producto_id) references producto (negocio_id, id)
);
-- Cada cosa se vende una sola vez.
create unique index venta_linea_una_vez on venta_linea (negocio_id, encargo_id, linea_id) where not repetida;

create table venta_pago (
  negocio_id uuid not null,
  venta_id uuid not null,
  forma text not null,
  orden integer not null,
  monto numeric(28, 2) not null check (monto > 0),
  recibido numeric(28, 2) check (recibido >= monto),
  referencia text,
  foto_id uuid,
  primary key (negocio_id, venta_id, forma),
  foreign key (negocio_id, venta_id) references venta (negocio_id, id),
  foreign key (negocio_id, foto_id) references foto (negocio_id, id)
);

create table anticipo_devuelto (
  negocio_id uuid not null,
  id uuid not null,
  encargo_id uuid not null,
  turno_id uuid not null,
  monto numeric(14, 2) not null check (monto > 0),
  metodo text not null,
  devuelto_por uuid not null,
  devuelto_en timestamp with time zone not null,
  primary key (negocio_id, id),
  foreign key (negocio_id, encargo_id) references encargo (negocio_id, id),
  foreign key (negocio_id, turno_id) references turno (negocio_id, id),
  foreign key (negocio_id, devuelto_por) references usuario (negocio_id, id)
);
create index anticipo_devuelto_por_encargo on anticipo_devuelto (negocio_id, encargo_id);
