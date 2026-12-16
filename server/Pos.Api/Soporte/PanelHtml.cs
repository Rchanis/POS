namespace Pos.Api.Soporte;

/// <summary>La página del panel interno. No guarda la clave: la pide y la manda en cada llamada.</summary>
internal static class PanelHtml
{
    public const string Contenido = """
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>POS · Panel de soporte</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 2rem; max-width: 960px; color: #1d1d1f; }
  h1 { font-size: 1.4rem; } h2 { font-size: 1.1rem; margin-top: 2rem; }
  input, select, button { font: inherit; padding: .35rem .5rem; margin: .15rem 0; }
  table { border-collapse: collapse; width: 100%; } td, th { border-bottom: 1px solid #ddd; padding: .4rem; text-align: left; }
  .error { color: #b00020; } .ok { color: #1b6e2b; }
  fieldset { border: 1px solid #ddd; margin-top: 1rem; }
</style>
</head>
<body>
<h1>Panel de soporte</h1>
<label>Clave de soporte <input id="clave" type="password" autocomplete="off"></label>
<button onclick="cargar()">Entrar</button>
<p id="mensaje"></p>

<h2>Negocios</h2>
<table><thead><tr><th>Negocio</th><th>Plan</th><th>Pagado hasta</th><th>Dueño titular</th><th>Teléfono</th><th>Id</th></tr></thead>
<tbody id="negocios"></tbody></table>

<fieldset><legend>Crear Negocio</legend>
  <input id="n-nombre" placeholder="Nombre del Negocio">
  <input id="n-dueno" placeholder="Nombre del Dueño">
  <input id="n-correo" placeholder="Correo del Dueño">
  <input id="n-telefono" placeholder="Teléfono">
  <input id="n-plan" placeholder="Plan">
  <input id="n-dpi" placeholder="DPI del titular">
  <button onclick="crear()">Crear y mandar enlace</button>
</fieldset>

<fieldset><legend>Marcar pago</legend>
  <input id="p-id" placeholder="Id del Negocio"> <input id="p-hasta" type="date"> <input id="p-monto" placeholder="Monto">
  <button onclick="pagar()">Marcar pagado</button>
</fieldset>

<fieldset><legend>Cambiar Dueño titular</legend>
  <input id="t-id" placeholder="Id del Negocio"> <input id="t-usuario" placeholder="Id del Dueño">
  <button onclick="titular()">Cambiar</button>
</fieldset>

<fieldset><legend>Recuperar cuenta (verifica DPI y NIT)</legend>
  <input id="r-id" placeholder="Id del Negocio"> <input id="r-dpi" placeholder="DPI"> <input id="r-nit" placeholder="NIT">
  <input id="r-correo" placeholder="Correo nuevo">
  <button onclick="recuperar()">Recuperar</button>
</fieldset>

<script>
const $ = id => document.getElementById(id);
async function llamar(metodo, ruta, cuerpo) {
  const r = await fetch(ruta, { method: metodo, headers: { 'Content-Type': 'application/json', 'X-Clave-Soporte': $('clave').value },
    body: cuerpo === undefined ? undefined : JSON.stringify(cuerpo) });
  if (!r.ok) { const e = await r.json().catch(() => ({})); throw new Error(e.mensaje || ('Error ' + r.status)); }
  return r.status === 204 ? null : r.json();
}
function avisar(texto, ok) { $('mensaje').textContent = texto; $('mensaje').className = ok ? 'ok' : 'error'; }
async function intentar(accion, exito) { try { await accion(); avisar(exito, true); await cargar(true); } catch (e) { avisar(e.message, false); } }
async function cargar(callado) {
  try {
    const negocios = await llamar('GET', '/soporte/negocios');
    $('negocios').replaceChildren(...negocios.map(n => {
      const fila = document.createElement('tr');
      for (const v of [n.nombre, n.plan, n.pagadoHasta, (n.titularNombre || '') + ' ' + (n.titularCorreo || ''), n.telefonoDueno, n.id]) {
        const celda = document.createElement('td'); celda.textContent = v ?? ''; fila.appendChild(celda);
      }
      return fila;
    }));
    if (!callado) avisar('Listo.', true);
  } catch (e) { avisar(e.message, false); }
}
const crear = () => intentar(() => llamar('POST', '/soporte/negocios', { nombre: $('n-nombre').value, duenoNombre: $('n-dueno').value,
  correo: $('n-correo').value, telefono: $('n-telefono').value, plan: $('n-plan').value, dpi: $('n-dpi').value }), 'Negocio creado; el Dueño recibió su enlace.');
const pagar = () => intentar(() => llamar('POST', `/soporte/negocios/${$('p-id').value}/pagos`,
  { pagadoHasta: $('p-hasta').value, monto: $('p-monto').value ? Number($('p-monto').value) : null }), 'Pago marcado.');
const titular = () => intentar(() => llamar('PUT', `/soporte/negocios/${$('t-id').value}/titular`, { usuarioId: $('t-usuario').value }), 'Titular cambiado.');
const recuperar = () => intentar(() => llamar('POST', `/soporte/negocios/${$('r-id').value}/recuperar`,
  { dpi: $('r-dpi').value, nit: $('r-nit').value, correoNuevo: $('r-correo').value }), 'Cuenta recuperada; el enlace va al correo nuevo.');
</script>
</body>
</html>
""";
}
