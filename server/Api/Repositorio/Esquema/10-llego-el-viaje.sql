-- El día en que llegó y lo que se vio al confirmar, para reconocer un segundo toque (ver PorLlegar.Huella).
alter table viaje add column llego_el date;
alter table viaje add column visto text;
alter table viaje add check ((cerrado_en is null) = (llego_el is null and visto is null));

-- Qué línea de la Entrada del Viaje (la que tiene su mismo id) es; nulo si no entró a Existencias.
alter table viaje_linea add column entrada_numero int;

-- Las cifras de cada cosa al cerrar, que después cambian o se pierden: con qué precio se comparó lo pagado (Referencia),
-- cuánto llegó y a cuánto se vendía. Lo pagado está en "precio".
alter table viaje_linea add column recibida numeric(14, 3) check (recibida > 0);
alter table viaje_linea add column precio_de_venta numeric(14, 2);
alter table viaje_linea add column precio_anterior numeric(14, 2);
alter table viaje_linea add column referencia text check (referencia in ('UltimoPrecio', 'CostoEstimado'));
alter table viaje_linea add check ((precio_anterior is null) = (referencia is null));

-- Nulo: falta completarlo en "Entradas sin costo".
alter table entrada_linea alter column costo drop not null;
-- Cuántas entraron con el Costo por completar: no cuentan en el promedio.
alter table existencias add column sin_costo numeric(14, 3) not null default 0;

-- Lo que costó cada una de lo apartado. Lo de la tienda no: ese se promedia en existencias.
alter table encargo_linea add column costo numeric(14, 2) check (costo > 0);

-- Se creó solo con lo indispensable y falta terminarlo.
alter table producto add column por_completar boolean not null default false;
