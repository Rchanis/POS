using Pos.Api.Dominio;

namespace Pos.Api.Tests.Dominio;

/// <summary>
/// Los mismos ejemplos del dominio que prueban el módulo Medidas de la app (app/test/dominio/medidas_test.dart),
/// porque el servidor tiene su propia versión de la regla (ADR 0003).
/// </summary>
public class MedidasPruebas
{
    [Theory]
    [InlineData("qq", "lb", 100)]
    [InlineData("lb", "oz", 16)]
    [InlineData("kg", "lb", 2.20462)]
    [InlineData("m", "cm", 100)]
    [InlineData("pie", "plg", 12)]
    [InlineData("gal", "l", 3.78541)]
    public void Conversiones_estandar(string de, string a, decimal esperado) =>
        Assert.Equal(esperado, Math.Round(Medidas.EquivalenciaEstandar(de, a)!.Value, 5));

    [Theory]
    [InlineData("m", "lb")]
    [InlineData("pza", "m")]
    [InlineData("prc", "pza")]
    public void No_convierte_entre_dimensiones_distintas_ni_con_unidades_propias(string de, string a) =>
        Assert.Null(Medidas.EquivalenciaEstandar(de, a));

    [Fact]
    public void Tubo_2_piezas_de_6_m_son_12_m() =>
        Assert.Equal(12m, Medidas.ABase(2, 6, Medidas.Predefinida("m")!));

    [Fact]
    public void Carne_una_caja_de_20_kg_vendida_por_libra_son_44_092_lb() =>
        Assert.Equal(44.092m, Medidas.ABase(1, 20 * Medidas.EquivalenciaEstandar("kg", "lb")!.Value, Medidas.Predefinida("lb")!));

    [Fact]
    public void Redondea_a_los_decimales_de_la_unidad_base() =>
        Assert.Equal(2.33m, Medidas.ABase(1, 2.3333m, Medidas.Predefinida("m")!));
}
