// La ola de partículas del Moment (Juan, 16-dic-2026: mezcla de A y H; «las partículas lo más pequeño que podamos… muchísimas
// partículas… el efecto ola»). Es la misma cuenta de MomentoEfectosReglas.Ola.particula, hecha por cada píxel en la tarjeta
// gráfica: así caben decenas de miles de partículas a 60 cuadros. Los números llegan de MomentoEfectosReglas.Ola.tokens
// (una sola fuente); los números chicos de forma (el vaivén de la orilla, el tamaño de la partícula) son copia exacta de
// los de Ola.particula y Ola.lado: si cambian allá, cambian aquí.
//   · La capa es el último cuadro de la cámara (aspect fill, del tamaño de la imagen). Cada partícula toma el color del
//     centro de su celda; donde nada se mueve la salida es transparente y se ve la imagen en vivo; donde una partícula se
//     levantó queda un hueco oscuro.
//   · Para saber qué partícula cae en un píxel: se estima el movimiento ahí, se vuelve a la celda de origen y se miran sus
//     8 vecinas (con su azar propio, cada una se mueve distinto).
#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

struct OlaEstado {
    float2 d;
    float suelta;
    float alza;
    float oro;
};

static float suave(float a, float b, float x) {
    if (b <= a) { return x >= b ? 1.0f : 0.0f; }
    float u = clamp((x - a) / (b - a), 0.0f, 1.0f);
    return u * u * (3.0f - 2.0f * u);
}

// El azar de cada celda: igual que MomentoEfectosReglas.Ola.azar (xorshift de 32 bits).
static float3 azar(int q, int f) {
    uint x = (uint(q) * 73856093u) ^ (uint(f) * 19349663u) ^ 0x9E3779B9u;
    float3 r;
    x ^= x << 13; x ^= x >> 17; x ^= x << 5; r.x = float(x) / 4294967296.0f;
    x ^= x << 13; x ^= x >> 17; x ^= x << 5; r.y = float(x) / 4294967296.0f;
    x ^= x << 13; x ^= x >> 17; x ^= x << 5; r.z = float(x) / 4294967296.0f;
    return r;
}

// a: cruza, periodo, caida, rompe · b: empuje, orilla, golpe, cruza del mágico · k: oro, empuje y periodo del mágico.
static OlaEstado particula(int q, int f, float c, float2 caja, float t, float va, float m, float4 a, float4 b, float4 k) {
    OlaEstado e;
    e.d = float2(0.0f);
    e.suelta = 0.0f; e.alza = 0.0f; e.oro = 0.0f;
    float3 h = azar(q, f);
    float jit = 0.75f + 0.5f * h.x, giro = (h.y - 0.5f) * 0.7f, fase = h.z * 6.2831853f;
    float2 p = (float2(float(q), float(f)) + 0.5f) * c;
    float w = caja.x, alto = caja.y, golpe = b.z;
    // La ola: nace abajo al centro y cruza la imagen.
    float2 o = float2(w * 0.5f, alto);
    float lejos = length(float2(w * 0.5f, alto)), v = lejos / a.x;
    float2 rv = p - o;
    float r = max(1e-6f, length(rv));
    float tau = t - golpe - r / v;
    if (tau > -0.04f) {
        float env = tau > 0.0f ? exp(-tau / a.z) : 0.0f;
        float amp = c * b.x * (0.6f + 0.4f * (1.0f - r / lejos)) * jit * va;
        float desp = amp * env * sin(6.2831853f / a.y * max(0.0f, tau));
        float an = atan2(rv.y, rv.x) + giro;
        e.d += float2(cos(an), sin(an)) * desp;
        e.alza = max(e.alza, env * suave(0.0f, 0.06f, tau) * va);
        e.suelta = max(e.suelta, suave(-0.03f, 0.04f, tau) * exp(-max(0.0f, tau) / a.w) * va);
    }
    // La orilla suelta mientras se graba, respirando despacio.
    float borde = min(min(p.x, w - p.x), min(p.y, alto - p.y)) / c;
    float bo = suave(golpe + 0.6f, golpe + 1.2f, t) * va * b.y * exp(-max(0.0f, borde) / 1.4f);
    if (bo > e.suelta) {
        e.suelta = bo;
        float ss = sin(t * 1.3f + fase) * c * 0.35f * bo;
        e.d += float2(cos(fase), sin(fase)) * ss;
    }
    // El Momento mágico: desde el centro se doran y se levantan.
    if (m >= 0.0f) {
        float2 cc = float2(w * 0.5f, alto * 0.5f);
        float dc = max(1e-6f, length(cc));
        float2 mv = p - cc;
        float rm = max(1e-6f, length(mv));
        float tm = m - rm / (dc / b.w);
        if (tm > -0.03f) {
            float gm = suave(-0.02f, 0.05f, tm) * exp(-max(0.0f, tm) / k.x) * va;
            e.oro = gm;
            e.suelta = max(e.suelta, gm * 0.75f);
            float em = exp(-max(0.0f, tm) / 0.4f);
            float dm = c * k.y * em * sin(6.2831853f / k.z * max(0.0f, tm)) * jit * va;
            float am = atan2(mv.y, mv.x) + giro * 0.6f;
            e.d += float2(cos(am), sin(am)) * dm;
            e.alza = max(e.alza, em * suave(0.0f, 0.05f, tm) * va);
        }
    }
    return e;
}

[[ stitchable ]] half4 olaParticulas(float2 pos, SwiftUI::Layer capa, float2 caja, float t, float va, float m, float c,
                                     float4 a, float4 b, float4 k) {
    int cols = int(caja.x / c), filas = int(caja.y / c);
    if (cols < 1 || filas < 1) { return half4(0.0f); }
    int2 aqui = clamp(int2(floor(pos / c)), int2(0), int2(cols - 1, filas - 1));
    OlaEstado propia = particula(aqui.x, aqui.y, c, caja, t, va, m, a, b, k);
    // Donde nada se mueve: transparente (se ve la imagen en vivo).
    if (propia.suelta < 0.01f) { return half4(0.0f); }
    // De dónde viene lo que cae aquí: la celda de origen y sus vecinas.
    int2 origen = clamp(int2(floor((pos - propia.d) / c)), int2(0), int2(cols - 1, filas - 1));
    float mejor = -1.0f;
    int2 elegida = int2(-1);
    OlaEstado ee = propia;
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            int2 q = origen + int2(dx, dy);
            if (q.x < 0 || q.y < 0 || q.x >= cols || q.y >= filas) { continue; }
            OlaEstado e = particula(q.x, q.y, c, caja, t, va, m, a, b, k);
            if (e.suelta < 0.02f) { continue; }
            float lado = c * (1.02f - 0.34f * min(1.0f, e.suelta * 1.4f) + 0.3f * e.alza);
            float2 centro = (float2(q) + 0.5f) * c + e.d;
            float2 dd = abs(pos - centro);
            if (dd.x <= lado * 0.5f && dd.y <= lado * 0.5f && e.alza > mejor) {
                mejor = e.alza; elegida = q; ee = e;
            }
        }
    }
    if (elegida.x < 0) {
        // El hueco que deja la partícula que se levantó: la imagen queda oscura.
        float hueco = min(0.85f, propia.suelta * 0.75f * (1.0f - 0.6f * propia.oro));
        return half4(0.0f, 0.0f, 0.0f, half(hueco));
    }
    // La partícula con el color del centro de su celda.
    half4 col = capa.sample((float2(elegida) + 0.5f) * c);
    float3 rgb = float3(col.rgb) / max(0.001f, float(col.a));
    if (ee.oro > 0.01f) {
        float lum = dot(rgb, float3(0.3f, 0.59f, 0.11f));
        float3 oro = mix(float3(92.0f, 54.0f, 10.0f) / 255.0f, float3(255.0f, 233.0f, 168.0f) / 255.0f, min(1.0f, lum * 1.15f + 0.08f));
        rgb = mix(rgb, oro, min(0.9f, ee.oro));
    }
    rgb += (1.0f - rgb) * ee.alza * 0.1f;
    float alfa = min(1.0f, ee.suelta * 1.6f);
    return half4(half3(rgb * alfa), half(alfa));
}
