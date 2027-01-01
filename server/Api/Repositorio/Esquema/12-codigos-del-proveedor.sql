-- Como cada Proveedor conoce un Producto. Es texto: '000123' no es '123'. No es el código de barras.
-- Dos Productos pueden tener el mismo.
create table codigo_de_producto (
  negocio_id uuid not null,
  producto_id uuid not null,
  proveedor_id uuid not null,
  codigo text not null check (char_length(codigo) between 1 and 50),
  primary key (negocio_id, producto_id, proveedor_id),
  foreign key (negocio_id, producto_id, proveedor_id)
    references producto_proveedor (negocio_id, producto_id, proveedor_id)
);

-- Lo mismo para una línea de Encargo que no es Producto.
create table codigo_de_linea (
  numero bigint generated always as identity,
  negocio_id uuid not null,
  encargo_id uuid not null,
  linea_id uuid not null,
  proveedor_id uuid not null,
  codigo text not null check (char_length(codigo) between 1 and 50),
  primary key (negocio_id, encargo_id, linea_id, proveedor_id),
  foreign key (negocio_id, encargo_id, linea_id) references encargo_linea (negocio_id, encargo_id, id),
  foreign key (negocio_id, proveedor_id) references proveedor (negocio_id, id)
);
