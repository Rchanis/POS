using Pos.Api.Notificaciones;
using Pos.Api.Reportes;
using Pos.Api.Inventario;
using Pos.Api.Caja;
using Pos.Api.Catalogo;
using Pos.Api.Clientes;
using Pos.Api.Cuentas;
using Pos.Api.Negocios;
using Pos.Api.Repositorios;
using Pos.Api.Soporte;
using Pos.Api.Ventas;

var builder = WebApplication.CreateBuilder(args);

// La versión de la capa de repositorios se elige por configuración: "postgres" (por defecto) o "memoria".
builder.Services.AddSingleton<IRepositorios>(servicios =>
{
    var configuracion = servicios.GetRequiredService<IConfiguration>();
    return configuracion["Repositorios"] == "memoria"
        ? new RepositoriosEnMemoria()
        : RepositoriosPostgres.Abrir(configuracion.GetConnectionString("Pos")
            ?? throw new InvalidOperationException("Falta ConnectionStrings:Pos"));
});

builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddScoped<Subida>();
builder.Services.AddScoped<Catalogo>();
builder.Services.AddSingleton<IVerificadorGoogle, VerificadorGoogle>();
if (builder.Configuration["Fcm:ProyectoId"] is null) builder.Services.AddSingleton<INotificaciones, NotificacionesEnRegistro>();
else builder.Services.AddSingleton<INotificaciones, NotificacionesFcm>();
builder.Services.AddSingleton<EnvioDeResumenDiario>();
builder.Services.AddSingleton<EstadosDePago>();
builder.Services.AddSingleton<RevisionDeEstadoDePago>();
builder.Services.AddHostedService(servicios => servicios.GetRequiredService<RevisionDeEstadoDePago>());
builder.Services.AddHostedService(servicios => servicios.GetRequiredService<EnvioDeResumenDiario>());
if (builder.Configuration["Correo:Servidor"] is null) builder.Services.AddSingleton<ICorreo, CorreoEnRegistro>();
else builder.Services.AddSingleton<ICorreo, CorreoSmtp>();
builder.Services.ConfigureHttpJsonOptions(o => Json.Configurar(o.SerializerOptions));

var app = builder.Build();

// `dotnet run -- sembrar <negocio> <dueño> <correo> <contraseña>` siembra un Negocio a mano.
if (args is ["sembrar", var nombre, var dueno, var correo, var contrasena])
{
    var (negocioId, _) = await new Siembra(app.Services.GetRequiredService<IRepositorios>())
        .SembrarNegocio(nombre, dueno, correo, contrasena);
    Console.WriteLine($"Negocio sembrado: {negocioId}");
    return;
}

RutasDeSesion.Mapear(app);
RutasDeGuia.Mapear(app);
RutasDeUsuarios.Mapear(app);
RutasDeCuentas.Mapear(app);
RutasDeProductos.Mapear(app);
Importacion.Mapear(app);
RutasDeDispositivos.Mapear(app);
RutasDeDispositivos.MapearBajas(app);
RutasDeDispositivos.MapearDisenos(app);
RutasDeSincronizacion.Mapear(app);
RutasDeVentas.Mapear(app);
RutasParaFacturar.Mapear(app);
RutasDeReportes.Mapear(app);
ExportarTodo.Mapear(app);
RutasDeResumenDiario.Mapear(app);
RutasDeInventario.Mapear(app);
RutasDeConteos.Mapear(app);
RutasDeProgramaciones.Mapear(app);
RutasDeClientes.Mapear(app);
RutasDeSoporte.Mapear(app);

app.Run();

public partial class Program;
