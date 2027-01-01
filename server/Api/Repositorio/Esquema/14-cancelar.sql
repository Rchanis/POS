-- El número es 14, y no 06, porque usa tablas de 07 y 10: en una base nueva los archivos van por nombre.
-- A lo más una por Encargo: cancela de una vez todo lo que siga abierto. La Entrada de lo que ya estaba en la tienda
-- lleva su mismo id. Monto es lo que había dejado el Cliente; solo sin dinero no hay destino.
create table cancelacion (
  negocio_id uuid not null,
  id uuid not null,
  encargo_id uuid not null,
  motivo text not null,
  destino text,
  monto numeric(28, 2) not null check (monto >= 0),
  cancelado_por uuid not null,
  cancelado_en timestamp with time zone not null,
  primary key (negocio_id, id),
  unique (negocio_id, encargo_id),
  foreign key (negocio_id, encargo_id) references encargo (negocio_id, id),
  foreign key (negocio_id, cancelado_por) references usuario (negocio_id, id),
  check ((destino is null) = (monto = 0))
);

-- Lo que pasa a Saldo a favor no sale de ningún Turno.
alter table anticipo_devuelto alter column turno_id drop not null;
alter table anticipo_devuelto add check ((turno_id is null) = (metodo = 'SaldoAFavor'));

-- Qué línea de la Entrada de su Cancelación es; nulo si no entró a Existencias al cancelar.
alter table encargo_linea add column entrada_numero int;

-- Al cerrar el Viaje ya había entrado a Existencias al cancelar: en su ganancia es de la tienda. Cancelar después no lo cambia.
alter table viaje_linea add column entro_al_cancelar boolean not null default false;
