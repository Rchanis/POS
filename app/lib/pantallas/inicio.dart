import 'package:material_ui/material_ui.dart';

import '../aplicacion.dart';
import '../catalogo/catalogo_remoto.dart';
import '../catalogo/conteos_remotos.dart';
import '../catalogo/inventario_remoto.dart';
import '../documentos/compartir.dart';
import '../l10n/textos.dart';
import 'caja.dart';
import 'clientes.dart';
import 'conteos.dart';
import 'datos_fiscales.dart';
import 'diseno_de_caja.dart';
import 'dispositivos.dart';
import 'entrada.dart';
import 'entradas_registradas.dart';
import 'existencias_bajas.dart';
import 'fiados.dart';
import 'guia.dart';
import 'metodos_pago.dart';
import 'para_facturar.dart';
import 'productos.dart';
import 'reportes.dart';
import 'resumen_diario.dart';
import 'usuarios.dart';
import 'ventas.dart';
import '../caja/motor_caja.dart';
import 'aviso_estado_de_pago.dart';

/// Inicio del Usuario: el nombre de su Negocio y lo que puede hacer en este dispositivo.
class PantallaInicio extends StatelessWidget {
  const PantallaInicio({super.key, required this.aplicacion});

  final Aplicacion aplicacion;

  Future<void> _intentar(BuildContext context, Future<void> Function() accion) async {
    final t = Textos.of(context);
    try {
      await accion();
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensajeDeError(t, e))));
    }
  }

  Future<void> _renombrar(BuildContext context) async {
    final t = Textos.of(context);
    final control = TextEditingController(text: aplicacion.dispositivo?.nombre);
    final nombre = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.renombrarCaja),
        content: TextField(controller: control, decoration: InputDecoration(labelText: t.nombreDeLaCaja), autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t.cancelar)),
          FilledButton(onPressed: () => Navigator.pop(context, control.text.trim()), child: Text(t.guardar)),
        ],
      ),
    );
    if (nombre != null && nombre.isNotEmpty && context.mounted) {
      await _intentar(context, () => aplicacion.renombrarCaja(nombre));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Textos.of(context);
    final dispositivo = aplicacion.dispositivo;
    final motor = aplicacion.motor;
    // En una Caja manda quién entró con su PIN; sin Caja, la sesión.
    final esDueno = motor != null ? motor.usuario?.esDueno ?? false : aplicacion.sesion?.esDueno ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(aplicacion.nombreNegocio ?? ''),
        actions: [TextButton(onPressed: aplicacion.cerrarSesion, child: Text(t.salir))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(t.hola(motor?.usuario?.nombre ?? aplicacion.sesion?.nombre ?? ''), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          FutureBuilder(
            future: aplicacion.estadoDePago(),
            builder: (context, estado) => AvisoEstadoDePago(
              estado: estado.data?.$1 ?? EstadoDePago.normal,
              diasParaSoloConsulta: estado.data?.$2,
            ),
          ),
          if (esDueno) TarjetaPrimerosPasos(aplicacion: aplicacion),
          if (dispositivo == null && esDueno)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(t.registrarDispositivoTitulo, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => _intentar(context, () => aplicacion.registrarDispositivo('Caja')),
                    child: Text(t.registrarComoCaja),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => _intentar(context, () => aplicacion.registrarDispositivo('SoloAdministrar')),
                    child: Text(t.registrarSoloAdministrar),
                  ),
                ]),
              ),
            ),
          if (dispositivo != null) Text(t.esteDispositivo(dispositivo.nombre)),
          if (motor != null)
            TarjetasDeConteo(conteos: ConteosRemotos(motor.api), esDueno: esDueno, productos: motor.productos),
          if (motor != null)
            ListTile(
              leading: const Icon(Icons.point_of_sale),
              title: Text(t.vender),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PantallaCaja(motor: motor, alCambiarUsuario: aplicacion.cambioDeUsuario))),
            ),
          if (motor != null && esDueno)
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(t.renombrarCaja),
              onTap: () => _renombrar(context),
            ),
          if (esDueno)
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(t.productos),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaProductos(catalogo: CatalogoRemoto(aplicacion.api)),
              )),
            ),
          if (esDueno && aplicacion.sesion != null)
            ListTile(
              leading: const Icon(Icons.trending_down),
              title: Text(t.existenciasBajas),
              trailing: ContadorExistenciasBajas(inventario: InventarioRemoto(aplicacion.api)),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaExistenciasBajas(inventario: InventarioRemoto(aplicacion.api)),
              )),
            ),
          if (esDueno && aplicacion.sesion != null)
            ListTile(
              leading: const Icon(Icons.checklist),
              title: Text(t.conteos),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaConteos(
                  conteos: ConteosRemotos(aplicacion.api),
                  esDueno: true,
                  productos: CatalogoRemoto(aplicacion.api).productos,
                  categorias: CatalogoRemoto(aplicacion.api).categorias,
                ),
              )),
            ),
          if (esDueno && aplicacion.sesion != null)
            ListTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: Text(t.entradasRegistradas),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaEntradasRegistradas(inventario: InventarioRemoto(aplicacion.api)),
              )),
            ),
          if (aplicacion.sesion != null)
            ListTile(
              leading: const Icon(Icons.local_shipping_outlined),
              title: Text(t.entradas),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaEntrada(
                  catalogo: CatalogoRemoto(aplicacion.api),
                  inventario: InventarioRemoto(aplicacion.api),
                  conCosto: esDueno,
                ),
              )),
            ),
          if (esDueno)
            ListTile(
              leading: const Icon(Icons.dashboard_customize_outlined),
              title: Text(t.disenoDeCaja),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaDisenoDeCaja(catalogo: CatalogoRemoto(aplicacion.api)),
              )),
            ),
          if (esDueno)
            ListTile(
              leading: const Icon(Icons.request_quote_outlined),
              title: Text(t.fiados),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaFiados(api: aplicacion.api, negocio: aplicacion.nombreNegocio ?? ''),
              )),
            ),
          if (esDueno)
            ListTile(
              leading: const Icon(Icons.contacts_outlined),
              title: Text(t.clientes),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PantallaClientes(api: aplicacion.api, negocio: aplicacion.nombreNegocio ?? ''))),
            ),
          if (esDueno)
            ListTile(
              leading: const Icon(Icons.people_outline),
              title: Text(t.usuarios),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaUsuarios(api: aplicacion.api),
              )),
            ),
          if (esDueno)
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: Text(t.datosFiscales),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaDatosFiscales(api: aplicacion.api),
              )),
            ),
          if (esDueno)
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: Text(t.metodosDePago),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaMetodosPago(api: aplicacion.api),
              )),
            ),
          if (esDueno && aplicacion.sesion != null)
            ListTile(
              leading: const Icon(Icons.bar_chart),
              title: Text(t.reportes),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaReportes(api: aplicacion.api, negocio: aplicacion.nombreNegocio ?? ''),
              )),
            ),
          if (esDueno && aplicacion.sesion != null)
            ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: Text(t.exportarTodo),
              subtitle: Text(t.exportarTodoAyuda),
              onTap: () => _intentar(context, () async =>
                  Compartir.archivo(await aplicacion.api.descargar('/exportar'), '${aplicacion.nombreNegocio ?? 'Negocio'} - toda la información.xlsx')),
            ),
          if (esDueno && aplicacion.sesion != null)
            ListTile(
              leading: const Icon(Icons.devices_other),
              title: Text(t.dispositivos),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaDispositivos(aplicacion: aplicacion),
              )),
            ),
          if (esDueno && aplicacion.sesion != null)
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: Text(t.resumenDiario),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaResumenDiario(api: aplicacion.api),
              )),
            ),
          if (esDueno && aplicacion.sesion != null)
            ListTile(
              leading: const Icon(Icons.assignment_outlined),
              title: Text(t.paraFacturar),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaParaFacturar(api: aplicacion.api),
              )),
            ),
          if (esDueno)
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(t.ventas),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PantallaVentas(api: aplicacion.api),
              )),
            ),
        ],
      ),
    );
  }
}
