namespace Pos.Api.Tests.Apoyo;

/// <summary>Un reloj que una prueba puede fijar o adelantar. Mientras no se fije, da la hora real.</summary>
public sealed class RelojDePrueba : TimeProvider
{
    private DateTimeOffset? _fijo;

    public void Fijar(DateTimeOffset ahora) => _fijo = ahora;

    public void Adelantar(TimeSpan tiempo) => _fijo = GetUtcNow() + tiempo;

    public override DateTimeOffset GetUtcNow() => _fijo ?? base.GetUtcNow();
}
