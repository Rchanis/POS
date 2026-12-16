using Pos.Api.Cuentas;
using Pos.Api.Dominio;
using Pos.Api.Repositorios;

namespace Pos.Api.Negocios;

/// <summary>Normal, Gracia (vende con aviso), SoloConsulta (se ve y se exporta, no se cambia) y Borrado.</summary>
public enum EstadoDePago
{
    Normal,
    Gracia,
    SoloConsulta,
    Borrado,
}

/// <summary>La gracia cuenta desde que vence el pago; los avisos y el borrado, desde que empieza Solo consulta. Son parámetros ("EstadoDePago:DiasGracia"…).</summary>
public sealed record DiasDePago(int Gracia, int PrimerAviso, int SegundoAviso, int Borrado)
{
    public static DiasDePago De(IConfiguration c) => new(
        c.GetValue("EstadoDePago:DiasGracia", 10), c.GetValue("EstadoDePago:DiasPrimerAviso", 60),
        c.GetValue("EstadoDePago:DiasSegundoAviso", 85), c.GetValue("EstadoDePago:DiasBorrado", 90));
}

/// <summary>Ticket 49: el estado de pago del Negocio según lo que soporte marca en el panel interno.</summary>
public sealed class EstadosDePago(IConfiguration configuracion, TimeProvider reloj)
{
    private static readonly TimeSpan Guatemala = TimeSpan.FromHours(-6);

    public DiasDePago Dias { get; } = DiasDePago.De(configuracion);

    public DateOnly Hoy => DateOnly.FromDateTime(reloj.GetUtcNow().ToOffset(Guatemala).DateTime);

    /// <summary>Cuántos días lleva vencido el pago (0 o menos: al día). Sin fecha de pago, el Negocio está al día.</summary>
    public int DiasVencido(Negocio negocio) => negocio.Soporte.PagadoHasta is { } hasta ? Hoy.DayNumber - hasta.DayNumber : 0;

    /// <summary>Cuántos días lleva en Solo consulta (cuentan después de la gracia); 0 si todavía no llega.</summary>
    public int DiasEnSoloConsulta(Negocio negocio) => Math.Max(0, DiasVencido(negocio) - Dias.Gracia);

    public EstadoDePago De(Negocio negocio)
    {
        if (negocio.Soporte.DatosBorradosEn is not null && DiasVencido(negocio) > 0) return EstadoDePago.Borrado;
        var dias = DiasVencido(negocio);
        if (dias <= 0) return EstadoDePago.Normal;
        if (dias <= Dias.Gracia) return EstadoDePago.Gracia;
        return DiasEnSoloConsulta(negocio) >= Dias.Borrado ? EstadoDePago.Borrado : EstadoDePago.SoloConsulta;
    }

    /// <summary>El Negocio como lo ve la app, con su estado de pago.</summary>
    public NegocioVista Vista(Negocio negocio)
    {
        var estado = De(negocio);
        return NegocioVista.De(negocio) with
        {
            EstadoDePago = estado,
            PagadoHasta = negocio.Soporte.PagadoHasta,
            DiasParaSoloConsulta = estado == EstadoDePago.Gracia ? Dias.Gracia - DiasVencido(negocio) : null,
        };
    }
}

/// <summary>
/// Revisa cada hora los Negocios en Solo consulta: avisa por correo al titular a los 60 y 85 días y a los 90 borra sus
/// datos (quedan el Negocio y sus Usuarios, para que pueda volver a pagar y empezar de nuevo).
/// </summary>
public sealed class RevisionDeEstadoDePago(IRepositorios repos, EstadosDePago estados, ICorreo correo, IConfiguration configuracion,
    TimeProvider reloj, ILogger<RevisionDeEstadoDePago> registro) : BackgroundService
{
    public async Task Revisar()
    {
        var dias = estados.Dias;
        foreach (var negocio in await repos.Negocios.Todos())
        {
            var vencido = estados.DiasEnSoloConsulta(negocio);
            if (vencido <= 0) continue;
            var soporte = negocio.Soporte;
            if (vencido >= dias.Borrado && soporte.DatosBorradosEn is null)
            {
                await BorrarDatos(negocio.Id);
                await repos.Negocios.Actualizar(negocio with { Soporte = soporte with { DatosBorradosEn = reloj.GetUtcNow() } });
                registro.LogWarning("Se borraron los datos del Negocio {Negocio}: {Dias} días en Solo consulta", negocio.Id, vencido);
                continue;
            }
            foreach (var aviso in new[] { dias.PrimerAviso, dias.SegundoAviso })
            {
                if (vencido < aviso || soporte.AvisosDePago.Contains(aviso) || vencido >= dias.Borrado) continue;
                var titular = (await repos.Usuarios.Todos(negocio.Id)).FirstOrDefault(u => u.Titular && u.Correo is not null);
                if (titular is not null)
                    await correo.Enviar(titular.Correo!, $"Tu pago del POS de {negocio.Nombre} está vencido",
                        $"El POS lleva {vencido} días en Solo consulta porque el pago venció. Si no se paga, a los {dias.Borrado} días " +
                        "se borran los datos. Antes de eso puedes exportar toda la información desde la app.");
                soporte = soporte with { AvisosDePago = [.. soporte.AvisosDePago, aviso] };
                await repos.Negocios.Actualizar(negocio with { Soporte = soporte });
            }
        }
    }

    private async Task BorrarDatos(Guid negocioId)
    {
        await repos.Productos.BorrarTodo(negocioId);
        await repos.Dispositivos.BorrarTodo(negocioId);
        await repos.Ventas.BorrarTodo(negocioId);
        await repos.Turnos.BorrarTodo(negocioId);
        await repos.Operaciones.BorrarTodo(negocioId);
        await repos.Unidades.BorrarTodo(negocioId);
        await repos.Categorias.BorrarTodo(negocioId);
        await repos.Movimientos.BorrarTodo(negocioId);
        await repos.Entradas.BorrarTodo(negocioId);
        await repos.Clientes.BorrarTodo(negocioId);
        await repos.Cuentas.BorrarTodo(negocioId);
        await repos.Avisos.BorrarTodo(negocioId);
        await repos.Conteos.BorrarTodo(negocioId);
        await repos.Programaciones.BorrarTodo(negocioId);
        await repos.Notificaciones.BorrarTodo(negocioId);
    }

    protected override async Task ExecuteAsync(CancellationToken alto)
    {
        if (configuracion["EstadoDePago:Automatico"] == "false") return;
        using var cada = new PeriodicTimer(TimeSpan.FromHours(1), reloj);
        do
        {
            try
            {
                await Revisar();
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                registro.LogError(e, "Falló la revisión del estado de pago");
            }
        } while (await cada.WaitForNextTickAsync(alto));
    }
}
