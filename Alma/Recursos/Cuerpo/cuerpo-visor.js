// El puente entre Health y el motor del cuerpo. No sabe nada de nadie: pide la cabecera ya revisada y las piezas, se las da al
// motor (CuerpoAlma.abre) y le pasa los gestos y el pulso. Contrato del motor:
//   CuerpoAlma.abre({lienzo, cabecera, piezas: {nombre: ArrayBuffer}, ropa: ['short', 'top'], quieto, alPintar}) → {ropa: lo que le puso, pulso(lpm|null), respira(rpm|null),
//   gira(radianes que se suman), acerca(factor), pausa(sí), quieto(sí), suelta()}, y si
//   quiere encuadra([arriba, derecha, abajo, izquierda]): las orillas que la portada ya ocupa, en puntos.
// La ropa es regla fija (CuerpoPropioReglas.ropa): la pide este archivo, nunca el de la figura. Si el motor no contesta que puso las dos
// prendas, el 3D no sale y se queda la foto, que ya pasó por la misma regla.
'use strict';
(function () {
  const ROPA = ['short', 'top'], vestido = c => Array.isArray(c.ropa) && ROPA.every(r => c.ropa.includes(r));
  const base = 'alma-cuerpo://figura/', di = m => window.webkit.messageHandlers.cuerpo.postMessage(m);
  let cuerpo = null, estado = { quieto: true, pausa: false, pulso: null, respira: null, aire: [0, 0, 0, 0], giro: 0 };
  const pide = async u => { const r = await fetch(base + u); if (!r.ok) throw new Error('falta'); return r; };
  function aplica() {
    if (!cuerpo) return;
    if (cuerpo.encuadra) cuerpo.encuadra(estado.aire);
    cuerpo.quieto(!!estado.quieto); cuerpo.pulso(estado.pulso); cuerpo.respira(estado.respira); cuerpo.pausa(!!estado.pausa);
    vira();
  }
  // El giro que pide la portada (Body se ve de otro lado): arranca y llega suave, sigue de donde va si cambia, y se suma a lo que la
  // persona giró con el dedo. Con «Reducir movimiento» o en pausa va de una vez: nadie lo está viendo girar.
  let giro = { x: 0, v: 0, g: 0, marco: 0, hora: 0 };
  function vira() {
    if (!Number.isFinite(estado.giro) || Math.abs(estado.giro) > 3.2) estado.giro = 0;
    if (estado.quieto || estado.pausa) { cancelAnimationFrame(giro.marco); giro.marco = 0; pon(estado.giro); giro.v = 0; giro.g = estado.giro; return; }
    if (!giro.marco && Math.abs(estado.giro - giro.x) > 0.001) { giro.hora = 0; giro.marco = requestAnimationFrame(paso); }
  }
  function pon(x) { if (cuerpo && x !== giro.x) cuerpo.gira(x - giro.x); giro.x = x; }
  function paso(t) {
    const dt = giro.hora ? Math.min(0.05, (t - giro.hora) / 1000) : 0; giro.hora = t; giro.marco = 0;
    if (!cuerpo) return;
    giro.g += (estado.giro - giro.g) * (1 - Math.exp(-6.5 * dt));
    let x = giro.x; for (let i = 0; i < 4; i++) { giro.v += (4.6 * 4.6 * (giro.g - x) - 9.2 * giro.v) * dt / 4; x += giro.v * dt / 4; }
    if (Math.abs(estado.giro - x) < 0.001 && Math.abs(giro.v) < 0.004) { pon(estado.giro); giro.v = 0; giro.g = estado.giro; return; }
    pon(x); giro.marco = requestAnimationFrame(paso);
  }
  window.visor = {
    pon(e) { estado = Object.assign(estado, e); aplica(); },
    suelta() { const c = cuerpo; cuerpo = null; cancelAnimationFrame(giro.marco); if (c) c.suelta(); }
  };
  async function abre() {
    const cabecera = await (await pide('figura.json')).json(), piezas = {};
    await Promise.all(cabecera.piezas.map(async p => { piezas[p.nombre] = await (await pide('pieza/' + p.nombre)).arrayBuffer(); }));
    let pintado = false, dicho = false;
    const avisa = () => { if (cuerpo && pintado && !dicho) { dicho = true; di('pinto'); } };
    const c = await CuerpoAlma.abre({ lienzo: document.getElementById('lienzo'), cabecera, piezas, ropa: ROPA.slice(), quieto: !!estado.quieto,
      alPintar() { pintado = true; avisa(); } });
    if (!vestido(c)) { c.suelta(); throw new Error('sin ropa'); }
    cuerpo = c; aplica(); avisa();
  }
  // Un dedo gira de lado; dos acercan. Lo de arriba y abajo no hace nada: la portada no baja.
  const dedos = new Map(); let junta = 0;
  const lejos = () => { const [a, b] = [...dedos.values()]; return Math.hypot(a.x - b.x, a.y - b.y); };
  addEventListener('pointerdown', e => { dedos.set(e.pointerId, { x: e.clientX, y: e.clientY }); if (dedos.size === 2) junta = lejos(); });
  addEventListener('pointermove', e => {
    const d = dedos.get(e.pointerId); if (!d) return;
    const dx = e.clientX - d.x; d.x = e.clientX; d.y = e.clientY;
    if (!cuerpo) return;
    if (dedos.size === 1) cuerpo.gira(dx / Math.max(innerWidth, 1) * Math.PI);
    else if (dedos.size === 2) { const l = lejos(); if (junta > 0 && l > 0) cuerpo.acerca(l / junta); junta = l; }
  });
  const fuera = e => { dedos.delete(e.pointerId); if (dedos.size === 2) junta = lejos(); };
  addEventListener('pointerup', fuera); addEventListener('pointercancel', fuera);
  abre().catch(() => di('fallo'));
})();
