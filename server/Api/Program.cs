using System.Net;
using Npgsql;
using Pos;
using Pos.Repositorio;

var builder = WebApplication.CreateBuilder(args);

// Todavía no hay inicio de sesión (ver MapNegocio): sin esto, cualquiera entraría como Dueño.
if (!builder.Environment.IsDevelopment())
    throw new InvalidOperationException("Este servidor solo arranca en desarrollo: todavía no tiene inicio de sesión.");
builder.WebHost.ConfigureKestrel(kestrel =>
    kestrel.Listen(IPAddress.Loopback, builder.Configuration.GetValue("Puerto", 5080)));

builder.Services.ConfigureHttpJsonOptions(json => FormatoJson.Configurar(json.SerializerOptions));

// Sin conexión configurada guarda en memoria y se pierde al cerrar.
var conexion = builder.Configuration.GetConnectionString("Pos");
if (string.IsNullOrEmpty(conexion))
{
    builder.Services.AddSingleton<IRepositorio, RepositorioEnMemoria>();
}
else
{
    builder.Services.AddSingleton(NpgsqlDataSource.Create(conexion));
    builder.Services.AddSingleton<IRepositorio, RepositorioPostgres>();
}
builder.Services.AddScoped<Sesion>();
builder.Services.AddScoped<Funciones>();
builder.Services.AddScoped<Cola>();
builder.Services.AddEncargos();
builder.Services.AddAnticipos();
builder.Services.AddVentas();
builder.Services.AddCancelaciones();
builder.Services.AddScoped<Proveedores>();
builder.Services.AddScoped<Entradas>();
builder.Services.AddListaDeCompras();
builder.Services.AddScoped<Llegadas>();
builder.Services.AddDineroDelViaje();
builder.Services.AddScoped<CodigosDelProveedor>();
builder.Services.AddScoped<PreciosConfirmados>();

var app = builder.Build();

if (app.Services.GetService<NpgsqlDataSource>() is { } fuente) await Esquema.Aplicar(fuente);
await Semilla.Sembrar(app.Services.GetRequiredService<IRepositorio>());

app.MapGet("/desarrollo/usuarios", (IRepositorio repositorio) => repositorio.Usuarios());

var negocio = app.MapNegocio();
negocio.MapGet("/configuracion", async (Sesion sesion, IRepositorio repositorio, Funciones funciones) => new
{
    Negocio = (await repositorio.Negocio(sesion.NegocioId))!.Nombre,
    Funciones = await funciones.Encendidas(sesion.NegocioId),
    ConComprobante = await repositorio.MetodosConComprobante(sesion.NegocioId),
    LimiteBloquea = await repositorio.LimiteBloquea(sesion.NegocioId),
});
negocio.MapGet("/funciones", (Sesion sesion, Funciones funciones) => funciones.Estados(sesion.NegocioId)).SoloDueno();
negocio.MapPut("/funciones", async (CambioDeFuncion cambio, Sesion sesion, Funciones funciones) =>
{
    await funciones.Cambiar(sesion.NegocioId, cambio.Funcion, cambio.Encendida);
    return await funciones.Estados(sesion.NegocioId);
}).SoloDueno();
negocio.MapGet("/productos", async (Sesion sesion, IRepositorio repositorio) =>
    (await repositorio.Productos(sesion.NegocioId)).Select(p => new { p.Id, p.Nombre, p.Precio, p.PorCompletar }));
negocio.MapEncargos();
negocio.MapAnticipos();
negocio.MapVentas();
negocio.MapCancelaciones();
negocio.MapPost("/cola", (OperacionSubida[] operaciones, Cola cola) => cola.Subir(operaciones));
negocio.MapProveedores();
negocio.MapEntradas();
negocio.MapListaDeCompras();
negocio.MapLlegadas();
negocio.MapDineroDelViaje();
negocio.MapCodigosDelProveedor();
negocio.MapPreciosConfirmados();

app.Run();

record CambioDeFuncion(Funcion Funcion, bool Encendida);
