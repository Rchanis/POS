using Pos.Repositorio;

namespace Pos;

/// <summary>Datos inventados para desarrollo.</summary>
public static class Semilla
{
    public static async Task Sembrar(IRepositorio repositorio)
    {
        var negocio = new Negocio(new Guid("11111111-1111-4111-8111-111111111111"), "Mi Tienda");
        await repositorio.CrearNegocio(negocio,
        [
            new(negocio.Id, new Guid("22222222-2222-4222-8222-222222222222"), "Ana", Rol.Dueno),
            new(negocio.Id, new Guid("33333333-3333-4333-8333-333333333333"), "Luis", Rol.Cajero),
        ]);

        (string Nombre, decimal Precio)[] productos =
        [
            ("Aceite vegetal 3.20 L", 81m), ("Papel higiénico 36 rollos", 142m), ("Detergente en polvo 10 kg", 154m),
            ("Café molido 1 kg", 150m), ("Arroz 10 lb", 58m), ("Leche en polvo 2.2 kg", 162m),
        ];
        foreach (var (i, producto) in productos.Index())
            await repositorio.CrearProducto(new(
                negocio.Id, new Guid($"44444444-4444-4444-8444-{i + 1:D12}"), producto.Nombre, producto.Precio));

        (string Nombre, string Telefono)[] clientes =
            [("Marta Pérez", "5555-0101"), ("Luis Caal", "5555-0102"), ("Comedor La Esquina", "5555-0103")];
        foreach (var (i, cliente) in clientes.Index())
            await repositorio.CrearCliente(new(
                negocio.Id, new Guid($"55555555-5555-4555-8555-{i + 1:D12}"), cliente.Nombre, cliente.Telefono), true);
    }
}
