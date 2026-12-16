import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'textos_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of Textos
/// returned by `Textos.of(context)`.
///
/// Applications need to include `Textos.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/textos.dart';
///
/// return MaterialApp(
///   localizationsDelegates: Textos.localizationsDelegates,
///   supportedLocales: Textos.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the Textos.supportedLocales
/// property.
abstract class Textos {
  Textos(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static Textos of(BuildContext context) {
    return Localizations.of<Textos>(context, Textos)!;
  }

  static const LocalizationsDelegate<Textos> delegate = _TextosDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('es')];

  /// No description provided for @nombreApp.
  ///
  /// In es, this message translates to:
  /// **'POS'**
  String get nombreApp;

  /// No description provided for @entrarTitulo.
  ///
  /// In es, this message translates to:
  /// **'Entrar a tu Negocio'**
  String get entrarTitulo;

  /// No description provided for @correo.
  ///
  /// In es, this message translates to:
  /// **'Correo'**
  String get correo;

  /// No description provided for @contrasena.
  ///
  /// In es, this message translates to:
  /// **'Contraseña'**
  String get contrasena;

  /// No description provided for @entrar.
  ///
  /// In es, this message translates to:
  /// **'Entrar'**
  String get entrar;

  /// No description provided for @salir.
  ///
  /// In es, this message translates to:
  /// **'Salir'**
  String get salir;

  /// No description provided for @faltaCorreoOContrasena.
  ///
  /// In es, this message translates to:
  /// **'Escribe tu correo y tu contraseña.'**
  String get faltaCorreoOContrasena;

  /// No description provided for @credencialesInvalidas.
  ///
  /// In es, this message translates to:
  /// **'El correo o la contraseña no son correctos.'**
  String get credencialesInvalidas;

  /// No description provided for @necesitaInternet.
  ///
  /// In es, this message translates to:
  /// **'Esto necesita internet. Revisa tu conexión e intenta de nuevo.'**
  String get necesitaInternet;

  /// No description provided for @errorInesperado.
  ///
  /// In es, this message translates to:
  /// **'Algo salió mal: {mensaje}'**
  String errorInesperado(String mensaje);

  /// No description provided for @hola.
  ///
  /// In es, this message translates to:
  /// **'Hola, {nombre}'**
  String hola(String nombre);

  /// No description provided for @productos.
  ///
  /// In es, this message translates to:
  /// **'Productos'**
  String get productos;

  /// No description provided for @nuevoProducto.
  ///
  /// In es, this message translates to:
  /// **'Nuevo Producto'**
  String get nuevoProducto;

  /// No description provided for @editarProducto.
  ///
  /// In es, this message translates to:
  /// **'Editar Producto'**
  String get editarProducto;

  /// No description provided for @nombre.
  ///
  /// In es, this message translates to:
  /// **'Nombre'**
  String get nombre;

  /// No description provided for @unidadBase.
  ///
  /// In es, this message translates to:
  /// **'Unidad base'**
  String get unidadBase;

  /// No description provided for @precio.
  ///
  /// In es, this message translates to:
  /// **'Precio'**
  String get precio;

  /// No description provided for @guardar.
  ///
  /// In es, this message translates to:
  /// **'Guardar'**
  String get guardar;

  /// No description provided for @cancelar.
  ///
  /// In es, this message translates to:
  /// **'Cancelar'**
  String get cancelar;

  /// No description provided for @faltaNombre.
  ///
  /// In es, this message translates to:
  /// **'Escribe el nombre.'**
  String get faltaNombre;

  /// No description provided for @faltaUnidadBase.
  ///
  /// In es, this message translates to:
  /// **'Elige la Unidad base.'**
  String get faltaUnidadBase;

  /// No description provided for @faltaPrecio.
  ///
  /// In es, this message translates to:
  /// **'Escribe el precio.'**
  String get faltaPrecio;

  /// No description provided for @precioInvalido.
  ///
  /// In es, this message translates to:
  /// **'Escribe un precio válido, como 12.50.'**
  String get precioInvalido;

  /// No description provided for @sinProductos.
  ///
  /// In es, this message translates to:
  /// **'Todavía no tienes Productos.'**
  String get sinProductos;

  /// No description provided for @reintentar.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get reintentar;

  /// No description provided for @precioPorUnidad.
  ///
  /// In es, this message translates to:
  /// **'{precio} / {unidad}'**
  String precioPorUnidad(String precio, String unidad);

  /// No description provided for @registrarDispositivoTitulo.
  ///
  /// In es, this message translates to:
  /// **'¿Cómo vas a usar este dispositivo?'**
  String get registrarDispositivoTitulo;

  /// No description provided for @registrarComoCaja.
  ///
  /// In es, this message translates to:
  /// **'Como Caja (aquí se vende)'**
  String get registrarComoCaja;

  /// No description provided for @registrarSoloAdministrar.
  ///
  /// In es, this message translates to:
  /// **'Solo administrar'**
  String get registrarSoloAdministrar;

  /// No description provided for @vender.
  ///
  /// In es, this message translates to:
  /// **'Vender'**
  String get vender;

  /// No description provided for @renombrarCaja.
  ///
  /// In es, this message translates to:
  /// **'Cambiar el nombre de la Caja'**
  String get renombrarCaja;

  /// No description provided for @nombreDeLaCaja.
  ///
  /// In es, this message translates to:
  /// **'Nombre de la Caja'**
  String get nombreDeLaCaja;

  /// No description provided for @buscarProducto.
  ///
  /// In es, this message translates to:
  /// **'Buscar Producto'**
  String get buscarProducto;

  /// No description provided for @sinConexionAviso.
  ///
  /// In es, this message translates to:
  /// **'Sin conexión. Sigues vendiendo con lo último que bajó.'**
  String get sinConexionAviso;

  /// No description provided for @esteDispositivo.
  ///
  /// In es, this message translates to:
  /// **'Este dispositivo: {nombre}'**
  String esteDispositivo(String nombre);

  /// No description provided for @fondoInicialTitulo.
  ///
  /// In es, this message translates to:
  /// **'Abrir Turno'**
  String get fondoInicialTitulo;

  /// No description provided for @fondoInicialPregunta.
  ///
  /// In es, this message translates to:
  /// **'¿Con cuánto efectivo empiezas? (puede ser Q0)'**
  String get fondoInicialPregunta;

  /// No description provided for @fondoInicial.
  ///
  /// In es, this message translates to:
  /// **'Fondo inicial'**
  String get fondoInicial;

  /// No description provided for @abrirTurno.
  ///
  /// In es, this message translates to:
  /// **'Abrir Turno'**
  String get abrirTurno;

  /// No description provided for @ventaEnCurso.
  ///
  /// In es, this message translates to:
  /// **'Venta en curso'**
  String get ventaEnCurso;

  /// No description provided for @ventaVacia.
  ///
  /// In es, this message translates to:
  /// **'Toca un Producto para agregarlo.'**
  String get ventaVacia;

  /// No description provided for @total.
  ///
  /// In es, this message translates to:
  /// **'Total'**
  String get total;

  /// No description provided for @cobrar.
  ///
  /// In es, this message translates to:
  /// **'Cobrar'**
  String get cobrar;

  /// No description provided for @cobrarEnEfectivo.
  ///
  /// In es, this message translates to:
  /// **'Cobrar en efectivo'**
  String get cobrarEnEfectivo;

  /// No description provided for @recibido.
  ///
  /// In es, this message translates to:
  /// **'Recibido'**
  String get recibido;

  /// No description provided for @vuelto.
  ///
  /// In es, this message translates to:
  /// **'Vuelto'**
  String get vuelto;

  /// No description provided for @vueltoMonto.
  ///
  /// In es, this message translates to:
  /// **'Vuelto: {monto}'**
  String vueltoMonto(String monto);

  /// No description provided for @faltaMonto.
  ///
  /// In es, this message translates to:
  /// **'Falta {monto}'**
  String faltaMonto(String monto);

  /// No description provided for @vaciar.
  ///
  /// In es, this message translates to:
  /// **'Vaciar'**
  String get vaciar;

  /// No description provided for @quitar.
  ///
  /// In es, this message translates to:
  /// **'Quitar'**
  String get quitar;

  /// No description provided for @cantidad.
  ///
  /// In es, this message translates to:
  /// **'Cantidad'**
  String get cantidad;

  /// No description provided for @cantidadNoPermitida.
  ///
  /// In es, this message translates to:
  /// **'Esa Cantidad no es válida para esta unidad.'**
  String get cantidadNoPermitida;

  /// No description provided for @ventaCobrada.
  ///
  /// In es, this message translates to:
  /// **'Venta {numero} cobrada'**
  String ventaCobrada(String numero);

  /// No description provided for @listo.
  ///
  /// In es, this message translates to:
  /// **'Listo'**
  String get listo;

  /// No description provided for @ventas.
  ///
  /// In es, this message translates to:
  /// **'Ventas'**
  String get ventas;

  /// No description provided for @sinVentas.
  ///
  /// In es, this message translates to:
  /// **'Todavía no han subido Ventas.'**
  String get sinVentas;

  /// No description provided for @anulada.
  ///
  /// In es, this message translates to:
  /// **'Anulada'**
  String get anulada;

  /// No description provided for @ventasPendientes.
  ///
  /// In es, this message translates to:
  /// **'{n, plural, =1{Tienes 1 Venta pendiente de subir. Busca conexión.} other{Tienes {n} Ventas pendientes de subir. Busca conexión.}}'**
  String ventasPendientes(int n);

  /// No description provided for @entradaDeEfectivo.
  ///
  /// In es, this message translates to:
  /// **'Entrada de efectivo'**
  String get entradaDeEfectivo;

  /// No description provided for @salidaDeEfectivo.
  ///
  /// In es, this message translates to:
  /// **'Salida de efectivo'**
  String get salidaDeEfectivo;

  /// No description provided for @monto.
  ///
  /// In es, this message translates to:
  /// **'Monto'**
  String get monto;

  /// No description provided for @motivo.
  ///
  /// In es, this message translates to:
  /// **'Motivo'**
  String get motivo;

  /// No description provided for @faltaMotivo.
  ///
  /// In es, this message translates to:
  /// **'Escribe el motivo.'**
  String get faltaMotivo;

  /// No description provided for @corteDeCaja.
  ///
  /// In es, this message translates to:
  /// **'Corte de caja'**
  String get corteDeCaja;

  /// No description provided for @corteInstrucciones.
  ///
  /// In es, this message translates to:
  /// **'Cuenta todo el efectivo de la gaveta y escribe el total.'**
  String get corteInstrucciones;

  /// No description provided for @efectivoContado.
  ///
  /// In es, this message translates to:
  /// **'Efectivo contado'**
  String get efectivoContado;

  /// No description provided for @seQuedaEnCaja.
  ///
  /// In es, this message translates to:
  /// **'Se queda en la Caja (para el siguiente Turno)'**
  String get seQuedaEnCaja;

  /// No description provided for @guardarCorte.
  ///
  /// In es, this message translates to:
  /// **'Guardar corte'**
  String get guardarCorte;

  /// No description provided for @cuadra.
  ///
  /// In es, this message translates to:
  /// **'Cuadra'**
  String get cuadra;

  /// No description provided for @faltante.
  ///
  /// In es, this message translates to:
  /// **'Faltante {monto}'**
  String faltante(String monto);

  /// No description provided for @sobrante.
  ///
  /// In es, this message translates to:
  /// **'Sobrante {monto}'**
  String sobrante(String monto);

  /// No description provided for @sinTurno.
  ///
  /// In es, this message translates to:
  /// **'No hay Turno abierto.'**
  String get sinTurno;

  /// No description provided for @movimientoGuardado.
  ///
  /// In es, this message translates to:
  /// **'Guardado'**
  String get movimientoGuardado;

  /// No description provided for @montoInvalido.
  ///
  /// In es, this message translates to:
  /// **'Revisa el monto.'**
  String get montoInvalido;

  /// No description provided for @ticketNumero.
  ///
  /// In es, this message translates to:
  /// **'Ticket {numero}'**
  String ticketNumero(String numero);

  /// No description provided for @nitNumero.
  ///
  /// In es, this message translates to:
  /// **'NIT {nit}'**
  String nitNumero(String nit);

  /// No description provided for @totalMayusculas.
  ///
  /// In es, this message translates to:
  /// **'TOTAL'**
  String get totalMayusculas;

  /// No description provided for @gravable.
  ///
  /// In es, this message translates to:
  /// **'Gravable'**
  String get gravable;

  /// No description provided for @ivaIncluido.
  ///
  /// In es, this message translates to:
  /// **'IVA incluido'**
  String get ivaIncluido;

  /// No description provided for @anuladaMayusculas.
  ///
  /// In es, this message translates to:
  /// **'ANULADA'**
  String get anuladaMayusculas;

  /// Leyenda fija de todos los Tickets. Depende del país, no solo del idioma.
  ///
  /// In es, this message translates to:
  /// **'Este documento no es una factura'**
  String get noEsFactura;

  /// No description provided for @compartirPdf.
  ///
  /// In es, this message translates to:
  /// **'PDF'**
  String get compartirPdf;

  /// No description provided for @compartirWhatsapp.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp'**
  String get compartirWhatsapp;

  /// No description provided for @ventasDelTurno.
  ///
  /// In es, this message translates to:
  /// **'Ventas del Turno'**
  String get ventasDelTurno;

  /// No description provided for @sinVentasEnTurno.
  ///
  /// In es, this message translates to:
  /// **'Todavía no hay Ventas en este Turno.'**
  String get sinVentasEnTurno;

  /// No description provided for @datosFiscales.
  ///
  /// In es, this message translates to:
  /// **'Datos fiscales'**
  String get datosFiscales;

  /// No description provided for @nit.
  ///
  /// In es, this message translates to:
  /// **'NIT'**
  String get nit;

  /// No description provided for @razonSocial.
  ///
  /// In es, this message translates to:
  /// **'Razón social'**
  String get razonSocial;

  /// No description provided for @nombreComercial.
  ///
  /// In es, this message translates to:
  /// **'Nombre comercial'**
  String get nombreComercial;

  /// No description provided for @establecimiento.
  ///
  /// In es, this message translates to:
  /// **'Establecimiento'**
  String get establecimiento;

  /// No description provided for @direccion.
  ///
  /// In es, this message translates to:
  /// **'Dirección'**
  String get direccion;

  /// No description provided for @regimen.
  ///
  /// In es, this message translates to:
  /// **'Régimen'**
  String get regimen;

  /// No description provided for @regimenGeneral.
  ///
  /// In es, this message translates to:
  /// **'General'**
  String get regimenGeneral;

  /// No description provided for @regimenPequeno.
  ///
  /// In es, this message translates to:
  /// **'Pequeño Contribuyente'**
  String get regimenPequeno;

  /// No description provided for @fraseIsr.
  ///
  /// In es, this message translates to:
  /// **'Frase de ISR'**
  String get fraseIsr;

  /// No description provided for @logo.
  ///
  /// In es, this message translates to:
  /// **'Logo'**
  String get logo;

  /// No description provided for @elegirLogo.
  ///
  /// In es, this message translates to:
  /// **'Elegir logo'**
  String get elegirLogo;

  /// No description provided for @quitarLogo.
  ///
  /// In es, this message translates to:
  /// **'Quitar logo'**
  String get quitarLogo;

  /// No description provided for @cambiarRegimenTitulo.
  ///
  /// In es, this message translates to:
  /// **'¿Cambiar el Régimen?'**
  String get cambiarRegimenTitulo;

  /// No description provided for @cambiarRegimenAviso.
  ///
  /// In es, this message translates to:
  /// **'El nuevo Régimen se aplica solo a las Ventas desde ahora. Las Ventas pasadas no cambian. Las Cajas lo usan después de sincronizar.'**
  String get cambiarRegimenAviso;

  /// No description provided for @cambiar.
  ///
  /// In es, this message translates to:
  /// **'Cambiar'**
  String get cambiar;

  /// No description provided for @guardado.
  ///
  /// In es, this message translates to:
  /// **'Guardado'**
  String get guardado;

  /// No description provided for @cobrarVenta.
  ///
  /// In es, this message translates to:
  /// **'Cobrar'**
  String get cobrarVenta;

  /// No description provided for @metodoDePago.
  ///
  /// In es, this message translates to:
  /// **'Método'**
  String get metodoDePago;

  /// No description provided for @agregarMetodo.
  ///
  /// In es, this message translates to:
  /// **'Agregar otro método'**
  String get agregarMetodo;

  /// No description provided for @referencia.
  ///
  /// In es, this message translates to:
  /// **'Número de referencia'**
  String get referencia;

  /// No description provided for @foto.
  ///
  /// In es, this message translates to:
  /// **'Foto'**
  String get foto;

  /// No description provided for @fotoLista.
  ///
  /// In es, this message translates to:
  /// **'Foto lista'**
  String get fotoLista;

  /// No description provided for @faltaComprobante.
  ///
  /// In es, this message translates to:
  /// **'{metodo} pide Comprobante: escribe la referencia o toma una foto.'**
  String faltaComprobante(String metodo);

  /// No description provided for @metodosDePago.
  ///
  /// In es, this message translates to:
  /// **'Métodos de pago'**
  String get metodosDePago;

  /// No description provided for @pideComprobante.
  ///
  /// In es, this message translates to:
  /// **'Pide Comprobante'**
  String get pideComprobante;

  /// No description provided for @porMetodo.
  ///
  /// In es, this message translates to:
  /// **'{metodo}: {total} ({n, plural, =1{1 operación} other{{n} operaciones}})'**
  String porMetodo(String metodo, String total, int n);

  /// No description provided for @comprobantesPendientes.
  ///
  /// In es, this message translates to:
  /// **'Comprobante pendiente: {numeros}'**
  String comprobantesPendientes(String numeros);

  /// No description provided for @vendo.
  ///
  /// In es, this message translates to:
  /// **'Vendo'**
  String get vendo;

  /// No description provided for @por.
  ///
  /// In es, this message translates to:
  /// **'por'**
  String get por;

  /// No description provided for @aPrecio.
  ///
  /// In es, this message translates to:
  /// **'a'**
  String get aPrecio;

  /// No description provided for @elUnidad.
  ///
  /// In es, this message translates to:
  /// **'el {unidad}'**
  String elUnidad(String unidad);

  /// No description provided for @tambienVendo.
  ///
  /// In es, this message translates to:
  /// **'También lo vendo en'**
  String get tambienVendo;

  /// No description provided for @de.
  ///
  /// In es, this message translates to:
  /// **'de'**
  String get de;

  /// No description provided for @agregarPresentacion.
  ///
  /// In es, this message translates to:
  /// **'Agregar otra forma de venderlo'**
  String get agregarPresentacion;

  /// No description provided for @nombreOpcional.
  ///
  /// In es, this message translates to:
  /// **'Nombre (opcional)'**
  String get nombreOpcional;

  /// No description provided for @equivalencia.
  ///
  /// In es, this message translates to:
  /// **'Equivalencia'**
  String get equivalencia;

  /// No description provided for @precioNormalSerian.
  ///
  /// In es, this message translates to:
  /// **'Al precio normal serían {precio}'**
  String precioNormalSerian(String precio);

  /// No description provided for @loGuardoEn.
  ///
  /// In es, this message translates to:
  /// **'Lo guardo y cuento en'**
  String get loGuardoEn;

  /// No description provided for @unidadAlmacenNombre.
  ///
  /// In es, this message translates to:
  /// **'caja, bulto…'**
  String get unidadAlmacenNombre;

  /// No description provided for @codigoDeBarras.
  ///
  /// In es, this message translates to:
  /// **'Código de barras'**
  String get codigoDeBarras;

  /// No description provided for @comoLoVeElCajero.
  ///
  /// In es, this message translates to:
  /// **'Así lo verá el Cajero'**
  String get comoLoVeElCajero;

  /// No description provided for @nuevaUnidad.
  ///
  /// In es, this message translates to:
  /// **'Nueva unidad de medida'**
  String get nuevaUnidad;

  /// No description provided for @abreviatura.
  ///
  /// In es, this message translates to:
  /// **'Abreviatura (hasta 3 letras)'**
  String get abreviatura;

  /// No description provided for @plural.
  ///
  /// In es, this message translates to:
  /// **'Plural'**
  String get plural;

  /// No description provided for @aceptaDecimales.
  ///
  /// In es, this message translates to:
  /// **'Decimales que acepta'**
  String get aceptaDecimales;

  /// No description provided for @crear.
  ///
  /// In es, this message translates to:
  /// **'Crear'**
  String get crear;

  /// No description provided for @porUnidad.
  ///
  /// In es, this message translates to:
  /// **'Por {unidad}'**
  String porUnidad(String unidad);

  /// No description provided for @montoQ.
  ///
  /// In es, this message translates to:
  /// **'Monto (Q)'**
  String get montoQ;

  /// No description provided for @agregar.
  ///
  /// In es, this message translates to:
  /// **'Agregar'**
  String get agregar;

  /// No description provided for @precioAlVender.
  ///
  /// In es, this message translates to:
  /// **'Precio al vender (el Cajero escribe el precio)'**
  String get precioAlVender;

  /// No description provided for @precioSugerido.
  ///
  /// In es, this message translates to:
  /// **'Precio sugerido (opcional)'**
  String get precioSugerido;

  /// No description provided for @totalDeLaLinea.
  ///
  /// In es, this message translates to:
  /// **'Total'**
  String get totalDeLaLinea;

  /// No description provided for @notaOpcional.
  ///
  /// In es, this message translates to:
  /// **'Nota (opcional)'**
  String get notaOpcional;

  /// No description provided for @noAceptaCero.
  ///
  /// In es, this message translates to:
  /// **'Escribe un total mayor que Q0.'**
  String get noAceptaCero;

  /// No description provided for @lineas.
  ///
  /// In es, this message translates to:
  /// **'{n, plural, =1{1 línea} other{{n} líneas}}'**
  String lineas(int n);

  /// No description provided for @todas.
  ///
  /// In es, this message translates to:
  /// **'Todas'**
  String get todas;

  /// No description provided for @categorias.
  ///
  /// In es, this message translates to:
  /// **'Categorías'**
  String get categorias;

  /// No description provided for @nuevaCategoria.
  ///
  /// In es, this message translates to:
  /// **'Nueva categoría'**
  String get nuevaCategoria;

  /// No description provided for @categoria.
  ///
  /// In es, this message translates to:
  /// **'Categoría'**
  String get categoria;

  /// No description provided for @sinCategoria.
  ///
  /// In es, this message translates to:
  /// **'Sin categoría'**
  String get sinCategoria;

  /// No description provided for @disenoDeCaja.
  ///
  /// In es, this message translates to:
  /// **'Diseño de caja'**
  String get disenoDeCaja;

  /// No description provided for @disenoBotones.
  ///
  /// In es, this message translates to:
  /// **'Botones con foto'**
  String get disenoBotones;

  /// No description provided for @disenoLista.
  ///
  /// In es, this message translates to:
  /// **'Lista con buscador'**
  String get disenoLista;

  /// No description provided for @tamanoBotones.
  ///
  /// In es, this message translates to:
  /// **'Tamaño de los botones'**
  String get tamanoBotones;

  /// No description provided for @chico.
  ///
  /// In es, this message translates to:
  /// **'Chico'**
  String get chico;

  /// No description provided for @mediano.
  ///
  /// In es, this message translates to:
  /// **'Mediano'**
  String get mediano;

  /// No description provided for @grande.
  ///
  /// In es, this message translates to:
  /// **'Grande'**
  String get grande;

  /// No description provided for @mostrarExistencias.
  ///
  /// In es, this message translates to:
  /// **'Mostrar Existencias'**
  String get mostrarExistencias;

  /// No description provided for @ordenarBotones.
  ///
  /// In es, this message translates to:
  /// **'Ordenar botones (arrastra)'**
  String get ordenarBotones;

  /// No description provided for @colorDelBoton.
  ///
  /// In es, this message translates to:
  /// **'Color del botón'**
  String get colorDelBoton;

  /// No description provided for @fotoDelBoton.
  ///
  /// In es, this message translates to:
  /// **'Foto del botón'**
  String get fotoDelBoton;

  /// No description provided for @buscarOEscanear.
  ///
  /// In es, this message translates to:
  /// **'Buscar por nombre o código, o escanear'**
  String get buscarOEscanear;

  /// No description provided for @codigoNoRegistrado.
  ///
  /// In es, this message translates to:
  /// **'Código no registrado. Búscalo por nombre.'**
  String get codigoNoRegistrado;

  /// No description provided for @nuevaEntrada.
  ///
  /// In es, this message translates to:
  /// **'Nueva Entrada'**
  String get nuevaEntrada;

  /// No description provided for @entradas.
  ///
  /// In es, this message translates to:
  /// **'Entrada de mercadería'**
  String get entradas;

  /// No description provided for @deQuienViene.
  ///
  /// In es, this message translates to:
  /// **'¿De quién viene? (opcional)'**
  String get deQuienViene;

  /// No description provided for @entradaSinLineas.
  ///
  /// In es, this message translates to:
  /// **'Agrega al menos una línea con Cantidad.'**
  String get entradaSinLineas;

  /// No description provided for @equivalenciaReal.
  ///
  /// In es, this message translates to:
  /// **'{plural} reales'**
  String equivalenciaReal(String plural);

  /// No description provided for @costoPor.
  ///
  /// In es, this message translates to:
  /// **'Costo por {unidad}'**
  String costoPor(String unidad);

  /// No description provided for @subenExistencias.
  ///
  /// In es, this message translates to:
  /// **'Suben {cantidad}'**
  String subenExistencias(String cantidad);

  /// No description provided for @existenciasActuales.
  ///
  /// In es, this message translates to:
  /// **'Existencias: {cantidad}'**
  String existenciasActuales(String cantidad);

  /// No description provided for @movimientoEntrada.
  ///
  /// In es, this message translates to:
  /// **'Entrada'**
  String get movimientoEntrada;

  /// No description provided for @movimientoVenta.
  ///
  /// In es, this message translates to:
  /// **'Venta'**
  String get movimientoVenta;

  /// No description provided for @historial.
  ///
  /// In es, this message translates to:
  /// **'Historial'**
  String get historial;

  /// No description provided for @llevaExistencias.
  ///
  /// In es, this message translates to:
  /// **'Llevar Existencias (apágalo para comida preparada o servicios)'**
  String get llevaExistencias;

  /// No description provided for @quienEres.
  ///
  /// In es, this message translates to:
  /// **'¿Quién eres?'**
  String get quienEres;

  /// No description provided for @otro.
  ///
  /// In es, this message translates to:
  /// **'Otro'**
  String get otro;

  /// No description provided for @pinIncorrecto.
  ///
  /// In es, this message translates to:
  /// **'{n, plural, =1{PIN incorrecto. Te queda 1 intento.} other{PIN incorrecto. Te quedan {n} intentos.}}'**
  String pinIncorrecto(int n);

  /// No description provided for @usuarioBloqueado.
  ///
  /// In es, this message translates to:
  /// **'Demasiados intentos. Prueba de nuevo a las {hora}.'**
  String usuarioBloqueado(String hora);

  /// No description provided for @primerInicioPideInternet.
  ///
  /// In es, this message translates to:
  /// **'La primera vez que entras en esta Caja se necesita internet.'**
  String get primerInicioPideInternet;

  /// No description provided for @cambiarUsuarioDe.
  ///
  /// In es, this message translates to:
  /// **'Cambiar Usuario ({nombre})'**
  String cambiarUsuarioDe(String nombre);

  /// No description provided for @cambiarMiPin.
  ///
  /// In es, this message translates to:
  /// **'Cambiar mi PIN'**
  String get cambiarMiPin;

  /// No description provided for @pinActual.
  ///
  /// In es, this message translates to:
  /// **'PIN actual'**
  String get pinActual;

  /// No description provided for @pinNuevo.
  ///
  /// In es, this message translates to:
  /// **'PIN nuevo'**
  String get pinNuevo;

  /// No description provided for @pinCambiado.
  ///
  /// In es, this message translates to:
  /// **'PIN cambiado.'**
  String get pinCambiado;

  /// No description provided for @pinDeCuatroDigitos.
  ///
  /// In es, this message translates to:
  /// **'El PIN debe tener 4 dígitos.'**
  String get pinDeCuatroDigitos;

  /// No description provided for @usuarios.
  ///
  /// In es, this message translates to:
  /// **'Usuarios y PIN'**
  String get usuarios;

  /// No description provided for @nuevoCajero.
  ///
  /// In es, this message translates to:
  /// **'Nuevo Cajero'**
  String get nuevoCajero;

  /// No description provided for @miPin.
  ///
  /// In es, this message translates to:
  /// **'Mi PIN'**
  String get miPin;

  /// No description provided for @cajero.
  ///
  /// In es, this message translates to:
  /// **'Cajero'**
  String get cajero;

  /// No description provided for @dueno.
  ///
  /// In es, this message translates to:
  /// **'Dueño'**
  String get dueno;

  /// No description provided for @sinPin.
  ///
  /// In es, this message translates to:
  /// **'sin PIN'**
  String get sinPin;

  /// No description provided for @pin.
  ///
  /// In es, this message translates to:
  /// **'PIN'**
  String get pin;

  /// No description provided for @desactivado.
  ///
  /// In es, this message translates to:
  /// **'desactivado'**
  String get desactivado;

  /// No description provided for @desactivar.
  ///
  /// In es, this message translates to:
  /// **'Desactivar'**
  String get desactivar;

  /// No description provided for @activar.
  ///
  /// In es, this message translates to:
  /// **'Activar'**
  String get activar;

  /// No description provided for @reiniciarPin.
  ///
  /// In es, this message translates to:
  /// **'Reiniciar PIN'**
  String get reiniciarPin;

  /// No description provided for @reiniciarPinDe.
  ///
  /// In es, this message translates to:
  /// **'PIN nuevo de {nombre}'**
  String reiniciarPinDe(String nombre);

  /// No description provided for @buscarVentaPorNumero.
  ///
  /// In es, this message translates to:
  /// **'Buscar Venta por número'**
  String get buscarVentaPorNumero;

  /// No description provided for @cerrar.
  ///
  /// In es, this message translates to:
  /// **'Cerrar'**
  String get cerrar;

  /// No description provided for @buscar.
  ///
  /// In es, this message translates to:
  /// **'Buscar'**
  String get buscar;

  /// No description provided for @cambiarPrecio.
  ///
  /// In es, this message translates to:
  /// **'Cambiar precio'**
  String get cambiarPrecio;

  /// No description provided for @descuento.
  ///
  /// In es, this message translates to:
  /// **'Descuento'**
  String get descuento;

  /// No description provided for @descuentoEnQuetzales.
  ///
  /// In es, this message translates to:
  /// **'Descuento (Q)'**
  String get descuentoEnQuetzales;

  /// No description provided for @precioPorUnidadNuevo.
  ///
  /// In es, this message translates to:
  /// **'Precio nuevo por {unidad}'**
  String precioPorUnidadNuevo(String unidad);

  /// No description provided for @autorizacionDelDueno.
  ///
  /// In es, this message translates to:
  /// **'Autorización del Dueño'**
  String get autorizacionDelDueno;

  /// No description provided for @pinDelDueno.
  ///
  /// In es, this message translates to:
  /// **'PIN de un Dueño'**
  String get pinDelDueno;

  /// No description provided for @autorizar.
  ///
  /// In es, this message translates to:
  /// **'Autorizar'**
  String get autorizar;

  /// No description provided for @aceptar.
  ///
  /// In es, this message translates to:
  /// **'Aceptar'**
  String get aceptar;

  /// No description provided for @olvideContrasena.
  ///
  /// In es, this message translates to:
  /// **'¿Olvidaste tu contraseña?'**
  String get olvideContrasena;

  /// No description provided for @tengoUnEnlace.
  ///
  /// In es, this message translates to:
  /// **'Tengo un enlace o una invitación'**
  String get tengoUnEnlace;

  /// No description provided for @mandarEnlace.
  ///
  /// In es, this message translates to:
  /// **'Mandar enlace'**
  String get mandarEnlace;

  /// No description provided for @enlaceMandado.
  ///
  /// In es, this message translates to:
  /// **'Si ese correo tiene cuenta, te llegará un enlace.'**
  String get enlaceMandado;

  /// No description provided for @pegaElEnlace.
  ///
  /// In es, this message translates to:
  /// **'Pega el enlace'**
  String get pegaElEnlace;

  /// No description provided for @contrasenaNueva.
  ///
  /// In es, this message translates to:
  /// **'Contraseña (8 o más caracteres)'**
  String get contrasenaNueva;

  /// No description provided for @contrasenaCambiada.
  ///
  /// In es, this message translates to:
  /// **'Contraseña cambiada. Ya puedes entrar.'**
  String get contrasenaCambiada;

  /// No description provided for @invitarDueno.
  ///
  /// In es, this message translates to:
  /// **'Invitar Dueño'**
  String get invitarDueno;

  /// No description provided for @correoOTelefono.
  ///
  /// In es, this message translates to:
  /// **'Correo o teléfono'**
  String get correoOTelefono;

  /// No description provided for @invitar.
  ///
  /// In es, this message translates to:
  /// **'Invitar'**
  String get invitar;

  /// No description provided for @invitacionMandada.
  ///
  /// In es, this message translates to:
  /// **'Le mandamos la invitación por correo.'**
  String get invitacionMandada;

  /// No description provided for @duenoTitular.
  ///
  /// In es, this message translates to:
  /// **'Dueño titular'**
  String get duenoTitular;

  /// No description provided for @invitacionTexto.
  ///
  /// In es, this message translates to:
  /// **'Te invito a administrar el Negocio conmigo. Abre este enlace en la app del POS: {enlace}'**
  String invitacionTexto(String enlace);

  /// No description provided for @altaRapida.
  ///
  /// In es, this message translates to:
  /// **'Alta rápida'**
  String get altaRapida;

  /// No description provided for @porCompletar.
  ///
  /// In es, this message translates to:
  /// **'Por completar'**
  String get porCompletar;

  /// No description provided for @nadaPorCompletar.
  ///
  /// In es, this message translates to:
  /// **'No hay nada por completar.'**
  String get nadaPorCompletar;

  /// No description provided for @sinCosto.
  ///
  /// In es, this message translates to:
  /// **'sin Costo'**
  String get sinCosto;

  /// No description provided for @sinExistencias.
  ///
  /// In es, this message translates to:
  /// **'sin Existencias'**
  String get sinExistencias;

  /// No description provided for @altaRapidaAlVender.
  ///
  /// In es, this message translates to:
  /// **'Alta rápida al vender'**
  String get altaRapidaAlVender;

  /// No description provided for @altaRapidaAlVenderExplicacion.
  ///
  /// In es, this message translates to:
  /// **'El Cajero puede dar de alta un código desconocido con tu Autorización.'**
  String get altaRapidaAlVenderExplicacion;

  /// No description provided for @aQuienSeLeVende.
  ///
  /// In es, this message translates to:
  /// **'¿A quién se le vende?'**
  String get aQuienSeLeVende;

  /// No description provided for @buscarCliente.
  ///
  /// In es, this message translates to:
  /// **'Buscar Cliente por nombre o teléfono'**
  String get buscarCliente;

  /// No description provided for @nuevoCliente.
  ///
  /// In es, this message translates to:
  /// **'Nuevo Cliente'**
  String get nuevoCliente;

  /// No description provided for @nitOCui.
  ///
  /// In es, this message translates to:
  /// **'NIT o CUI'**
  String get nitOCui;

  /// No description provided for @nitOCuiOpcional.
  ///
  /// In es, this message translates to:
  /// **'NIT o CUI (opcional)'**
  String get nitOCuiOpcional;

  /// No description provided for @avisoNitOCui.
  ///
  /// In es, this message translates to:
  /// **'Desde Q2,500 hace falta NIT o CUI.'**
  String get avisoNitOCui;

  /// No description provided for @telefonoRepetido.
  ///
  /// In es, this message translates to:
  /// **'Ya existe un Cliente con este teléfono: {nombre}. ¿Es el mismo?'**
  String telefonoRepetido(String nombre);

  /// No description provided for @siEsElMismo.
  ///
  /// In es, this message translates to:
  /// **'Sí, es el mismo'**
  String get siEsElMismo;

  /// No description provided for @noEsOtro.
  ///
  /// In es, this message translates to:
  /// **'No, es otro'**
  String get noEsOtro;

  /// No description provided for @usar.
  ///
  /// In es, this message translates to:
  /// **'Usar'**
  String get usar;

  /// No description provided for @telefono.
  ///
  /// In es, this message translates to:
  /// **'Teléfono'**
  String get telefono;

  /// No description provided for @consumidorFinal.
  ///
  /// In es, this message translates to:
  /// **'Consumidor Final'**
  String get consumidorFinal;

  /// No description provided for @clientes.
  ///
  /// In es, this message translates to:
  /// **'Clientes'**
  String get clientes;

  /// No description provided for @puedeFiar.
  ///
  /// In es, this message translates to:
  /// **'Puede fiar'**
  String get puedeFiar;

  /// No description provided for @saldoNuevo.
  ///
  /// In es, this message translates to:
  /// **'SALDO NUEVO'**
  String get saldoNuevo;

  /// No description provided for @saldoAl.
  ///
  /// In es, this message translates to:
  /// **'Saldo{cuando}: {monto}'**
  String saldoAl(String cuando, String monto);

  /// No description provided for @saldoAFavorAl.
  ///
  /// In es, this message translates to:
  /// **'Saldo a favor{cuando}: {monto}'**
  String saldoAFavorAl(String cuando, String monto);

  /// No description provided for @fiadoSinCliente.
  ///
  /// In es, this message translates to:
  /// **'Para fiar, elige un Cliente con \"Puede fiar\".'**
  String get fiadoSinCliente;

  /// No description provided for @limiteExcedido.
  ///
  /// In es, this message translates to:
  /// **'Pasa del Límite de Fiado. Se puede fiar hasta {monto}; el resto, con otro método o con Autorización del Dueño.'**
  String limiteExcedido(String monto);

  /// No description provided for @avisoSobreLimite.
  ///
  /// In es, this message translates to:
  /// **'Esta Venta pasa {monto} del Límite de Fiado del Cliente.'**
  String avisoSobreLimite(String monto);

  /// No description provided for @autorizarSobreLimite.
  ///
  /// In es, this message translates to:
  /// **'Autorizar sobre el límite'**
  String get autorizarSobreLimite;

  /// No description provided for @pasarLimite.
  ///
  /// In es, this message translates to:
  /// **'pasar el Límite de Fiado'**
  String get pasarLimite;

  /// No description provided for @activarFiado.
  ///
  /// In es, this message translates to:
  /// **'Activar fiado'**
  String get activarFiado;

  /// No description provided for @activarFiadoAccion.
  ///
  /// In es, this message translates to:
  /// **'activar el Fiado de este Cliente'**
  String get activarFiadoAccion;

  /// No description provided for @clienteSinFiado.
  ///
  /// In es, this message translates to:
  /// **'Este Cliente no tiene \"Puede fiar\". El Dueño lo puede activar ahora con su PIN.'**
  String get clienteSinFiado;

  /// No description provided for @limiteFiado.
  ///
  /// In es, this message translates to:
  /// **'Límite de Fiado'**
  String get limiteFiado;

  /// No description provided for @sinLimite.
  ///
  /// In es, this message translates to:
  /// **'Sin límite'**
  String get sinLimite;

  /// No description provided for @limiteFiadoBloquea.
  ///
  /// In es, this message translates to:
  /// **'Bloquear al pasar el Límite de Fiado'**
  String get limiteFiadoBloquea;

  /// No description provided for @limiteFiadoBloqueaDetalle.
  ///
  /// In es, this message translates to:
  /// **'Si está apagado, solo avisa. Sin conexión siempre solo avisa.'**
  String get limiteFiadoBloqueaDetalle;

  /// No description provided for @abono.
  ///
  /// In es, this message translates to:
  /// **'Abono'**
  String get abono;

  /// No description provided for @abonar.
  ///
  /// In es, this message translates to:
  /// **'Abonar'**
  String get abonar;

  /// No description provided for @abonoNumero.
  ///
  /// In es, this message translates to:
  /// **'Abono {numero}'**
  String abonoNumero(String numero);

  /// No description provided for @ticketDeAbono.
  ///
  /// In es, this message translates to:
  /// **'TICKET DE ABONO'**
  String get ticketDeAbono;

  /// No description provided for @saldoAnterior.
  ///
  /// In es, this message translates to:
  /// **'Saldo anterior'**
  String get saldoAnterior;

  /// No description provided for @abonoMayorQueSaldo.
  ///
  /// In es, this message translates to:
  /// **'El Abono no puede ser mayor que el Saldo ({saldo}).'**
  String abonoMayorQueSaldo(String saldo);

  /// No description provided for @elegirCliente.
  ///
  /// In es, this message translates to:
  /// **'Elegir Cliente'**
  String get elegirCliente;

  /// No description provided for @metodo.
  ///
  /// In es, this message translates to:
  /// **'Método'**
  String get metodo;

  /// No description provided for @abonosDeFiado.
  ///
  /// In es, this message translates to:
  /// **'Abonos de Fiado'**
  String get abonosDeFiado;

  /// No description provided for @vendidoAlFiado.
  ///
  /// In es, this message translates to:
  /// **'Vendido al Fiado: {monto}'**
  String vendidoAlFiado(String monto);

  /// No description provided for @saldoAFavor.
  ///
  /// In es, this message translates to:
  /// **'Saldo a favor'**
  String get saldoAFavor;

  /// No description provided for @estadoDeCuentaDe.
  ///
  /// In es, this message translates to:
  /// **'Estado de cuenta de {cliente}'**
  String estadoDeCuentaDe(String cliente);

  /// No description provided for @tipoDeMovimientoDeCuenta.
  ///
  /// In es, this message translates to:
  /// **'{tipo, select, fiado{Fiado} abono{Abono} anulacion{Anulación} devolucion{Devolución} other{Movimiento}}'**
  String tipoDeMovimientoDeCuenta(String tipo);

  /// No description provided for @saldoMayusculas.
  ///
  /// In es, this message translates to:
  /// **'SALDO'**
  String get saldoMayusculas;

  /// No description provided for @fiados.
  ///
  /// In es, this message translates to:
  /// **'Fiados'**
  String get fiados;

  /// No description provided for @sinFiados.
  ///
  /// In es, this message translates to:
  /// **'Nadie debe nada.'**
  String get sinFiados;

  /// No description provided for @diasDesdeUltimoAbono.
  ///
  /// In es, this message translates to:
  /// **'{dias, plural, =0{Abonó hoy} =1{Último Abono hace 1 día} other{Último Abono hace {dias} días}}'**
  String diasDesdeUltimoAbono(int dias);

  /// No description provided for @nuncaHaAbonado.
  ///
  /// In es, this message translates to:
  /// **'Nunca ha abonado'**
  String get nuncaHaAbonado;

  /// No description provided for @pasoSuLimite.
  ///
  /// In es, this message translates to:
  /// **'Pasó su Límite'**
  String get pasoSuLimite;

  /// No description provided for @enviarEstadoDeCuenta.
  ///
  /// In es, this message translates to:
  /// **'Enviar estado de cuenta'**
  String get enviarEstadoDeCuenta;

  /// No description provided for @quitarCliente.
  ///
  /// In es, this message translates to:
  /// **'Quitar Cliente'**
  String get quitarCliente;

  /// No description provided for @quitarClienteConfirmar.
  ///
  /// In es, this message translates to:
  /// **'¿Quitar a {cliente}? Se conserva su historial.'**
  String quitarClienteConfirmar(String cliente);

  /// No description provided for @saldoDespues.
  ///
  /// In es, this message translates to:
  /// **'Saldo {monto}'**
  String saldoDespues(String monto);

  /// No description provided for @anularVenta.
  ///
  /// In es, this message translates to:
  /// **'Anular Venta'**
  String get anularVenta;

  /// No description provided for @anularPideConexion.
  ///
  /// In es, this message translates to:
  /// **'Para anular hace falta conexión.'**
  String get anularPideConexion;

  /// No description provided for @ventaSinSubir.
  ///
  /// In es, this message translates to:
  /// **'La Venta todavía no ha subido al servidor. Intenta cuando haya conexión.'**
  String get ventaSinSubir;

  /// No description provided for @anularTodoRegresa.
  ///
  /// In es, this message translates to:
  /// **'Se anula la Venta entera y todo regresa a Existencias.'**
  String get anularTodoRegresa;

  /// No description provided for @numeroOCliente.
  ///
  /// In es, this message translates to:
  /// **'C1-0001 o nombre del Cliente'**
  String get numeroOCliente;

  /// No description provided for @sinResultados.
  ///
  /// In es, this message translates to:
  /// **'Sin resultados.'**
  String get sinResultados;

  /// No description provided for @devolucion.
  ///
  /// In es, this message translates to:
  /// **'Devolución'**
  String get devolucion;

  /// No description provided for @devolver.
  ///
  /// In es, this message translates to:
  /// **'Devolver'**
  String get devolver;

  /// No description provided for @devoluciones.
  ///
  /// In es, this message translates to:
  /// **'Devoluciones'**
  String get devoluciones;

  /// No description provided for @devolucionDe.
  ///
  /// In es, this message translates to:
  /// **'Devolución de {numero}'**
  String devolucionDe(String numero);

  /// No description provided for @ticketDeDevolucion.
  ///
  /// In es, this message translates to:
  /// **'TICKET DE DEVOLUCIÓN'**
  String get ticketDeDevolucion;

  /// No description provided for @totalDevueltoMayusculas.
  ///
  /// In es, this message translates to:
  /// **'DEVUELTO'**
  String get totalDevueltoMayusculas;

  /// No description provided for @abonadoAlSaldo.
  ///
  /// In es, this message translates to:
  /// **'Rebajado del Saldo'**
  String get abonadoAlSaldo;

  /// No description provided for @devolverPideConexion.
  ///
  /// In es, this message translates to:
  /// **'Para devolver hace falta conexión.'**
  String get devolverPideConexion;

  /// No description provided for @devolucionTardia.
  ///
  /// In es, this message translates to:
  /// **'Esta Venta tiene más días de los acostumbrados para una Devolución.'**
  String get devolucionTardia;

  /// No description provided for @cantidadInvalida.
  ///
  /// In es, this message translates to:
  /// **'Revisa la Cantidad.'**
  String get cantidadInvalida;

  /// No description provided for @eligeQueDevolver.
  ///
  /// In es, this message translates to:
  /// **'Escribe la Cantidad que se devuelve de al menos una línea.'**
  String get eligeQueDevolver;

  /// No description provided for @cantidadADevolver.
  ///
  /// In es, this message translates to:
  /// **'Devuelve'**
  String get cantidadADevolver;

  /// No description provided for @elDineroSalePor.
  ///
  /// In es, this message translates to:
  /// **'El dinero sale por'**
  String get elDineroSalePor;

  /// No description provided for @regresaAExistencias.
  ///
  /// In es, this message translates to:
  /// **'A Existencias'**
  String get regresaAExistencias;

  /// No description provided for @merma.
  ///
  /// In es, this message translates to:
  /// **'Merma'**
  String get merma;

  /// No description provided for @vencido.
  ///
  /// In es, this message translates to:
  /// **'Vencido'**
  String get vencido;

  /// No description provided for @dano.
  ///
  /// In es, this message translates to:
  /// **'Daño'**
  String get dano;

  /// No description provided for @devolucionFiadaPrimero.
  ///
  /// In es, this message translates to:
  /// **'Esta Venta tuvo Fiado: lo devuelto baja primero el Saldo del Cliente.'**
  String get devolucionFiadaPrimero;

  /// No description provided for @sobranteComoSaldoAFavor.
  ///
  /// In es, this message translates to:
  /// **'Lo que sobra queda como Saldo a favor'**
  String get sobranteComoSaldoAFavor;

  /// No description provided for @ajuste.
  ///
  /// In es, this message translates to:
  /// **'Ajuste'**
  String get ajuste;

  /// No description provided for @minimo.
  ///
  /// In es, this message translates to:
  /// **'Mínimo'**
  String get minimo;

  /// No description provided for @sinMinimo.
  ///
  /// In es, this message translates to:
  /// **'Sin Mínimo'**
  String get sinMinimo;

  /// No description provided for @minimoDe.
  ///
  /// In es, this message translates to:
  /// **'Mínimo: {minimo}'**
  String minimoDe(String minimo);

  /// No description provided for @existenciasBajas.
  ///
  /// In es, this message translates to:
  /// **'Existencias bajas'**
  String get existenciasBajas;

  /// No description provided for @sinExistenciasBajas.
  ///
  /// In es, this message translates to:
  /// **'Ningún Producto está en o bajo su Mínimo.'**
  String get sinExistenciasBajas;

  /// No description provided for @tipoDeMovimientoDeInventario.
  ///
  /// In es, this message translates to:
  /// **'{tipo, select, entrada{Entrada} venta{Venta} ajuste{Ajuste} anulacion{Anulación} devolucion{Devolución} conteo{Conteo} other{Movimiento}}'**
  String tipoDeMovimientoDeInventario(String tipo);

  /// No description provided for @motivoDeAjuste.
  ///
  /// In es, this message translates to:
  /// **'{motivo, select, conteo{Conteo físico} merma{Merma o vencido} dano{Daño} robo{Robo o faltante} consumo{Consumo propio} devolucionProveedor{Devolución a proveedor} other{Otro}}'**
  String motivoDeAjuste(String motivo);

  /// No description provided for @cuantoHay.
  ///
  /// In es, this message translates to:
  /// **'Cuánto hay'**
  String get cuantoHay;

  /// No description provided for @cuantoSale.
  ///
  /// In es, this message translates to:
  /// **'Cuánto sale'**
  String get cuantoSale;

  /// No description provided for @cuantoCambia.
  ///
  /// In es, this message translates to:
  /// **'Cuánto cambia (+ entra, − sale)'**
  String get cuantoCambia;

  /// No description provided for @nota.
  ///
  /// In es, this message translates to:
  /// **'Nota'**
  String get nota;

  /// No description provided for @entradasRegistradas.
  ///
  /// In es, this message translates to:
  /// **'Entradas registradas'**
  String get entradasRegistradas;

  /// No description provided for @anularEntrada.
  ///
  /// In es, this message translates to:
  /// **'Anular Entrada'**
  String get anularEntrada;

  /// No description provided for @anularEntradaConfirmar.
  ///
  /// In es, this message translates to:
  /// **'Se restan sus Existencias. El Costo no se recalcula hacia atrás. ¿Anular la Entrada?'**
  String get anularEntradaConfirmar;

  /// No description provided for @lineasN.
  ///
  /// In es, this message translates to:
  /// **'{n, plural, =1{1 línea} other{{n} líneas}}'**
  String lineasN(int n);

  /// No description provided for @completarCosto.
  ///
  /// In es, this message translates to:
  /// **'Completar costo'**
  String get completarCosto;

  /// No description provided for @escribeAlgunCosto.
  ///
  /// In es, this message translates to:
  /// **'Escribe el Costo de al menos una línea.'**
  String get escribeAlgunCosto;

  /// No description provided for @margenNuevo.
  ///
  /// In es, this message translates to:
  /// **'Margen nuevo'**
  String get margenNuevo;

  /// No description provided for @margenBaja.
  ///
  /// In es, this message translates to:
  /// **'El margen baja'**
  String get margenBaja;

  /// No description provided for @editarPrecio.
  ///
  /// In es, this message translates to:
  /// **'Editar precio'**
  String get editarPrecio;

  /// No description provided for @precioGuardado.
  ///
  /// In es, this message translates to:
  /// **'Precio guardado.'**
  String get precioGuardado;

  /// No description provided for @costo.
  ///
  /// In es, this message translates to:
  /// **'Costo'**
  String get costo;

  /// No description provided for @conteos.
  ///
  /// In es, this message translates to:
  /// **'Conteos'**
  String get conteos;

  /// No description provided for @conteo.
  ///
  /// In es, this message translates to:
  /// **'Conteo'**
  String get conteo;

  /// No description provided for @nuevoConteo.
  ///
  /// In es, this message translates to:
  /// **'Nuevo conteo'**
  String get nuevoConteo;

  /// No description provided for @sinConteosAbiertos.
  ///
  /// In es, this message translates to:
  /// **'No hay Conteos abiertos.'**
  String get sinConteosAbiertos;

  /// No description provided for @conteoAvance.
  ///
  /// In es, this message translates to:
  /// **'{contados} de {total} contados'**
  String conteoAvance(int contados, int total);

  /// No description provided for @contarTodos.
  ///
  /// In es, this message translates to:
  /// **'Todos los Productos'**
  String get contarTodos;

  /// No description provided for @escaneaOEscribe.
  ///
  /// In es, this message translates to:
  /// **'Escanea o escribe el código'**
  String get escaneaOEscribe;

  /// No description provided for @contarEscaneados.
  ///
  /// In es, this message translates to:
  /// **'Contar {n}'**
  String contarEscaneados(int n);

  /// No description provided for @aplicarTodo.
  ///
  /// In es, this message translates to:
  /// **'Aplicar todo'**
  String get aplicarTodo;

  /// No description provided for @aplicar.
  ///
  /// In es, this message translates to:
  /// **'Aplicar'**
  String get aplicar;

  /// No description provided for @mandarARevisar.
  ///
  /// In es, this message translates to:
  /// **'Mandar a revisar'**
  String get mandarARevisar;

  /// No description provided for @contadoCantidad.
  ///
  /// In es, this message translates to:
  /// **'Contado: {cantidad}'**
  String contadoCantidad(String cantidad);

  /// No description provided for @sinContar.
  ///
  /// In es, this message translates to:
  /// **'Sin contar'**
  String get sinContar;

  /// No description provided for @diferenciaCantidad.
  ///
  /// In es, this message translates to:
  /// **'Diferencia: {cantidad}'**
  String diferenciaCantidad(String cantidad);

  /// No description provided for @enRevision.
  ///
  /// In es, this message translates to:
  /// **'En revisión'**
  String get enRevision;

  /// No description provided for @aplicada.
  ///
  /// In es, this message translates to:
  /// **'Aplicada'**
  String get aplicada;

  /// No description provided for @programar.
  ///
  /// In es, this message translates to:
  /// **'Programar'**
  String get programar;

  /// No description provided for @cadaCuanto.
  ///
  /// In es, this message translates to:
  /// **'¿Cada cuánto?'**
  String get cadaCuanto;

  /// No description provided for @frecuenciaDeConteo.
  ///
  /// In es, this message translates to:
  /// **'{frecuencia, select, una{Una vez} semanal{Cada semana} mensual{Cada mes} other{—}}'**
  String frecuenciaDeConteo(String frecuencia);

  /// No description provided for @conteoProgramado.
  ///
  /// In es, this message translates to:
  /// **'Conteo programado.'**
  String get conteoProgramado;

  /// No description provided for @conteoAtrasado.
  ///
  /// In es, this message translates to:
  /// **'Conteo atrasado'**
  String get conteoAtrasado;

  /// No description provided for @conteoParaHoy.
  ///
  /// In es, this message translates to:
  /// **'Toca un Conteo de inventario'**
  String get conteoParaHoy;

  /// No description provided for @empezar.
  ///
  /// In es, this message translates to:
  /// **'Empezar'**
  String get empezar;

  /// No description provided for @corteDeCajaDe.
  ///
  /// In es, this message translates to:
  /// **'Corte de caja {fecha}'**
  String corteDeCajaDe(String fecha);

  /// No description provided for @corteDeCajaMayusculas.
  ///
  /// In es, this message translates to:
  /// **'CORTE DE CAJA'**
  String get corteDeCajaMayusculas;

  /// No description provided for @apertura.
  ///
  /// In es, this message translates to:
  /// **'Apertura'**
  String get apertura;

  /// No description provided for @cierre.
  ///
  /// In es, this message translates to:
  /// **'Cierre'**
  String get cierre;

  /// No description provided for @rangoDeTickets.
  ///
  /// In es, this message translates to:
  /// **'Tickets {primero} a {ultimo}'**
  String rangoDeTickets(String primero, String ultimo);

  /// No description provided for @fondoInicialCorto.
  ///
  /// In es, this message translates to:
  /// **'Fondo inicial'**
  String get fondoInicialCorto;

  /// No description provided for @ventasPorMetodo.
  ///
  /// In es, this message translates to:
  /// **'Ventas'**
  String get ventasPorMetodo;

  /// No description provided for @vendidoAlFiadoCorto.
  ///
  /// In es, this message translates to:
  /// **'Vendido al Fiado'**
  String get vendidoAlFiadoCorto;

  /// No description provided for @entradasDeEfectivo.
  ///
  /// In es, this message translates to:
  /// **'Entradas de efectivo'**
  String get entradasDeEfectivo;

  /// No description provided for @salidasDeEfectivo.
  ///
  /// In es, this message translates to:
  /// **'Salidas de efectivo'**
  String get salidasDeEfectivo;

  /// No description provided for @anuladasN.
  ///
  /// In es, this message translates to:
  /// **'{n, plural, =1{1 anulada} other{{n} anuladas}}'**
  String anuladasN(int n);

  /// No description provided for @esperado.
  ///
  /// In es, this message translates to:
  /// **'Esperado'**
  String get esperado;

  /// No description provided for @contado.
  ///
  /// In es, this message translates to:
  /// **'Contado'**
  String get contado;

  /// No description provided for @diferencia.
  ///
  /// In es, this message translates to:
  /// **'Diferencia'**
  String get diferencia;

  /// No description provided for @seQueda.
  ///
  /// In es, this message translates to:
  /// **'Se queda'**
  String get seQueda;

  /// No description provided for @porCajero.
  ///
  /// In es, this message translates to:
  /// **'Por Cajero'**
  String get porCajero;

  /// No description provided for @turnoDesdeAyer.
  ///
  /// In es, this message translates to:
  /// **'Turno abierto desde ayer. ¿Hacer el corte?'**
  String get turnoDesdeAyer;

  /// No description provided for @hacerCorte.
  ///
  /// In es, this message translates to:
  /// **'Hacer el corte'**
  String get hacerCorte;

  /// No description provided for @notaDelCorte.
  ///
  /// In es, this message translates to:
  /// **'Nota del corte'**
  String get notaDelCorte;

  /// No description provided for @agregarNota.
  ///
  /// In es, this message translates to:
  /// **'Agregar nota'**
  String get agregarNota;

  /// No description provided for @seguirVendiendo.
  ///
  /// In es, this message translates to:
  /// **'Seguir vendiendo'**
  String get seguirVendiendo;

  /// No description provided for @guiaDeInicio.
  ///
  /// In es, this message translates to:
  /// **'Guía de inicio'**
  String get guiaDeInicio;

  /// No description provided for @guiaNegocioTitulo.
  ///
  /// In es, this message translates to:
  /// **'Tu Negocio'**
  String get guiaNegocioTitulo;

  /// No description provided for @nombreDelNegocio.
  ///
  /// In es, this message translates to:
  /// **'Nombre del Negocio'**
  String get nombreDelNegocio;

  /// No description provided for @siguiente.
  ///
  /// In es, this message translates to:
  /// **'Siguiente'**
  String get siguiente;

  /// No description provided for @avisoFelTitulo.
  ///
  /// In es, this message translates to:
  /// **'Antes de empezar'**
  String get avisoFelTitulo;

  /// No description provided for @avisoFelTexto.
  ///
  /// In es, this message translates to:
  /// **'Este sistema no emite facturas. Los Tickets no son documentos tributarios: las facturas (FEL) las sigues haciendo en tu certificador o en la Agencia Virtual de la SAT.'**
  String get avisoFelTexto;

  /// No description provided for @avisoFelEntendido.
  ///
  /// In es, this message translates to:
  /// **'Entendido'**
  String get avisoFelEntendido;

  /// No description provided for @guiaPinTitulo.
  ///
  /// In es, this message translates to:
  /// **'Tu PIN'**
  String get guiaPinTitulo;

  /// No description provided for @guiaPinTexto.
  ///
  /// In es, this message translates to:
  /// **'Con estos 4 dígitos entras a la Caja y autorizas lo que un Cajero no puede hacer solo.'**
  String get guiaPinTexto;

  /// No description provided for @guiaTurnoEnLaCaja.
  ///
  /// In es, this message translates to:
  /// **'Abre el primer Turno desde el dispositivo que registraste como Caja.'**
  String get guiaTurnoEnLaCaja;

  /// No description provided for @disenoSugerido.
  ///
  /// In es, this message translates to:
  /// **'Cómo se ven los Productos en la Caja'**
  String get disenoSugerido;

  /// No description provided for @guiaPasoDe.
  ///
  /// In es, this message translates to:
  /// **'Paso {n} de {total}'**
  String guiaPasoDe(int n, int total);

  /// No description provided for @primerosPasos.
  ///
  /// In es, this message translates to:
  /// **'Primeros pasos'**
  String get primerosPasos;

  /// No description provided for @ocultar.
  ///
  /// In es, this message translates to:
  /// **'Ocultar'**
  String get ocultar;

  /// No description provided for @pasoRegistrarCaja.
  ///
  /// In es, this message translates to:
  /// **'Registrar una Caja'**
  String get pasoRegistrarCaja;

  /// No description provided for @pasoRegistrarCajaAyuda.
  ///
  /// In es, this message translates to:
  /// **'En el celular, tablet o compu donde vas a vender, entra y regístralo como Caja.'**
  String get pasoRegistrarCajaAyuda;

  /// No description provided for @pasoProductos.
  ///
  /// In es, this message translates to:
  /// **'Agregar Productos'**
  String get pasoProductos;

  /// No description provided for @pasoNit.
  ///
  /// In es, this message translates to:
  /// **'Poner tu NIT'**
  String get pasoNit;

  /// No description provided for @pasoLogo.
  ///
  /// In es, this message translates to:
  /// **'Subir tu logo'**
  String get pasoLogo;

  /// No description provided for @pasoImpresora.
  ///
  /// In es, this message translates to:
  /// **'Conectar la impresora (tócalo cuando esté lista)'**
  String get pasoImpresora;

  /// No description provided for @pasoCajeros.
  ///
  /// In es, this message translates to:
  /// **'Agregar Cajeros'**
  String get pasoCajeros;

  /// No description provided for @guiaPendienteVender.
  ///
  /// In es, this message translates to:
  /// **'Falta terminar la Guía de inicio del Dueño para empezar a vender.'**
  String get guiaPendienteVender;

  /// No description provided for @paraFacturar.
  ///
  /// In es, this message translates to:
  /// **'Para facturar'**
  String get paraFacturar;

  /// No description provided for @nadaParaFacturar.
  ///
  /// In es, this message translates to:
  /// **'No tienes nada pendiente de facturar.'**
  String get nadaParaFacturar;

  /// No description provided for @pendientesDeFel.
  ///
  /// In es, this message translates to:
  /// **'Pendientes de FEL'**
  String get pendientesDeFel;

  /// No description provided for @pendienteAnularFel.
  ///
  /// In es, this message translates to:
  /// **'Anular la FEL en tu facturador'**
  String get pendienteAnularFel;

  /// No description provided for @pendienteNotaCredito.
  ///
  /// In es, this message translates to:
  /// **'Emitir nota de crédito en tu facturador'**
  String get pendienteNotaCredito;

  /// No description provided for @pendienteCorregirFacturaDiaria.
  ///
  /// In es, this message translates to:
  /// **'Corregir la Factura diaria de ese día'**
  String get pendienteCorregirFacturaDiaria;

  /// No description provided for @avisoVentaFacturada.
  ///
  /// In es, this message translates to:
  /// **'Esta Venta ya estaba facturada: {que}. Queda en \"Para facturar\".'**
  String avisoVentaFacturada(String que);

  /// No description provided for @numeroFelOpcional.
  ///
  /// In es, this message translates to:
  /// **'Número de FEL (opcional)'**
  String get numeroFelOpcional;

  /// No description provided for @marcarFacturada.
  ///
  /// In es, this message translates to:
  /// **'Facturada'**
  String get marcarFacturada;

  /// No description provided for @iva.
  ///
  /// In es, this message translates to:
  /// **'IVA'**
  String get iva;

  /// No description provided for @fel.
  ///
  /// In es, this message translates to:
  /// **'FEL'**
  String get fel;

  /// No description provided for @hecho.
  ///
  /// In es, this message translates to:
  /// **'Hecho'**
  String get hecho;

  /// No description provided for @ventaNumero.
  ///
  /// In es, this message translates to:
  /// **'Venta {numero}'**
  String ventaNumero(String numero);

  /// No description provided for @diasPendiente.
  ///
  /// In es, this message translates to:
  /// **'{dias} de {plazo} días'**
  String diasPendiente(int dias, int plazo);

  /// No description provided for @facturaDiaria.
  ///
  /// In es, this message translates to:
  /// **'Factura diaria: {total} ({cantidad} Ventas menores de Q50)'**
  String facturaDiaria(String total, int cantidad);

  /// No description provided for @facturaDiariaDel.
  ///
  /// In es, this message translates to:
  /// **'Factura diaria del {fecha}'**
  String facturaDiariaDel(String fecha);

  /// No description provided for @reportes.
  ///
  /// In es, this message translates to:
  /// **'Reportes'**
  String get reportes;

  /// No description provided for @resumenDeVentas.
  ///
  /// In es, this message translates to:
  /// **'Resumen de ventas'**
  String get resumenDeVentas;

  /// No description provided for @periodoHoy.
  ///
  /// In es, this message translates to:
  /// **'Hoy'**
  String get periodoHoy;

  /// No description provided for @periodoAyer.
  ///
  /// In es, this message translates to:
  /// **'Ayer'**
  String get periodoAyer;

  /// No description provided for @periodoEstaSemana.
  ///
  /// In es, this message translates to:
  /// **'Esta semana'**
  String get periodoEstaSemana;

  /// No description provided for @periodoEsteMes.
  ///
  /// In es, this message translates to:
  /// **'Este mes'**
  String get periodoEsteMes;

  /// No description provided for @periodoMesPasado.
  ///
  /// In es, this message translates to:
  /// **'Mes pasado'**
  String get periodoMesPasado;

  /// No description provided for @periodoRango.
  ///
  /// In es, this message translates to:
  /// **'Rango'**
  String get periodoRango;

  /// No description provided for @todasLasCajas.
  ///
  /// In es, this message translates to:
  /// **'Todas las Cajas'**
  String get todasLasCajas;

  /// No description provided for @todosLosCajeros.
  ///
  /// In es, this message translates to:
  /// **'Todos los Cajeros'**
  String get todosLosCajeros;

  /// No description provided for @descargarExcel.
  ///
  /// In es, this message translates to:
  /// **'Excel'**
  String get descargarExcel;

  /// No description provided for @compartirWhatsApp.
  ///
  /// In es, this message translates to:
  /// **'WhatsApp'**
  String get compartirWhatsApp;

  /// No description provided for @cajaSinSincronizarDesde.
  ///
  /// In es, this message translates to:
  /// **'{caja} sin sincronizar desde {cuando}'**
  String cajaSinSincronizarDesde(String caja, String cuando);

  /// No description provided for @cajaNuncaSincronizada.
  ///
  /// In es, this message translates to:
  /// **'{caja} todavía no ha sincronizado'**
  String cajaNuncaSincronizada(String caja);

  /// No description provided for @pendientesDeSubir.
  ///
  /// In es, this message translates to:
  /// **'{n} pendientes de subir'**
  String pendientesDeSubir(int n);

  /// No description provided for @ventasNetas.
  ///
  /// In es, this message translates to:
  /// **'Ventas netas'**
  String get ventasNetas;

  /// No description provided for @numeroDeVentas.
  ///
  /// In es, this message translates to:
  /// **'Número de Ventas'**
  String get numeroDeVentas;

  /// No description provided for @cobradoDeFiados.
  ///
  /// In es, this message translates to:
  /// **'Cobrado de Fiados'**
  String get cobradoDeFiados;

  /// No description provided for @masVendidos.
  ///
  /// In es, this message translates to:
  /// **'Más vendidos'**
  String get masVendidos;

  /// No description provided for @ganancia.
  ///
  /// In es, this message translates to:
  /// **'Ganancia'**
  String get ganancia;

  /// No description provided for @porMonto.
  ///
  /// In es, this message translates to:
  /// **'Por monto'**
  String get porMonto;

  /// No description provided for @porGanancia.
  ///
  /// In es, this message translates to:
  /// **'Por Ganancia'**
  String get porGanancia;

  /// No description provided for @ventasConCosto.
  ///
  /// In es, this message translates to:
  /// **'Ventas con Costo'**
  String get ventasConCosto;

  /// No description provided for @lineasSinCosto.
  ///
  /// In es, this message translates to:
  /// **'Líneas sin Costo'**
  String get lineasSinCosto;

  /// No description provided for @margenPorcentaje.
  ///
  /// In es, this message translates to:
  /// **'Margen {p}%'**
  String margenPorcentaje(String p);

  /// No description provided for @ventasSinComprobante.
  ///
  /// In es, this message translates to:
  /// **'Ventas sin comprobante'**
  String get ventasSinComprobante;

  /// No description provided for @comprobantePendiente.
  ///
  /// In es, this message translates to:
  /// **'Comprobante pendiente'**
  String get comprobantePendiente;

  /// No description provided for @fotoNoDisponible.
  ///
  /// In es, this message translates to:
  /// **'No se pudo mostrar la foto'**
  String get fotoNoDisponible;

  /// No description provided for @cortesDeCaja.
  ///
  /// In es, this message translates to:
  /// **'Cortes de caja'**
  String get cortesDeCaja;

  /// No description provided for @anulacionesYDevoluciones.
  ///
  /// In es, this message translates to:
  /// **'Anulaciones y Devoluciones'**
  String get anulacionesYDevoluciones;

  /// No description provided for @masReportes.
  ///
  /// In es, this message translates to:
  /// **'Más'**
  String get masReportes;

  /// No description provided for @notaAlCorte.
  ///
  /// In es, this message translates to:
  /// **'Nota al corte'**
  String get notaAlCorte;

  /// No description provided for @faltantes.
  ///
  /// In es, this message translates to:
  /// **'Faltantes'**
  String get faltantes;

  /// No description provided for @sobrantes.
  ///
  /// In es, this message translates to:
  /// **'Sobrantes'**
  String get sobrantes;

  /// No description provided for @anulacion.
  ///
  /// In es, this message translates to:
  /// **'Anulación'**
  String get anulacion;

  /// No description provided for @pidioYAutorizo.
  ///
  /// In es, this message translates to:
  /// **'pidió {pidio}, autorizó {autorizo}'**
  String pidioYAutorizo(String pidio, String autorizo);

  /// No description provided for @resumenDiario.
  ///
  /// In es, this message translates to:
  /// **'Resumen diario'**
  String get resumenDiario;

  /// No description provided for @recibirResumenDiario.
  ///
  /// In es, this message translates to:
  /// **'Recibir el Resumen diario'**
  String get recibirResumenDiario;

  /// No description provided for @resumenDiarioAyuda.
  ///
  /// In es, this message translates to:
  /// **'Una notificación al final del día en los dispositivos donde entras como Dueño.'**
  String get resumenDiarioAyuda;

  /// No description provided for @horaDelResumen.
  ///
  /// In es, this message translates to:
  /// **'Hora'**
  String get horaDelResumen;

  /// No description provided for @resumenDeHoy.
  ///
  /// In es, this message translates to:
  /// **'Hoy, hasta ahora'**
  String get resumenDeHoy;

  /// No description provided for @diferenciaDeCortes.
  ///
  /// In es, this message translates to:
  /// **'Diferencia de cortes'**
  String get diferenciaDeCortes;

  /// No description provided for @turnosAbiertos.
  ///
  /// In es, this message translates to:
  /// **'Turnos abiertos'**
  String get turnosAbiertos;

  /// No description provided for @dispositivos.
  ///
  /// In es, this message translates to:
  /// **'Dispositivos'**
  String get dispositivos;

  /// No description provided for @darDeBaja.
  ///
  /// In es, this message translates to:
  /// **'Dar de baja'**
  String get darDeBaja;

  /// No description provided for @darDeBajaPregunta.
  ///
  /// In es, this message translates to:
  /// **'¿Dar de baja {nombre}? Cuando se conecte subirá lo pendiente y borrará sus datos.'**
  String darDeBajaPregunta(String nombre);

  /// No description provided for @reemplazarCaja.
  ///
  /// In es, this message translates to:
  /// **'Reemplazar Caja'**
  String get reemplazarCaja;

  /// No description provided for @reemplazarEnEste.
  ///
  /// In es, this message translates to:
  /// **'Reemplazar en este dispositivo'**
  String get reemplazarEnEste;

  /// No description provided for @reemplazarCajaPregunta.
  ///
  /// In es, this message translates to:
  /// **'Este dispositivo será {nombre}, con su Diseño de caja y una serie nueva. La anterior queda dada de baja.'**
  String reemplazarCajaPregunta(String nombre);

  /// No description provided for @corteForzado.
  ///
  /// In es, this message translates to:
  /// **'Corte forzado'**
  String get corteForzado;

  /// No description provided for @corteForzadoAyuda.
  ///
  /// In es, this message translates to:
  /// **'Cuenta el efectivo que quedó en la gaveta. El esperado sale de las Ventas que subieron.'**
  String get corteForzadoAyuda;

  /// No description provided for @loQueQuedoEnLaGaveta.
  ///
  /// In es, this message translates to:
  /// **'Lo que quedó en la gaveta'**
  String get loQueQuedoEnLaGaveta;

  /// No description provided for @esteDispositivoCorto.
  ///
  /// In es, this message translates to:
  /// **'este'**
  String get esteDispositivoCorto;

  /// No description provided for @nuncaSincronizado.
  ///
  /// In es, this message translates to:
  /// **'Nunca ha sincronizado'**
  String get nuncaSincronizado;

  /// No description provided for @sincronizadoEl.
  ///
  /// In es, this message translates to:
  /// **'Sincronizó {cuando}'**
  String sincronizadoEl(String cuando);

  /// No description provided for @ultimoTicket.
  ///
  /// In es, this message translates to:
  /// **'Último Ticket {ticket}'**
  String ultimoTicket(String ticket);

  /// No description provided for @dadoDeBaja.
  ///
  /// In es, this message translates to:
  /// **'Dado de baja'**
  String get dadoDeBaja;

  /// No description provided for @turnoAbiertoDesde.
  ///
  /// In es, this message translates to:
  /// **'Turno abierto desde {cuando}'**
  String turnoAbiertoDesde(String cuando);

  /// No description provided for @importarCatalogo.
  ///
  /// In es, this message translates to:
  /// **'Importar catálogo'**
  String get importarCatalogo;

  /// No description provided for @exportarCatalogo.
  ///
  /// In es, this message translates to:
  /// **'Exportar catálogo'**
  String get exportarCatalogo;

  /// No description provided for @importarAyuda.
  ///
  /// In es, this message translates to:
  /// **'Una fila por forma de venta. La fila sin \"Forma de venta\" es la Unidad base; las demás del mismo Producto son sus Presentaciones.'**
  String get importarAyuda;

  /// No description provided for @descargarPlantilla.
  ///
  /// In es, this message translates to:
  /// **'Plantilla'**
  String get descargarPlantilla;

  /// No description provided for @elegirArchivo.
  ///
  /// In es, this message translates to:
  /// **'Elegir .xlsx o .csv'**
  String get elegirArchivo;

  /// No description provided for @elegir.
  ///
  /// In es, this message translates to:
  /// **'Elegir'**
  String get elegir;

  /// No description provided for @vistaPreviaResumen.
  ///
  /// In es, this message translates to:
  /// **'{nuevos} nuevos · {yaExisten} ya existen · {errores} filas con error'**
  String vistaPreviaResumen(int nuevos, int yaExisten, int errores);

  /// No description provided for @unidadDesconocida.
  ///
  /// In es, this message translates to:
  /// **'¿Qué unidad es \"{palabra}\"?'**
  String unidadDesconocida(String palabra);

  /// No description provided for @crearUnidadPropia.
  ///
  /// In es, this message translates to:
  /// **'Crear como Unidad propia'**
  String get crearUnidadPropia;

  /// No description provided for @actualizarLosQueYaExisten.
  ///
  /// In es, this message translates to:
  /// **'Actualizar los que ya existen'**
  String get actualizarLosQueYaExisten;

  /// No description provided for @actualizarAyuda.
  ///
  /// In es, this message translates to:
  /// **'Se cambian sus precios y formas de venta; sus Existencias no cambian.'**
  String get actualizarAyuda;

  /// No description provided for @saltarAyuda.
  ///
  /// In es, this message translates to:
  /// **'Se dejan como están.'**
  String get saltarAyuda;

  /// No description provided for @filasConError.
  ///
  /// In es, this message translates to:
  /// **'{n} filas con error no se importan'**
  String filasConError(int n);

  /// No description provided for @importarBuenas.
  ///
  /// In es, this message translates to:
  /// **'Importar {n} Productos'**
  String importarBuenas(int n);

  /// No description provided for @resultadoImportacion.
  ///
  /// In es, this message translates to:
  /// **'{creados} creados, {actualizados} actualizados, {iguales} sin cambios, {errores} con error'**
  String resultadoImportacion(
    int creados,
    int actualizados,
    int iguales,
    int errores,
  );

  /// No description provided for @exportarTodo.
  ///
  /// In es, this message translates to:
  /// **'Exportar toda la información'**
  String get exportarTodo;

  /// No description provided for @exportarTodoAyuda.
  ///
  /// In es, this message translates to:
  /// **'Un Excel con una hoja por tema, para tu propio respaldo.'**
  String get exportarTodoAyuda;

  /// No description provided for @pagoEnGracia.
  ///
  /// In es, this message translates to:
  /// **'El pago del Negocio venció. En {dias} días pasa a Solo consulta: se podrá ver y exportar, pero no vender.'**
  String pagoEnGracia(int dias);

  /// No description provided for @pagoSoloConsulta.
  ///
  /// In es, this message translates to:
  /// **'El Negocio está en Solo consulta porque venció el pago: se puede ver y exportar, pero no vender ni abrir Turno. Al pagar vuelve todo.'**
  String get pagoSoloConsulta;

  /// No description provided for @soloConsultaNoVende.
  ///
  /// In es, this message translates to:
  /// **'El Negocio está en Solo consulta: no se puede vender ni abrir Turno hasta que se pague.'**
  String get soloConsultaNoVende;
}

class _TextosDelegate extends LocalizationsDelegate<Textos> {
  const _TextosDelegate();

  @override
  Future<Textos> load(Locale locale) {
    return SynchronousFuture<Textos>(lookupTextos(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['es'].contains(locale.languageCode);

  @override
  bool shouldReload(_TextosDelegate old) => false;
}

Textos lookupTextos(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'es':
      return TextosEs();
  }

  throw FlutterError(
    'Textos.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
