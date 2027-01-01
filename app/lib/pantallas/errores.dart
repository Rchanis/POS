import 'package:material_ui/material_ui.dart';

import '../caja/api.dart';
import '../caja/cola.dart';
import '../caja/precio_confirmado.dart';
import '../textos/textos.dart';

/// Lo que se le dice a la persona cuando algo falla.
String textoDeError(Textos textos, Object error) => switch (error) {
  SinConexion() => textos.necesitaInternet,
  Rechazo(codigo: fallaDelServidor) => textos.errorFallaDelServidor,
  Rechazo(codigo: 'solo_dueno') => textos.errorSoloDueno,
  Rechazo(codigo: 'funcion_apagada') => textos.errorFuncionApagada,
  Rechazo(codigo: 'necesita_compras') => textos.necesitaCompras,
  Rechazo(codigo: 'no_se_puede_apagar') => textos.motivoDesconocido,
  Rechazo(codigo: 'cliente_desconocido') => textos.errorClienteDesconocido,
  Rechazo(codigo: 'foto_desconocida') => textos.errorFotoDesconocida,
  Rechazo(codigo: 'foto_invalida') => textos.errorFotoInvalida,
  Rechazo(codigo: 'foto_muy_grande') => textos.errorFotoMuyGrande,
  Rechazo(codigo: 'enlace_invalido') => textos.errorEnlaceInvalido,
  Rechazo(codigo: 'busqueda_invalida') => textos.errorBusquedaInvalida(
    marcaDeCodigo,
  ),
  Rechazo(codigo: 'linea_cerrada') => textos.errorLineaCerrada,
  Rechazo(codigo: 'datos_invalidos') => textos.errorDatosInvalidos,
  Rechazo(codigo: 'sin_usuario') => textos.errorSinUsuario,
  Rechazo(codigo: 'entrada_ya_guardada') => textos.errorEntradaYaGuardada,
  Rechazo(codigo: 'elija_proveedor') => textos.errorElijaProveedor,
  Rechazo(codigo: 'entrada_invalida') => textos.errorEntradaInvalida,
  Rechazo(codigo: 'fecha_futura') => textos.errorFechaFutura,
  Rechazo(codigo: 'falta_nombre') => textos.errorFaltaNombre,
  Rechazo(codigo: 'cambio_mas_nuevo') => textos.errorCambioMasNuevo,
  Rechazo(codigo: 'otro_precio_mas_nuevo') => textos.errorOtroPrecioMasNuevo,
  Rechazo(codigo: 'precio_ya_cambio') => textos.errorPrecioYaCambio,
  Rechazo(codigo: 'ya_llego') => textos.errorYaLlego,
  Rechazo(codigo: 'viaje_cambio') => textos.errorViajeCambio,
  Rechazo(codigo: 'viaje_ya_cerrado') => textos.errorViajeYaCerrado,
  Rechazo(codigo: 'viaje_desconocido') => textos.errorViajeDesconocido,
  Rechazo(codigo: 'gasto_desconocido') => textos.errorGastoDesconocido,
  Rechazo(codigo: 'sin_costo_desconocido') => textos.errorSinCostoDesconocido,
  Rechazo(codigo: 'viaje_cerrado') => textos.errorViajeCerrado,
  Rechazo(codigo: 'nada_en_camino') => textos.nadaEnCamino,
  Rechazo(codigo: 'ya_entro') => textos.errorYaEntro,
  Rechazo(codigo: 'ya_comprada') => textos.errorYaComprada,
  Rechazo(codigo: 'compras_sin_subir') => textos.errorComprasSinSubir,
  Rechazo(codigo: 'ya_tiene_costo') => textos.errorYaTieneCosto,
  Rechazo(codigo: 'linea_desconocida') => textos.errorLineaDesconocida,
  Rechazo(codigo: 'producto_desconocido' || 'proveedor_desconocido') =>
    textos.errorNoEsDelNegocio,
  Rechazo(codigo: 'sin_caja' || 'caja_desconocida') => textos.noEsCaja,
  Rechazo(codigo: 'sin_turno') => textos.errorSinTurno,
  Rechazo(codigo: 'turno_abierto') => textos.errorTurnoAbierto,
  Rechazo(codigo: 'turno_cerrado' || 'turno_desconocido') =>
    textos.errorTurnoDesconocido,
  Rechazo(codigo: 'anticipo_de_mas') => textos.errorAnticipoDeMas,
  Rechazo(codigo: 'falta_comprobante') => textos.errorFaltaComprobante,
  Rechazo(codigo: 'encargo_no_subio') => textos.errorEncargoNoSubio,
  Rechazo(codigo: 'encargo_desconocido') => textos.errorEncargoDesconocido,
  Rechazo(codigo: 'numero_repetido') => textos.errorNumeroRepetido,
  Rechazo(codigo: 'no_ha_llegado') => textos.errorNoHaLlegado,
  Rechazo(codigo: 'entrega_cambio') => textos.errorEntregaCambio,
  Rechazo(codigo: 'precio_desconocido') => textos.errorPrecioDesconocido,
  Rechazo(codigo: 'pago_no_cuadra') => textos.errorPagoNoCuadra,
  Rechazo(codigo: 'no_puede_fiar') => textos.errorNoPuedeFiar,
  Rechazo(codigo: 'sobre_el_limite') => textos.errorSobreElLimite,
  Rechazo(codigo: 'devolucion_de_mas') => textos.errorDevolucionDeMas,
  Rechazo(codigo: 'sin_efectivo') => textos.errorSinEfectivo,
  Rechazo(codigo: 'encargo_cerrado') => textos.errorEncargoCerrado,
  Rechazo(codigo: 'cancelar_pide_dueno') => textos.errorCancelarPideDueno,
  Rechazo(codigo: 'encargo_cambio') => textos.errorEncargoCambio,
  Rechazo(codigo: 'saldo_a_favor_no_alcanza') => textos.errorSaldoAFavor,
  Rechazo(codigo: 'cambio_por_confirmar') => textos.errorPorConfirmar,
  Rechazo(codigo: 'corte_por_confirmar') => textos.errorCortePorConfirmar,
  Rechazo(codigo: 'algo_sin_subir') => textos.errorAlgoSinSubir,
  _ => textos.errorDesconocido,
};

/// Lo que impide apagar una Función, en una línea.
String textoDeMotivo(Textos textos, Motivo motivo) => switch (motivo.codigo) {
  'encargos_abiertos' => textos.motivoEncargosAbiertos(motivo.cantidad),
  'cosas_compradas' => textos.motivoCosasCompradas(motivo.cantidad),
  _ => textos.motivoDesconocido,
};

/// Muestra lo que se está cargando; si falla, lo dice y deja reintentar.
class Cargado<T> extends StatelessWidget {
  const Cargado({
    super.key,
    required this.futuro,
    required this.reintentar,
    required this.construir,
  });

  final Future<T> futuro;
  final VoidCallback reintentar;
  final Widget Function(T datos) construir;

  @override
  Widget build(BuildContext context) {
    final textos = Textos.of(context);
    return FutureBuilder(
      future: futuro,
      builder: (context, estado) {
        if (estado.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (estado.error case final error?) {
          return Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Text(textoDeError(textos, error)),
                OutlinedButton(
                  onPressed: reintentar,
                  child: Text(textos.reintentar),
                ),
              ],
            ),
          );
        }
        return construir(estado.data as T);
      },
    );
  }
}

/// Dice abajo de la pantalla que una acción falló.
void avisarError(BuildContext context, Object error) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(textoDeError(Textos.of(context), error))),
    );
