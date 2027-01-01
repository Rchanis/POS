alter table negocio add column porcentaje_sugerido numeric(6, 2) not null default 20;

create table cliente (
  negocio_id uuid not null references negocio (id),
  id uuid not null,
  nombre text not null,
  telefono text not null,
  telefono_clave text not null,
  primary key (negocio_id, id)
);
create index cliente_por_telefono on cliente (negocio_id, telefono_clave);

create table foto (
  negocio_id uuid not null references negocio (id),
  id uuid not null,
  tipo text not null,
  datos bytea not null,
  primary key (negocio_id, id)
);

create table encargo (
  negocio_id uuid not null references negocio (id),
  id uuid not null,
  cliente_id uuid not null,
  nota text,
  anotado_por uuid not null,
  anotado_en timestamp with time zone not null,
  primary key (negocio_id, id),
  foreign key (negocio_id, cliente_id) references cliente (negocio_id, id),
  foreign key (negocio_id, anotado_por) references usuario (negocio_id, id)
);

create table encargo_linea (
  negocio_id uuid not null,
  encargo_id uuid not null,
  id uuid not null,
  orden integer not null,
  producto_id uuid,
  descripcion text not null,
  cantidad numeric(14, 3) not null check (cantidad > 0),
  precio numeric(14, 2) not null check (precio > 0),
  costo_estimado numeric(14, 2),
  enlace text,
  foto_id uuid,
  estado text not null,
  primary key (negocio_id, encargo_id, id),
  foreign key (negocio_id, encargo_id) references encargo (negocio_id, id),
  foreign key (negocio_id, producto_id) references producto (negocio_id, id),
  foreign key (negocio_id, foto_id) references foto (negocio_id, id)
);

create table encargo_cambio_de_precio (
  numero bigint generated always as identity primary key,
  negocio_id uuid not null,
  encargo_id uuid not null,
  linea_id uuid not null,
  usuario_id uuid not null,
  en timestamp with time zone not null,
  antes numeric(14, 2) not null,
  despues numeric(14, 2) not null,
  foreign key (negocio_id, encargo_id, linea_id) references encargo_linea (negocio_id, encargo_id, id),
  foreign key (negocio_id, usuario_id) references usuario (negocio_id, id)
);
create index encargo_cambio_de_precio_por_linea on encargo_cambio_de_precio (negocio_id, encargo_id, linea_id);
