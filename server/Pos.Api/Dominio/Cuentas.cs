using Pos.Api.Repositorios;

namespace Pos.Api.Dominio;

/// <summary>Invitación a otro Dueño. El enlace lleva "negocio.invitacion.secreto"; se guarda solo el hash.</summary>
public sealed record Invitacion : IDocumento
{
    public required Guid Id { get; init; }
    public required string Nombre { get; init; }
    public string? Correo { get; init; }
    public string? Telefono { get; init; }
    public required string HashSecreto { get; init; }
    public required Guid InvitadoPor { get; init; }
    public required DateTimeOffset ExpiraEn { get; init; }
    public Guid? AceptadaPor { get; init; }
}

/// <summary>Enlace para recuperar la contraseña: dura una hora y sirve una vez.</summary>
public sealed record Recuperacion : IDocumento
{
    public required Guid Id { get; init; }
    public required Guid UsuarioId { get; init; }
    public required string HashSecreto { get; init; }
    public required DateTimeOffset ExpiraEn { get; init; }
    public bool Usada { get; init; }
}

/// <summary>Una instalación de la app donde un Dueño ya entró; la primera vez se le avisa por correo.</summary>
public sealed record AccesoDeDueno : IDocumento
{
    public required Guid Id { get; init; }
    public required Guid UsuarioId { get; init; }
    public required string Instalacion { get; init; }
    public required DateTimeOffset PrimeraVez { get; init; }
}
