# Frases grabadas de la llamada: la misma voz y más variedad

Juan, 2-dic-2026: «Las voces pregrabadas de textos como "sigo en eso, te aviso" no suenan con la misma voz y se escucha
muy extraño. Debemos igualar la voz y agregar más variedad a esos mensajes para que no sea siempre lo mismo.»

## Por qué no sonaban con la misma voz

| Frase | Quién la graba | Modelo y ajustes | La llamada |
|---|---|---|---|
| «Sigo en eso, te aviso.» (voz híbrida) | nadie: no estaba en las frases guardadas, la decía la **voz local** del teléfono | Pocket o Kokoro | voz de Alma de ElevenLabs |
| Frases de espera de la híbrida aún no guardadas | la **voz local** mientras llegaban | Pocket o Kokoro | voz de Alma de ElevenLabs |
| Saludos (s01–s50), Aviso de volver a llamar, «Sigo conectando» | Hub `apps-script/saludosgrabados.js` | `VOZ_TTS_MODELO` o `eleven_multilingual_v2`; estabilidad 0,5–0,75, estilo 0–0,4, velocidad 0,95–1,08 | agente Alma: `eleven_v3_conversational`, estabilidad 0,65, parecido 0,8, velocidad 1, `pcm_48000` |
| «Sigo en eso, ya casi.» (conferencia) | Hub `apps-script/voz.js` `vozEsperaAudio_` | `eleven_flash_v2_5`, estabilidad 0,6, velocidad 1,05 | igual que arriba |

La voz (el `voice_id`) es la misma; lo que cambia el timbre es el **modelo** (multilingual v2 y flash v2.5 contra v3) y los
ajustes. Además, `vozEsperaAudio_` solo graba en 16, 22,05, 24 y 44,1 kHz: la llamada va en 48 kHz, así que hoy la frase de
la conferencia no llega y no suena.

## Lo que ya hace la app (este cambio)

- **Voz híbrida, una sola voz**: las frases de espera solo suenan con la voz de Alma guardada; si todavía no está guardada,
  no suena otra voz (sigue el tecleo, que solo suena cuando trabaja o tarda más de 3 s; 10-dic-2026). El aviso entra en las frases guardadas (la app las pide una vez al Hub con la acción
  `vozHibrida`, como las demás).
- **Variedad**: cinco o más por intención y nunca una de las últimas cuatro (`VozFluidaReglas.elegirEspera`).
- **Sigo conectando**: la app toca variantes `conecta`, `conecta2`…`conecta9` si el Hub las manda, nunca la misma de la vez
  anterior, y avisa que las sabe tocar (`variantes: true` en `vozSaludosGrabados`).
- **Conferencia**: la app acepta varias frases (`esperas: [{ audio, hz, texto, tras }]`) y toca una distinta de la anterior;
  con un Hub de antes (`espera`, una sola) sigue igual.
- **Nivel parejo**: todo lo que suena por la salida de la voz (también «Sigo en eso, ya casi») pasa por la misma nivelación.

## Lo que falta en el Hub (no se grabó audio aquí)

1. **Grabar con el modelo y los ajustes del agente**: en `saludosgrabados.js` y `vozEsperaAudio_`, leer `conversation_config.tts`
   del agente (como `claudioTts_` en `claudiolocal.js`) y usar su modelo para TTS (`eleven_v3` en lugar de
   `eleven_v3_conversational`, que es solo del agente) con su parecido (0,8) y velocidad (1). Verificar qué estabilidad acepta
   `eleven_v3` por la API de TTS (puede aceptar solo 0, 0,5 o 1: entonces 0,5, la más cercana a 0,65). Al cambiar el modelo
   cambia la versión (`sgVersion_` ya incluye el modelo) y la app baja todo de nuevo sola: unas 56 frases cortas.
2. **48 kHz** en `VOZ_ESPERA_HZ_`.
3. **Las variantes de abajo**: con `variantes: true`, mandar también `conecta2`…`conecta5`; en `vozWebVincular`, `esperas`
   con las cinco de la conferencia.
4. Revisar con una llamada real antes de dejarlo (la regla: nada de ElevenLabs sin evidencia de una llamada real).

### Textos de las variantes

Sigo conectando (`{n}` = el nombre, como hoy):

| id | texto |
|---|---|
| conecta | Sigo conectando, {n}. Dame un segundito. (la de hoy) |
| conecta2 | Ya casi, {n}; estoy terminando de conectar. |
| conecta3 | Un momentito, {n}, que se está conectando. |
| conecta4 | Aquí voy, {n}; la conexión tarda un poquito. |
| conecta5 | Dame un segundo, {n}, ya casi te escucho. |

«Sigo en eso» en la conferencia (`esperas`, en el formato de la llamada):

| texto |
|---|
| Sigo en eso, ya casi. (la de hoy) |
| Ya casi lo tengo. |
| Dame un momento más, ya casi. |
| Sigo revisando; ya casi está. |
| Un poquito más y te digo. |

Frases de espera de la voz híbrida (la app las pide sola a `vozHibrida`; viven en `Alma/VozFluidaReglas.swift`):

- Primera: Mmm, déjame ver. · Un momento. · Dame un segundo. · A ver. · Déjame revisar. · Ahorita te digo.
- Segunda: Sigo en eso. · Ya casi. · Un momento más. · Ya casi lo tengo. · Sigo revisando.
- Aviso: Sigo en eso, te aviso. · Esto tarda un poquito; te aviso. · Sigo trabajando en eso y te cuento. · Todavía estoy en
  eso; en cuanto lo tenga, te digo. · Va tardando, pero sigo; te aviso.
