create table producto (
  negocio_id uuid not null references negocio (id),
  id uuid not null,
  nombre text not null,
  precio numeric(14, 2) not null,
  primary key (negocio_id, id)
);
