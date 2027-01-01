using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Pos;

/// <summary>
/// El mismo JSON en las rutas y en la cola: enum como texto, decimales como texto ("1234.50", porque Dart leería un
/// número como punto flotante) y un dato que falta es un error, no un null.
/// </summary>
public static class FormatoJson
{
    public static readonly JsonSerializerOptions Opciones = Configurar(new(JsonSerializerDefaults.Web));

    public static JsonSerializerOptions Configurar(JsonSerializerOptions opciones)
    {
        opciones.RespectNullableAnnotations = true;
        opciones.RespectRequiredConstructorParameters = true;
        opciones.Converters.Add(new JsonStringEnumConverter(JsonNamingPolicy.CamelCase, allowIntegerValues: false));
        opciones.Converters.Add(new DecimalComoTexto());
        return opciones;
    }

    private class DecimalComoTexto : JsonConverter<decimal>
    {
        public override decimal Read(ref Utf8JsonReader lector, Type tipo, JsonSerializerOptions opciones) =>
            lector.TokenType == JsonTokenType.String
            && decimal.TryParse(lector.GetString(), NumberStyles.AllowDecimalPoint | NumberStyles.AllowLeadingSign,
                CultureInfo.InvariantCulture, out var valor)
                ? valor
                : throw new JsonException();

        public override void Write(Utf8JsonWriter escritor, decimal valor, JsonSerializerOptions opciones) =>
            escritor.WriteStringValue(valor.ToString(CultureInfo.InvariantCulture));
    }
}
