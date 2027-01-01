-- La página donde la persona busca un código, con {codigo}. Nulo: no tiene. El sistema nunca la consulta.
alter table proveedor add column busqueda text;

-- Desde cuándo está comprado, aunque después se corrija el precio. Dice con qué precio confirmado se compara.
alter table viaje_linea add column comprado_en timestamp with time zone;
update viaje_linea set comprado_en = marca_en where estado = 'Comprado';
alter table viaje_linea add check ((comprado_en is not null) = (estado is not distinct from 'Comprado'));

alter table viaje_linea drop constraint viaje_linea_referencia_check;
alter table viaje_linea add constraint viaje_linea_referencia_check
  check (referencia in ('Confirmado', 'UltimoPrecio', 'CostoEstimado'));

-- Lo que alguien vio que cuesta algo con un Proveedor, sin comprarlo. No es un Costo ni el último precio pagado.
-- Ninguno se borra ni se corrige: confirmar otra vez agrega otro. Lo de un Producto va en el Producto.
create table precio_confirmado (
  numero bigint generated always as identity,
  negocio_id uuid not null,
  encargo_id uuid,
  linea_id uuid,
  producto_id uuid,
  proveedor_id uuid not null,
  precio numeric(14, 2) not null check (precio > 0),
  confirmado_en timestamp with time zone not null,
  usuario_id uuid not null,
  -- Cuándo una Entrada registró un precio pagado. Lo comprado en un Viaje no se anota aquí: se lee de viaje_linea.
  hasta timestamp with time zone,
  primary key (negocio_id, numero),
  check ((producto_id is null) = (encargo_id is not null and linea_id is not null)),
  foreign key (negocio_id, encargo_id, linea_id) references encargo_linea (negocio_id, encargo_id, id),
  foreign key (negocio_id, producto_id) references producto (negocio_id, id),
  foreign key (negocio_id, proveedor_id) references proveedor (negocio_id, id),
  foreign key (negocio_id, usuario_id) references usuario (negocio_id, id)
);
