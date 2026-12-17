/* Pinta SVG a PNG con Chromium (Playwright), con fondo transparente. render(lista) con { svg, out, tam }. */
const { chromium } = require('playwright');
module.exports = async function render(lista) {
  const b = await chromium.launch(); const p = await b.newPage({ deviceScaleFactor: 1 });
  for (const it of lista) {
    const t = it.tam || 1024;
    await p.setViewportSize({ width: t, height: t });
    await p.setContent(`<html><body style="margin:0;background:transparent">${it.svg.replace(/width="\d+" height="\d+" viewBox="0 0 1024 1024"/, `width="${t}" height="${t}" viewBox="0 0 1024 1024"`)}</body></html>`);
    await p.waitForTimeout(it.espera || 60);
    await p.screenshot({ path: it.out, omitBackground: true, clip: { x: 0, y: 0, width: t, height: t } });
  }
  await b.close();
};
