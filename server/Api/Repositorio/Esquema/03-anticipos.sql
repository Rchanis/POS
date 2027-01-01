create table caja (
  negocio_id uuid not null references negocio (id),
  id uuid not null,
  nombre text not null,
  serie text not null,
  primary key (negocio_id, id),
  unique (negocio_id, serie)
);

create table turno (
  negocio_id uuid not null,
  id uuid not null,
  caja_id uuid not null,
  abierto_por uuid not null,
  abierto_en timestamp with time zone not null,
  fondo_inicial numeric(14, 2) not null check (fondo_inicial >= 0),
  primary key (negocio_id, id),
  foreign key (negocio_id, caja_id) references caja (negocio_id, id),
  foreign key (negocio_id, abierto_por) references usuario (negocio_id, id)
);
create index turno_por_caja on turno (negocio_id, caja_id);

-- Un Turno con su fila aquí está cerrado. Solo se inserta: un Corte no se edita.
create table corte_de_caja (
  negocio_id uuid not null,
  turno_id uuid not null,
  cortado_por uuid not null,
  cortado_en timestamp with time zone not null,
  esperado numeric(28, 2) not null,
  contado numeric(14, 2) not null check (contado >= 0),
  primary key (negocio_id, turno_id),
  foreign key (negocio_id, turno_id) references turno (negocio_id, id),
  foreign key (negocio_id, cortado_por) references usuario (negocio_id, id)
);

-- Todo lo que lleva un número de la serie de una Caja ("C1-0042"), sea del tipo que sea: ninguno se repite.
create table documento (
  negocio_id uuid not null references negocio (id),
  numero text not null,
  id uuid not null,
  primary key (negocio_id, numero),
  unique (negocio_id, id)
);

create table anticipo (
  negocio_id uuid not null,
  id uuid not null,
  encargo_id uuid not null,
  turno_id uuid not null,
  monto numeric(14, 2) not null check (monto > 0),
  metodo text not null,
  referencia text,
  foto_id uuid,
  recibido_por uuid not null,
  recibido_en timestamp with time zone not null,
  total numeric(28, 2) not null,
  dejado numeric(28, 2) not null,
  primary key (negocio_id, id),
  foreign key (negocio_id, id) references documento (negocio_id, id),
  foreign key (negocio_id, encargo_id) references encargo (negocio_id, id),
  foreign key (negocio_id, turno_id) references turno (negocio_id, id),
  foreign key (negocio_id, foto_id) references foto (negocio_id, id),
  foreign key (negocio_id, recibido_por) references usuario (negocio_id, id)
);
create index anticipo_por_encargo on anticipo (negocio_id, encargo_id);

create table metodo_con_comprobante (
  negocio_id uuid not null references negocio (id),
  metodo text not null,
  primary key (negocio_id, metodo)
);
