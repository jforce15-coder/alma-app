// El puente entre Health y el motor del cuerpo. No sabe nada de nadie: pide la cabecera ya revisada y las piezas, se las da al
// motor (CuerpoAlma.abre) y le pasa los gestos y el pulso. Contrato del motor:
//   CuerpoAlma.abre({lienzo, cabecera, piezas: {nombre: ArrayBuffer}, quieto, alPintar}) → {pulso(lpm|null), respira(rpm|null),
//   gira(radianes que se suman), acerca(factor), pausa(sí), quieto(sí), suelta()}, y si
//   quiere encuadra([arriba, derecha, abajo, izquierda]): las orillas que la portada ya ocupa, en puntos.
'use strict';
(function () {
  const base = 'alma-cuerpo://figura/', di = m => window.webkit.messageHandlers.cuerpo.postMessage(m);
  let cuerpo = null, estado = { quieto: true, pausa: false, pulso: null, respira: null, aire: [0, 0, 0, 0] };
  const pide = async u => { const r = await fetch(base + u); if (!r.ok) throw new Error('falta'); return r; };
  function aplica() {
    if (!cuerpo) return;
    if (cuerpo.encuadra) cuerpo.encuadra(estado.aire);
    cuerpo.quieto(!!estado.quieto); cuerpo.pulso(estado.pulso); cuerpo.respira(estado.respira); cuerpo.pausa(!!estado.pausa);
  }
  window.visor = {
    pon(e) { estado = Object.assign(estado, e); aplica(); },
    suelta() { const c = cuerpo; cuerpo = null; if (c) c.suelta(); }
  };
  async function abre() {
    const cabecera = await (await pide('figura.json')).json(), piezas = {};
    await Promise.all(cabecera.piezas.map(async p => { piezas[p.nombre] = await (await pide('pieza/' + p.nombre)).arrayBuffer(); }));
    let dicho = false;
    cuerpo = await CuerpoAlma.abre({ lienzo: document.getElementById('lienzo'), cabecera, piezas, quieto: !!estado.quieto,
      alPintar() { if (!dicho) { dicho = true; di('pinto'); } } });
    aplica();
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
