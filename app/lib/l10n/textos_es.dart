// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'textos.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class TextosEs extends Textos {
  TextosEs([String locale = 'es']) : super(locale);

  @override
  String get nombreApp => 'POS';

  @override
  String get entrarTitulo => 'Entrar a tu Negocio';

  @override
  String get correo => 'Correo';

  @override
  String get contrasena => 'Contraseña';

  @override
  String get entrar => 'Entrar';

  @override
  String get salir => 'Salir';

  @override
  String get faltaCorreoOContrasena => 'Escribe tu correo y tu contraseña.';

  @override
  String get credencialesInvalidas =>
      'El correo o la contraseña no son correctos.';

  @override
  String get necesitaInternet =>
      'Esto necesita internet. Revisa tu conexión e intenta de nuevo.';

  @override
  String errorInesperado(String mensaje) {
    return 'Algo salió mal: $mensaje';
  }

  @override
  String hola(String nombre) {
    return 'Hola, $nombre';
  }

  @override
  String get productos => 'Productos';

  @override
  String get nuevoProducto => 'Nuevo Producto';

  @override
  String get editarProducto => 'Editar Producto';

  @override
  String get nombre => 'Nombre';

  @override
  String get unidadBase => 'Unidad base';

  @override
  String get precio => 'Precio';

  @override
  String get guardar => 'Guardar';

  @override
  String get cancelar => 'Cancelar';

  @override
  String get faltaNombre => 'Escribe el nombre.';

  @override
  String get faltaUnidadBase => 'Elige la Unidad base.';

  @override
  String get faltaPrecio => 'Escribe el precio.';

  @override
  String get precioInvalido => 'Escribe un precio válido, como 12.50.';

  @override
  String get sinProductos => 'Todavía no tienes Productos.';

  @override
  String get reintentar => 'Reintentar';

  @override
  String precioPorUnidad(String precio, String unidad) {
    return '$precio / $unidad';
  }

  @override
  String get registrarDispositivoTitulo => '¿Cómo vas a usar este dispositivo?';

  @override
  String get registrarComoCaja => 'Como Caja (aquí se vende)';

  @override
  String get registrarSoloAdministrar => 'Solo administrar';

  @override
  String get vender => 'Vender';

  @override
  String get renombrarCaja => 'Cambiar el nombre de la Caja';

  @override
  String get nombreDeLaCaja => 'Nombre de la Caja';

  @override
  String get buscarProducto => 'Buscar Producto';

  @override
  String get sinConexionAviso =>
      'Sin conexión. Sigues vendiendo con lo último que bajó.';

  @override
  String esteDispositivo(String nombre) {
    return 'Este dispositivo: $nombre';
  }

  @override
  String get fondoInicialTitulo => 'Abrir Turno';

  @override
  String get fondoInicialPregunta =>
      '¿Con cuánto efectivo empiezas? (puede ser Q0)';

  @override
  String get fondoInicial => 'Fondo inicial';

  @override
  String get abrirTurno => 'Abrir Turno';

  @override
  String get ventaEnCurso => 'Venta en curso';

  @override
  String get ventaVacia => 'Toca un Producto para agregarlo.';

  @override
  String get total => 'Total';

  @override
  String get cobrar => 'Cobrar';

  @override
  String get cobrarEnEfectivo => 'Cobrar en efectivo';

  @override
  String get recibido => 'Recibido';

  @override
  String get vuelto => 'Vuelto';

  @override
  String vueltoMonto(String monto) {
    return 'Vuelto: $monto';
  }

  @override
  String faltaMonto(String monto) {
    return 'Falta $monto';
  }

  @override
  String get vaciar => 'Vaciar';

  @override
  String get quitar => 'Quitar';

  @override
  String get cantidad => 'Cantidad';

  @override
  String get cantidadNoPermitida =>
      'Esa Cantidad no es válida para esta unidad.';

  @override
  String ventaCobrada(String numero) {
    return 'Venta $numero cobrada';
  }

  @override
  String get listo => 'Listo';

  @override
  String get ventas => 'Ventas';

  @override
  String get sinVentas => 'Todavía no han subido Ventas.';

  @override
  String get anulada => 'Anulada';

  @override
  String ventasPendientes(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Tienes $n Ventas pendientes de subir. Busca conexión.',
      one: 'Tienes 1 Venta pendiente de subir. Busca conexión.',
    );
    return '$_temp0';
  }

  @override
  String get entradaDeEfectivo => 'Entrada de efectivo';

  @override
  String get salidaDeEfectivo => 'Salida de efectivo';

  @override
  String get monto => 'Monto';

  @override
  String get motivo => 'Motivo';

  @override
  String get faltaMotivo => 'Escribe el motivo.';

  @override
  String get corteDeCaja => 'Corte de caja';

  @override
  String get corteInstrucciones =>
      'Cuenta todo el efectivo de la gaveta y escribe el total.';

  @override
  String get efectivoContado => 'Efectivo contado';

  @override
  String get seQuedaEnCaja => 'Se queda en la Caja (para el siguiente Turno)';

  @override
  String get guardarCorte => 'Guardar corte';

  @override
  String get cuadra => 'Cuadra';

  @override
  String faltante(String monto) {
    return 'Faltante $monto';
  }

  @override
  String sobrante(String monto) {
    return 'Sobrante $monto';
  }

  @override
  String get sinTurno => 'No hay Turno abierto.';

  @override
  String get movimientoGuardado => 'Guardado';

  @override
  String get montoInvalido => 'Revisa el monto.';

  @override
  String ticketNumero(String numero) {
    return 'Ticket $numero';
  }

  @override
  String nitNumero(String nit) {
    return 'NIT $nit';
  }

  @override
  String get totalMayusculas => 'TOTAL';

  @override
  String get gravable => 'Gravable';

  @override
  String get ivaIncluido => 'IVA incluido';

  @override
  String get anuladaMayusculas => 'ANULADA';

  @override
  String get noEsFactura => 'Este documento no es una factura';

  @override
  String get compartirPdf => 'PDF';

  @override
  String get compartirWhatsapp => 'WhatsApp';

  @override
  String get ventasDelTurno => 'Ventas del Turno';

  @override
  String get sinVentasEnTurno => 'Todavía no hay Ventas en este Turno.';

  @override
  String get datosFiscales => 'Datos fiscales';

  @override
  String get nit => 'NIT';

  @override
  String get razonSocial => 'Razón social';

  @override
  String get nombreComercial => 'Nombre comercial';

  @override
  String get establecimiento => 'Establecimiento';

  @override
  String get direccion => 'Dirección';

  @override
  String get regimen => 'Régimen';

  @override
  String get regimenGeneral => 'General';

  @override
  String get regimenPequeno => 'Pequeño Contribuyente';

  @override
  String get fraseIsr => 'Frase de ISR';

  @override
  String get logo => 'Logo';

  @override
  String get elegirLogo => 'Elegir logo';

  @override
  String get quitarLogo => 'Quitar logo';

  @override
  String get cambiarRegimenTitulo => '¿Cambiar el Régimen?';

  @override
  String get cambiarRegimenAviso =>
      'El nuevo Régimen se aplica solo a las Ventas desde ahora. Las Ventas pasadas no cambian. Las Cajas lo usan después de sincronizar.';

  @override
  String get cambiar => 'Cambiar';

  @override
  String get guardado => 'Guardado';

  @override
  String get cobrarVenta => 'Cobrar';

  @override
  String get metodoDePago => 'Método';

  @override
  String get agregarMetodo => 'Agregar otro método';

  @override
  String get referencia => 'Número de referencia';

  @override
  String get foto => 'Foto';

  @override
  String get fotoLista => 'Foto lista';

  @override
  String faltaComprobante(String metodo) {
    return '$metodo pide Comprobante: escribe la referencia o toma una foto.';
  }

  @override
  String get metodosDePago => 'Métodos de pago';

  @override
  String get pideComprobante => 'Pide Comprobante';

  @override
  String porMetodo(String metodo, String total, int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n operaciones',
      one: '1 operación',
    );
    return '$metodo: $total ($_temp0)';
  }

  @override
  String comprobantesPendientes(String numeros) {
    return 'Comprobante pendiente: $numeros';
  }

  @override
  String get vendo => 'Vendo';

  @override
  String get por => 'por';

  @override
  String get aPrecio => 'a';

  @override
  String elUnidad(String unidad) {
    return 'el $unidad';
  }

  @override
  String get tambienVendo => 'También lo vendo en';

  @override
  String get de => 'de';

  @override
  String get agregarPresentacion => 'Agregar otra forma de venderlo';

  @override
  String get nombreOpcional => 'Nombre (opcional)';

  @override
  String get equivalencia => 'Equivalencia';

  @override
  String precioNormalSerian(String precio) {
    return 'Al precio normal serían $precio';
  }

  @override
  String get loGuardoEn => 'Lo guardo y cuento en';

  @override
  String get unidadAlmacenNombre => 'caja, bulto…';

  @override
  String get codigoDeBarras => 'Código de barras';

  @override
  String get comoLoVeElCajero => 'Así lo verá el Cajero';

  @override
  String get nuevaUnidad => 'Nueva unidad de medida';

  @override
  String get abreviatura => 'Abreviatura (hasta 3 letras)';

  @override
  String get plural => 'Plural';

  @override
  String get aceptaDecimales => 'Decimales que acepta';

  @override
  String get crear => 'Crear';

  @override
  String porUnidad(String unidad) {
    return 'Por $unidad';
  }

  @override
  String get montoQ => 'Monto (Q)';

  @override
  String get agregar => 'Agregar';

  @override
  String get precioAlVender => 'Precio al vender (el Cajero escribe el precio)';

  @override
  String get precioSugerido => 'Precio sugerido (opcional)';

  @override
  String get totalDeLaLinea => 'Total';

  @override
  String get notaOpcional => 'Nota (opcional)';

  @override
  String get noAceptaCero => 'Escribe un total mayor que Q0.';

  @override
  String lineas(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n líneas',
      one: '1 línea',
    );
    return '$_temp0';
  }

  @override
  String get todas => 'Todas';

  @override
  String get categorias => 'Categorías';

  @override
  String get nuevaCategoria => 'Nueva categoría';

  @override
  String get categoria => 'Categoría';

  @override
  String get sinCategoria => 'Sin categoría';

  @override
  String get disenoDeCaja => 'Diseño de caja';

  @override
  String get disenoBotones => 'Botones con foto';

  @override
  String get disenoLista => 'Lista con buscador';

  @override
  String get tamanoBotones => 'Tamaño de los botones';

  @override
  String get chico => 'Chico';

  @override
  String get mediano => 'Mediano';

  @override
  String get grande => 'Grande';

  @override
  String get mostrarExistencias => 'Mostrar Existencias';

  @override
  String get ordenarBotones => 'Ordenar botones (arrastra)';

  @override
  String get colorDelBoton => 'Color del botón';

  @override
  String get fotoDelBoton => 'Foto del botón';

  @override
  String get buscarOEscanear => 'Buscar por nombre o código, o escanear';

  @override
  String get codigoNoRegistrado => 'Código no registrado. Búscalo por nombre.';

  @override
  String get nuevaEntrada => 'Nueva Entrada';

  @override
  String get entradas => 'Entrada de mercadería';

  @override
  String get deQuienViene => '¿De quién viene? (opcional)';

  @override
  String get entradaSinLineas => 'Agrega al menos una línea con Cantidad.';

  @override
  String equivalenciaReal(String plural) {
    return '$plural reales';
  }

  @override
  String costoPor(String unidad) {
    return 'Costo por $unidad';
  }

  @override
  String subenExistencias(String cantidad) {
    return 'Suben $cantidad';
  }

  @override
  String existenciasActuales(String cantidad) {
    return 'Existencias: $cantidad';
  }

  @override
  String get movimientoEntrada => 'Entrada';

  @override
  String get movimientoVenta => 'Venta';

  @override
  String get historial => 'Historial';

  @override
  String get llevaExistencias =>
      'Llevar Existencias (apágalo para comida preparada o servicios)';

  @override
  String get quienEres => '¿Quién eres?';

  @override
  String get otro => 'Otro';

  @override
  String pinIncorrecto(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'PIN incorrecto. Te quedan $n intentos.',
      one: 'PIN incorrecto. Te queda 1 intento.',
    );
    return '$_temp0';
  }

  @override
  String usuarioBloqueado(String hora) {
    return 'Demasiados intentos. Prueba de nuevo a las $hora.';
  }

  @override
  String get primerInicioPideInternet =>
      'La primera vez que entras en esta Caja se necesita internet.';

  @override
  String cambiarUsuarioDe(String nombre) {
    return 'Cambiar Usuario ($nombre)';
  }

  @override
  String get cambiarMiPin => 'Cambiar mi PIN';

  @override
  String get pinActual => 'PIN actual';

  @override
  String get pinNuevo => 'PIN nuevo';

  @override
  String get pinCambiado => 'PIN cambiado.';

  @override
  String get pinDeCuatroDigitos => 'El PIN debe tener 4 dígitos.';

  @override
  String get usuarios => 'Usuarios y PIN';

  @override
  String get nuevoCajero => 'Nuevo Cajero';

  @override
  String get miPin => 'Mi PIN';

  @override
  String get cajero => 'Cajero';

  @override
  String get dueno => 'Dueño';

  @override
  String get sinPin => 'sin PIN';

  @override
  String get pin => 'PIN';

  @override
  String get desactivado => 'desactivado';

  @override
  String get desactivar => 'Desactivar';

  @override
  String get activar => 'Activar';

  @override
  String get reiniciarPin => 'Reiniciar PIN';

  @override
  String reiniciarPinDe(String nombre) {
    return 'PIN nuevo de $nombre';
  }

  @override
  String get buscarVentaPorNumero => 'Buscar Venta por número';

  @override
  String get cerrar => 'Cerrar';

  @override
  String get buscar => 'Buscar';

  @override
  String get cambiarPrecio => 'Cambiar precio';

  @override
  String get descuento => 'Descuento';

  @override
  String get descuentoEnQuetzales => 'Descuento (Q)';

  @override
  String precioPorUnidadNuevo(String unidad) {
    return 'Precio nuevo por $unidad';
  }

  @override
  String get autorizacionDelDueno => 'Autorización del Dueño';

  @override
  String get pinDelDueno => 'PIN de un Dueño';

  @override
  String get autorizar => 'Autorizar';

  @override
  String get aceptar => 'Aceptar';

  @override
  String get olvideContrasena => '¿Olvidaste tu contraseña?';

  @override
  String get tengoUnEnlace => 'Tengo un enlace o una invitación';

  @override
  String get mandarEnlace => 'Mandar enlace';

  @override
  String get enlaceMandado =>
      'Si ese correo tiene cuenta, te llegará un enlace.';

  @override
  String get pegaElEnlace => 'Pega el enlace';

  @override
  String get contrasenaNueva => 'Contraseña (8 o más caracteres)';

  @override
  String get contrasenaCambiada => 'Contraseña cambiada. Ya puedes entrar.';

  @override
  String get invitarDueno => 'Invitar Dueño';

  @override
  String get correoOTelefono => 'Correo o teléfono';

  @override
  String get invitar => 'Invitar';

  @override
  String get invitacionMandada => 'Le mandamos la invitación por correo.';

  @override
  String get duenoTitular => 'Dueño titular';

  @override
  String invitacionTexto(String enlace) {
    return 'Te invito a administrar el Negocio conmigo. Abre este enlace en la app del POS: $enlace';
  }

  @override
  String get altaRapida => 'Alta rápida';

  @override
  String get porCompletar => 'Por completar';

  @override
  String get nadaPorCompletar => 'No hay nada por completar.';

  @override
  String get sinCosto => 'sin Costo';

  @override
  String get sinExistencias => 'sin Existencias';

  @override
  String get altaRapidaAlVender => 'Alta rápida al vender';

  @override
  String get altaRapidaAlVenderExplicacion =>
      'El Cajero puede dar de alta un código desconocido con tu Autorización.';

  @override
  String get aQuienSeLeVende => '¿A quién se le vende?';

  @override
  String get buscarCliente => 'Buscar Cliente por nombre o teléfono';

  @override
  String get nuevoCliente => 'Nuevo Cliente';

  @override
  String get nitOCui => 'NIT o CUI';

  @override
  String get nitOCuiOpcional => 'NIT o CUI (opcional)';

  @override
  String get avisoNitOCui => 'Desde Q2,500 hace falta NIT o CUI.';

  @override
  String telefonoRepetido(String nombre) {
    return 'Ya existe un Cliente con este teléfono: $nombre. ¿Es el mismo?';
  }

  @override
  String get siEsElMismo => 'Sí, es el mismo';

  @override
  String get noEsOtro => 'No, es otro';

  @override
  String get usar => 'Usar';

  @override
  String get telefono => 'Teléfono';

  @override
  String get consumidorFinal => 'Consumidor Final';

  @override
  String get clientes => 'Clientes';

  @override
  String get puedeFiar => 'Puede fiar';

  @override
  String get saldoNuevo => 'SALDO NUEVO';

  @override
  String saldoAl(String cuando, String monto) {
    return 'Saldo$cuando: $monto';
  }

  @override
  String saldoAFavorAl(String cuando, String monto) {
    return 'Saldo a favor$cuando: $monto';
  }

  @override
  String get fiadoSinCliente =>
      'Para fiar, elige un Cliente con \"Puede fiar\".';

  @override
  String limiteExcedido(String monto) {
    return 'Pasa del Límite de Fiado. Se puede fiar hasta $monto; el resto, con otro método o con Autorización del Dueño.';
  }

  @override
  String avisoSobreLimite(String monto) {
    return 'Esta Venta pasa $monto del Límite de Fiado del Cliente.';
  }

  @override
  String get autorizarSobreLimite => 'Autorizar sobre el límite';

  @override
  String get pasarLimite => 'pasar el Límite de Fiado';

  @override
  String get activarFiado => 'Activar fiado';

  @override
  String get activarFiadoAccion => 'activar el Fiado de este Cliente';

  @override
  String get clienteSinFiado =>
      'Este Cliente no tiene \"Puede fiar\". El Dueño lo puede activar ahora con su PIN.';

  @override
  String get limiteFiado => 'Límite de Fiado';

  @override
  String get sinLimite => 'Sin límite';

  @override
  String get limiteFiadoBloquea => 'Bloquear al pasar el Límite de Fiado';

  @override
  String get limiteFiadoBloqueaDetalle =>
      'Si está apagado, solo avisa. Sin conexión siempre solo avisa.';

  @override
  String get abono => 'Abono';

  @override
  String get abonar => 'Abonar';

  @override
  String abonoNumero(String numero) {
    return 'Abono $numero';
  }

  @override
  String get ticketDeAbono => 'TICKET DE ABONO';

  @override
  String get saldoAnterior => 'Saldo anterior';

  @override
  String abonoMayorQueSaldo(String saldo) {
    return 'El Abono no puede ser mayor que el Saldo ($saldo).';
  }

  @override
  String get elegirCliente => 'Elegir Cliente';

  @override
  String get metodo => 'Método';

  @override
  String get abonosDeFiado => 'Abonos de Fiado';

  @override
  String vendidoAlFiado(String monto) {
    return 'Vendido al Fiado: $monto';
  }

  @override
  String get saldoAFavor => 'Saldo a favor';

  @override
  String estadoDeCuentaDe(String cliente) {
    return 'Estado de cuenta de $cliente';
  }

  @override
  String tipoDeMovimientoDeCuenta(String tipo) {
    String _temp0 = intl.Intl.selectLogic(tipo, {
      'fiado': 'Fiado',
      'abono': 'Abono',
      'anulacion': 'Anulación',
      'devolucion': 'Devolución',
      'other': 'Movimiento',
    });
    return '$_temp0';
  }

  @override
  String get saldoMayusculas => 'SALDO';

  @override
  String get fiados => 'Fiados';

  @override
  String get sinFiados => 'Nadie debe nada.';

  @override
  String diasDesdeUltimoAbono(int dias) {
    String _temp0 = intl.Intl.pluralLogic(
      dias,
      locale: localeName,
      other: 'Último Abono hace $dias días',
      one: 'Último Abono hace 1 día',
      zero: 'Abonó hoy',
    );
    return '$_temp0';
  }

  @override
  String get nuncaHaAbonado => 'Nunca ha abonado';

  @override
  String get pasoSuLimite => 'Pasó su Límite';

  @override
  String get enviarEstadoDeCuenta => 'Enviar estado de cuenta';

  @override
  String get quitarCliente => 'Quitar Cliente';

  @override
  String quitarClienteConfirmar(String cliente) {
    return '¿Quitar a $cliente? Se conserva su historial.';
  }

  @override
  String saldoDespues(String monto) {
    return 'Saldo $monto';
  }

  @override
  String get anularVenta => 'Anular Venta';

  @override
  String get anularPideConexion => 'Para anular hace falta conexión.';

  @override
  String get ventaSinSubir =>
      'La Venta todavía no ha subido al servidor. Intenta cuando haya conexión.';

  @override
  String get anularTodoRegresa =>
      'Se anula la Venta entera y todo regresa a Existencias.';

  @override
  String get numeroOCliente => 'C1-0001 o nombre del Cliente';

  @override
  String get sinResultados => 'Sin resultados.';

  @override
  String get devolucion => 'Devolución';

  @override
  String get devolver => 'Devolver';

  @override
  String get devoluciones => 'Devoluciones';

  @override
  String devolucionDe(String numero) {
    return 'Devolución de $numero';
  }

  @override
  String get ticketDeDevolucion => 'TICKET DE DEVOLUCIÓN';

  @override
  String get totalDevueltoMayusculas => 'DEVUELTO';

  @override
  String get abonadoAlSaldo => 'Rebajado del Saldo';

  @override
  String get devolverPideConexion => 'Para devolver hace falta conexión.';

  @override
  String get devolucionTardia =>
      'Esta Venta tiene más días de los acostumbrados para una Devolución.';

  @override
  String get cantidadInvalida => 'Revisa la Cantidad.';

  @override
  String get eligeQueDevolver =>
      'Escribe la Cantidad que se devuelve de al menos una línea.';

  @override
  String get cantidadADevolver => 'Devuelve';

  @override
  String get elDineroSalePor => 'El dinero sale por';

  @override
  String get regresaAExistencias => 'A Existencias';

  @override
  String get merma => 'Merma';

  @override
  String get vencido => 'Vencido';

  @override
  String get dano => 'Daño';

  @override
  String get devolucionFiadaPrimero =>
      'Esta Venta tuvo Fiado: lo devuelto baja primero el Saldo del Cliente.';

  @override
  String get sobranteComoSaldoAFavor => 'Lo que sobra queda como Saldo a favor';

  @override
  String get ajuste => 'Ajuste';

  @override
  String get minimo => 'Mínimo';

  @override
  String get sinMinimo => 'Sin Mínimo';

  @override
  String minimoDe(String minimo) {
    return 'Mínimo: $minimo';
  }

  @override
  String get existenciasBajas => 'Existencias bajas';

  @override
  String get sinExistenciasBajas => 'Ningún Producto está en o bajo su Mínimo.';

  @override
  String tipoDeMovimientoDeInventario(String tipo) {
    String _temp0 = intl.Intl.selectLogic(tipo, {
      'entrada': 'Entrada',
      'venta': 'Venta',
      'ajuste': 'Ajuste',
      'anulacion': 'Anulación',
      'devolucion': 'Devolución',
      'conteo': 'Conteo',
      'other': 'Movimiento',
    });
    return '$_temp0';
  }

  @override
  String motivoDeAjuste(String motivo) {
    String _temp0 = intl.Intl.selectLogic(motivo, {
      'conteo': 'Conteo físico',
      'merma': 'Merma o vencido',
      'dano': 'Daño',
      'robo': 'Robo o faltante',
      'consumo': 'Consumo propio',
      'devolucionProveedor': 'Devolución a proveedor',
      'other': 'Otro',
    });
    return '$_temp0';
  }

  @override
  String get cuantoHay => 'Cuánto hay';

  @override
  String get cuantoSale => 'Cuánto sale';

  @override
  String get cuantoCambia => 'Cuánto cambia (+ entra, − sale)';

  @override
  String get nota => 'Nota';

  @override
  String get entradasRegistradas => 'Entradas registradas';

  @override
  String get anularEntrada => 'Anular Entrada';

  @override
  String get anularEntradaConfirmar =>
      'Se restan sus Existencias. El Costo no se recalcula hacia atrás. ¿Anular la Entrada?';

  @override
  String lineasN(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n líneas',
      one: '1 línea',
    );
    return '$_temp0';
  }

  @override
  String get completarCosto => 'Completar costo';

  @override
  String get escribeAlgunCosto => 'Escribe el Costo de al menos una línea.';

  @override
  String get margenNuevo => 'Margen nuevo';

  @override
  String get margenBaja => 'El margen baja';

  @override
  String get editarPrecio => 'Editar precio';

  @override
  String get precioGuardado => 'Precio guardado.';

  @override
  String get costo => 'Costo';

  @override
  String get conteos => 'Conteos';

  @override
  String get conteo => 'Conteo';

  @override
  String get nuevoConteo => 'Nuevo conteo';

  @override
  String get sinConteosAbiertos => 'No hay Conteos abiertos.';

  @override
  String conteoAvance(int contados, int total) {
    return '$contados de $total contados';
  }

  @override
  String get contarTodos => 'Todos los Productos';

  @override
  String get escaneaOEscribe => 'Escanea o escribe el código';

  @override
  String contarEscaneados(int n) {
    return 'Contar $n';
  }

  @override
  String get aplicarTodo => 'Aplicar todo';

  @override
  String get aplicar => 'Aplicar';

  @override
  String get mandarARevisar => 'Mandar a revisar';

  @override
  String contadoCantidad(String cantidad) {
    return 'Contado: $cantidad';
  }

  @override
  String get sinContar => 'Sin contar';

  @override
  String diferenciaCantidad(String cantidad) {
    return 'Diferencia: $cantidad';
  }

  @override
  String get enRevision => 'En revisión';

  @override
  String get aplicada => 'Aplicada';

  @override
  String get programar => 'Programar';

  @override
  String get cadaCuanto => '¿Cada cuánto?';

  @override
  String frecuenciaDeConteo(String frecuencia) {
    String _temp0 = intl.Intl.selectLogic(frecuencia, {
      'una': 'Una vez',
      'semanal': 'Cada semana',
      'mensual': 'Cada mes',
      'other': '—',
    });
    return '$_temp0';
  }

  @override
  String get conteoProgramado => 'Conteo programado.';

  @override
  String get conteoAtrasado => 'Conteo atrasado';

  @override
  String get conteoParaHoy => 'Toca un Conteo de inventario';

  @override
  String get empezar => 'Empezar';

  @override
  String corteDeCajaDe(String fecha) {
    return 'Corte de caja $fecha';
  }

  @override
  String get corteDeCajaMayusculas => 'CORTE DE CAJA';

  @override
  String get apertura => 'Apertura';

  @override
  String get cierre => 'Cierre';

  @override
  String rangoDeTickets(String primero, String ultimo) {
    return 'Tickets $primero a $ultimo';
  }

  @override
  String get fondoInicialCorto => 'Fondo inicial';

  @override
  String get ventasPorMetodo => 'Ventas';

  @override
  String get vendidoAlFiadoCorto => 'Vendido al Fiado';

  @override
  String get entradasDeEfectivo => 'Entradas de efectivo';

  @override
  String get salidasDeEfectivo => 'Salidas de efectivo';

  @override
  String anuladasN(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n anuladas',
      one: '1 anulada',
    );
    return '$_temp0';
  }

  @override
  String get esperado => 'Esperado';

  @override
  String get contado => 'Contado';

  @override
  String get diferencia => 'Diferencia';

  @override
  String get seQueda => 'Se queda';

  @override
  String get porCajero => 'Por Cajero';

  @override
  String get turnoDesdeAyer => 'Turno abierto desde ayer. ¿Hacer el corte?';

  @override
  String get hacerCorte => 'Hacer el corte';

  @override
  String get notaDelCorte => 'Nota del corte';

  @override
  String get agregarNota => 'Agregar nota';

  @override
  String get seguirVendiendo => 'Seguir vendiendo';

  @override
  String get guiaDeInicio => 'Guía de inicio';

  @override
  String get guiaNegocioTitulo => 'Tu Negocio';

  @override
  String get nombreDelNegocio => 'Nombre del Negocio';

  @override
  String get siguiente => 'Siguiente';

  @override
  String get avisoFelTitulo => 'Antes de empezar';

  @override
  String get avisoFelTexto =>
      'Este sistema no emite facturas. Los Tickets no son documentos tributarios: las facturas (FEL) las sigues haciendo en tu certificador o en la Agencia Virtual de la SAT.';

  @override
  String get avisoFelEntendido => 'Entendido';

  @override
  String get guiaPinTitulo => 'Tu PIN';

  @override
  String get guiaPinTexto =>
      'Con estos 4 dígitos entras a la Caja y autorizas lo que un Cajero no puede hacer solo.';

  @override
  String get guiaTurnoEnLaCaja =>
      'Abre el primer Turno desde el dispositivo que registraste como Caja.';

  @override
  String get disenoSugerido => 'Cómo se ven los Productos en la Caja';

  @override
  String guiaPasoDe(int n, int total) {
    return 'Paso $n de $total';
  }

  @override
  String get primerosPasos => 'Primeros pasos';

  @override
  String get ocultar => 'Ocultar';

  @override
  String get pasoRegistrarCaja => 'Registrar una Caja';

  @override
  String get pasoRegistrarCajaAyuda =>
      'En el celular, tablet o compu donde vas a vender, entra y regístralo como Caja.';

  @override
  String get pasoProductos => 'Agregar Productos';

  @override
  String get pasoNit => 'Poner tu NIT';

  @override
  String get pasoLogo => 'Subir tu logo';

  @override
  String get pasoImpresora =>
      'Conectar la impresora (tócalo cuando esté lista)';

  @override
  String get pasoCajeros => 'Agregar Cajeros';

  @override
  String get guiaPendienteVender =>
      'Falta terminar la Guía de inicio del Dueño para empezar a vender.';

  @override
  String get paraFacturar => 'Para facturar';

  @override
  String get nadaParaFacturar => 'No tienes nada pendiente de facturar.';

  @override
  String get pendientesDeFel => 'Pendientes de FEL';

  @override
  String get pendienteAnularFel => 'Anular la FEL en tu facturador';

  @override
  String get pendienteNotaCredito => 'Emitir nota de crédito en tu facturador';

  @override
  String get pendienteCorregirFacturaDiaria =>
      'Corregir la Factura diaria de ese día';

  @override
  String avisoVentaFacturada(String que) {
    return 'Esta Venta ya estaba facturada: $que. Queda en \"Para facturar\".';
  }

  @override
  String get numeroFelOpcional => 'Número de FEL (opcional)';

  @override
  String get marcarFacturada => 'Facturada';

  @override
  String get iva => 'IVA';

  @override
  String get fel => 'FEL';

  @override
  String get hecho => 'Hecho';

  @override
  String ventaNumero(String numero) {
    return 'Venta $numero';
  }

  @override
  String diasPendiente(int dias, int plazo) {
    return '$dias de $plazo días';
  }

  @override
  String facturaDiaria(String total, int cantidad) {
    return 'Factura diaria: $total ($cantidad Ventas menores de Q50)';
  }

  @override
  String facturaDiariaDel(String fecha) {
    return 'Factura diaria del $fecha';
  }

  @override
  String get reportes => 'Reportes';

  @override
  String get resumenDeVentas => 'Resumen de ventas';

  @override
  String get periodoHoy => 'Hoy';

  @override
  String get periodoAyer => 'Ayer';

  @override
  String get periodoEstaSemana => 'Esta semana';

  @override
  String get periodoEsteMes => 'Este mes';

  @override
  String get periodoMesPasado => 'Mes pasado';

  @override
  String get periodoRango => 'Rango';

  @override
  String get todasLasCajas => 'Todas las Cajas';

  @override
  String get todosLosCajeros => 'Todos los Cajeros';

  @override
  String get descargarExcel => 'Excel';

  @override
  String get compartirWhatsApp => 'WhatsApp';

  @override
  String cajaSinSincronizarDesde(String caja, String cuando) {
    return '$caja sin sincronizar desde $cuando';
  }

  @override
  String cajaNuncaSincronizada(String caja) {
    return '$caja todavía no ha sincronizado';
  }

  @override
  String pendientesDeSubir(int n) {
    return '$n pendientes de subir';
  }

  @override
  String get ventasNetas => 'Ventas netas';

  @override
  String get numeroDeVentas => 'Número de Ventas';

  @override
  String get cobradoDeFiados => 'Cobrado de Fiados';

  @override
  String get masVendidos => 'Más vendidos';

  @override
  String get ganancia => 'Ganancia';

  @override
  String get porMonto => 'Por monto';

  @override
  String get porGanancia => 'Por Ganancia';

  @override
  String get ventasConCosto => 'Ventas con Costo';

  @override
  String get lineasSinCosto => 'Líneas sin Costo';

  @override
  String margenPorcentaje(String p) {
    return 'Margen $p%';
  }

  @override
  String get ventasSinComprobante => 'Ventas sin comprobante';

  @override
  String get comprobantePendiente => 'Comprobante pendiente';

  @override
  String get fotoNoDisponible => 'No se pudo mostrar la foto';

  @override
  String get cortesDeCaja => 'Cortes de caja';

  @override
  String get anulacionesYDevoluciones => 'Anulaciones y Devoluciones';

  @override
  String get masReportes => 'Más';

  @override
  String get notaAlCorte => 'Nota al corte';

  @override
  String get faltantes => 'Faltantes';

  @override
  String get sobrantes => 'Sobrantes';

  @override
  String get anulacion => 'Anulación';

  @override
  String pidioYAutorizo(String pidio, String autorizo) {
    return 'pidió $pidio, autorizó $autorizo';
  }

  @override
  String get resumenDiario => 'Resumen diario';

  @override
  String get recibirResumenDiario => 'Recibir el Resumen diario';

  @override
  String get resumenDiarioAyuda =>
      'Una notificación al final del día en los dispositivos donde entras como Dueño.';

  @override
  String get horaDelResumen => 'Hora';

  @override
  String get resumenDeHoy => 'Hoy, hasta ahora';

  @override
  String get diferenciaDeCortes => 'Diferencia de cortes';

  @override
  String get turnosAbiertos => 'Turnos abiertos';

  @override
  String get dispositivos => 'Dispositivos';

  @override
  String get darDeBaja => 'Dar de baja';

  @override
  String darDeBajaPregunta(String nombre) {
    return '¿Dar de baja $nombre? Cuando se conecte subirá lo pendiente y borrará sus datos.';
  }

  @override
  String get reemplazarCaja => 'Reemplazar Caja';

  @override
  String get reemplazarEnEste => 'Reemplazar en este dispositivo';

  @override
  String reemplazarCajaPregunta(String nombre) {
    return 'Este dispositivo será $nombre, con su Diseño de caja y una serie nueva. La anterior queda dada de baja.';
  }

  @override
  String get corteForzado => 'Corte forzado';

  @override
  String get corteForzadoAyuda =>
      'Cuenta el efectivo que quedó en la gaveta. El esperado sale de las Ventas que subieron.';

  @override
  String get loQueQuedoEnLaGaveta => 'Lo que quedó en la gaveta';

  @override
  String get esteDispositivoCorto => 'este';

  @override
  String get nuncaSincronizado => 'Nunca ha sincronizado';

  @override
  String sincronizadoEl(String cuando) {
    return 'Sincronizó $cuando';
  }

  @override
  String ultimoTicket(String ticket) {
    return 'Último Ticket $ticket';
  }

  @override
  String get dadoDeBaja => 'Dado de baja';

  @override
  String turnoAbiertoDesde(String cuando) {
    return 'Turno abierto desde $cuando';
  }

  @override
  String get importarCatalogo => 'Importar catálogo';

  @override
  String get exportarCatalogo => 'Exportar catálogo';

  @override
  String get importarAyuda =>
      'Una fila por forma de venta. La fila sin \"Forma de venta\" es la Unidad base; las demás del mismo Producto son sus Presentaciones.';

  @override
  String get descargarPlantilla => 'Plantilla';

  @override
  String get elegirArchivo => 'Elegir .xlsx o .csv';

  @override
  String get elegir => 'Elegir';

  @override
  String vistaPreviaResumen(int nuevos, int yaExisten, int errores) {
    return '$nuevos nuevos · $yaExisten ya existen · $errores filas con error';
  }

  @override
  String unidadDesconocida(String palabra) {
    return '¿Qué unidad es \"$palabra\"?';
  }

  @override
  String get crearUnidadPropia => 'Crear como Unidad propia';

  @override
  String get actualizarLosQueYaExisten => 'Actualizar los que ya existen';

  @override
  String get actualizarAyuda =>
      'Se cambian sus precios y formas de venta; sus Existencias no cambian.';

  @override
  String get saltarAyuda => 'Se dejan como están.';

  @override
  String filasConError(int n) {
    return '$n filas con error no se importan';
  }

  @override
  String importarBuenas(int n) {
    return 'Importar $n Productos';
  }

  @override
  String resultadoImportacion(
    int creados,
    int actualizados,
    int iguales,
    int errores,
  ) {
    return '$creados creados, $actualizados actualizados, $iguales sin cambios, $errores con error';
  }

  @override
  String get exportarTodo => 'Exportar toda la información';

  @override
  String get exportarTodoAyuda =>
      'Un Excel con una hoja por tema, para tu propio respaldo.';

  @override
  String pagoEnGracia(int dias) {
    return 'El pago del Negocio venció. En $dias días pasa a Solo consulta: se podrá ver y exportar, pero no vender.';
  }

  @override
  String get pagoSoloConsulta =>
      'El Negocio está en Solo consulta porque venció el pago: se puede ver y exportar, pero no vender ni abrir Turno. Al pagar vuelve todo.';

  @override
  String get soloConsultaNoVende =>
      'El Negocio está en Solo consulta: no se puede vender ni abrir Turno hasta que se pague.';
}
