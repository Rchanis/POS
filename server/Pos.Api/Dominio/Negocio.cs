namespace Pos.Api.Dominio;

/// <summary>La empresa que contrata el SaaS. Todo recurso de la API cuelga de un Negocio.</summary>
public sealed record Negocio(Guid Id, string Nombre, Regimen Regimen = Regimen.General)
{
    public DatosFiscales? DatosFiscales { get; init; }
    public Configuracion Configuracion { get; init; } = new();

    /// <summary>Lo que lleva soporte: plan, pagos, teléfono del Dueño y DPI del titular para recuperar la cuenta.</summary>
    public DatosDeSoporte Soporte { get; init; } = new();
}

public sealed record DatosDeSoporte
{
    public string? Plan { get; init; }
    public string? TelefonoDueno { get; init; }

    /// <summary>Solo dígitos.</summary>
    public string? DpiTitular { get; init; }

    public DateOnly? PagadoHasta { get; init; }
    public List<PagoDelNegocio> Pagos { get; init; } = [];
    public DateTimeOffset? CreadoEn { get; init; }

    /// <summary>Los avisos de pago vencido ya mandados (por días: 60, 85); se limpian al pagar.</summary>
    public List<int> AvisosDePago { get; init; } = [];

    /// <summary>Cuándo se borraron los datos por falta de pago.</summary>
    public DateTimeOffset? DatosBorradosEn { get; init; }
}

public sealed record PagoDelNegocio(DateOnly PagadoHasta, decimal? Monto, string? Nota, DateTimeOffset Fecha);

/// <summary>La configuración del Negocio que baja a las Cajas.</summary>
public sealed record Configuracion
{
    public const string Efectivo = "Efectivo";
    public const string Fiado = "Fiado";

    /// <summary>Un Negocio nuevo arranca con Efectivo, Tarjeta y Transferencia encendidos y sin Comprobante.</summary>
    public List<MetodoPago> MetodosPago { get; init; } =
    [
        new(Efectivo, true, false),
        new("Tarjeta", true, false),
        new("Transferencia", true, false),
        new(Fiado, true, false),
    ];

    /// <summary>Si está encendido, el Cajero hace el Alta rápida con Autorización del Dueño. Viene apagado.</summary>
    public bool AltaRapidaAlVender { get; init; }

    /// <summary>Al pasar el Límite de Fiado: false avisa (por defecto), true bloquea la parte fiada que lo pasa.</summary>
    public bool LimiteFiadoBloquea { get; init; }

    /// <summary>Al devolver una Venta más vieja que esto, la Caja avisa sin bloquear.</summary>
    public int DiasAvisoDevolucion { get; init; } = 30;

    /// <summary>Plazo para emitir la FEL fuera del POS; "Para facturar" destaca lo que lo pasa.</summary>
    public int DiasPlazoFel { get; init; } = 10;

    /// <summary>El Resumen diario por notificación: a qué hora de Guatemala llega y si está encendido.</summary>
    public AjustesDeResumenDiario ResumenDiario { get; init; } = new();

    /// <summary>El último día (de Guatemala) en que se mandó el Resumen diario, para no mandarlo dos veces.</summary>
    public DateOnly? ResumenDiarioEnviado { get; init; }

    /// <summary>La Guía de inicio del Dueño. Null en los Negocios de antes de la guía: cuentan como ya terminados.</summary>
    public GuiaDeInicio? Guia { get; init; }
}

public sealed record AjustesDeResumenDiario(bool Encendido = true, string Hora = "21:00");

/// <summary>Lo que la Guía de inicio guarda; lo demás (PIN, dispositivo, Turno, Productos...) se deduce de los datos.</summary>
public sealed record GuiaDeInicio
{
    public bool NegocioConfirmado { get; init; }
    public DateTimeOffset? AvisoFelConfirmadoEn { get; init; }
    public Guid? AvisoFelConfirmadoPor { get; init; }

    /// <summary>Primeros pasos que no se pueden deducir y el Dueño marca a mano (la impresora).</summary>
    public List<string> PasosHechos { get; init; } = [];

    public bool PrimerosPasosOcultos { get; init; }

    /// <summary>Una vez terminados los pasos obligatorios no vuelven a pedirse.</summary>
    public bool Terminada { get; init; }
}

/// <summary>Un método de pago: si está encendido y si pide Comprobante de pago.</summary>
public sealed record MetodoPago(string Nombre, bool Encendido, bool PideComprobante);

/// <summary>Los datos fiscales que salen en el Ticket. El logo va como PNG en base64.</summary>
public sealed record DatosFiscales(
    string? Nit, string? RazonSocial, string? NombreComercial, string? Establecimiento, string? Direccion,
    string? FraseIsr, string? Logo);

/// <summary>Régimen del IVA del Negocio.</summary>
public enum Regimen
{
    General,
    PequenoContribuyente,
}

public enum Rol
{
    Dueno,
    Cajero,
}

/// <summary>Persona que entra en nombre de un Negocio, como Dueño o Cajero.</summary>
/// <summary>Un Usuario del Negocio. El Cajero no tiene correo ni contraseña: entra a la Caja con su PIN.</summary>
public sealed record Usuario(Guid Id, Guid NegocioId, string Nombre, string? Correo, string? HashContrasena, Rol Rol)
{
    /// <summary>Hash del PIN de 4 dígitos (PBKDF2 con sal); la Caja lo baja para verificar sin conexión.</summary>
    public string? HashPin { get; init; }

    public bool Activo { get; init; } = true;

    /// <summary>El Dueño titular del Negocio: nadie lo puede desactivar.</summary>
    public bool Titular { get; init; }
}

/// <summary>Sesión abierta por un Usuario; el token viaja como Bearer.</summary>
public sealed record Sesion(string Token, Guid UsuarioId, Guid NegocioId, Rol Rol);
