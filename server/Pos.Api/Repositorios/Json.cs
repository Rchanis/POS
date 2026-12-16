using System.Text.Json;
using System.Text.Json.Serialization;

namespace Pos.Api.Repositorios;

/// <summary>Las mismas opciones de JSON para la API y para lo que la capa guarda como texto.</summary>
public static class Json
{
    public static readonly JsonSerializerOptions Opciones = Configurar(new JsonSerializerOptions(JsonSerializerDefaults.Web));

    public static JsonSerializerOptions Configurar(JsonSerializerOptions opciones)
    {
        opciones.Converters.Add(new JsonStringEnumConverter());
        opciones.DefaultIgnoreCondition = JsonIgnoreCondition.Never;
        return opciones;
    }

    public static string Escribir<T>(T valor) => JsonSerializer.Serialize(valor, Opciones);

    public static T Leer<T>(string texto) => JsonSerializer.Deserialize<T>(texto, Opciones)!;
}
