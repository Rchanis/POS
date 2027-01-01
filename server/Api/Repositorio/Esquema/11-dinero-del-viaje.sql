-- Lo que se sacó de la gaveta en un Turno para un Viaje: ese es su motivo. Una Salida por otra cosa espera al MVP.
create table salida_de_efectivo (
  negocio_id uuid not null,
  id uuid not null,
  turno_id uuid not null,
  viaje_id uuid not null,
  monto numeric(14, 2) not null check (monto > 0),
  usuario_id uuid not null,
  en timestamp with time zone not null,
  primary key (negocio_id, id),
  foreign key (negocio_id, turno_id) references turno (negocio_id, id),
  foreign key (negocio_id, viaje_id) references viaje (negocio_id, id),
  foreign key (negocio_id, usuario_id) references usuario (negocio_id, id)
);
create index salida_por_viaje on salida_de_efectivo (negocio_id, viaje_id);

-- No toca la gaveta ni ningún Costo.
create table gasto_del_viaje (
  negocio_id uuid not null,
  id uuid not null,
  viaje_id uuid not null,
  motivo text not null,
  monto numeric(14, 2) not null check (monto > 0),
  usuario_id uuid not null,
  en timestamp with time zone not null,
  -- No se borra: si su operación se repite desde la cola, no debe volver.
  quitado_en timestamp with time zone,
  primary key (negocio_id, id),
  foreign key (negocio_id, viaje_id) references viaje (negocio_id, id),
  foreign key (negocio_id, usuario_id) references usuario (negocio_id, id)
);
create index gasto_por_viaje on gasto_del_viaje (negocio_id, viaje_id);
