create table negocio (
  id uuid primary key,
  nombre text not null
);

create table usuario (
  negocio_id uuid not null references negocio (id),
  id uuid not null,
  nombre text not null,
  rol text not null,
  primary key (negocio_id, id)
);

create table funcion_encendida (
  negocio_id uuid not null references negocio (id),
  funcion text not null,
  primary key (negocio_id, funcion)
);
