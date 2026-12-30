# Spec: imagen de cine en el 3D de Body y de Health
**Proyecto:** Alma App › Health › Imagen de cine. **Kit:** construir. **Decisiones del Hub que toca:** 247 (en Health el cuerpo se ve
solo como silueta), 244 (el motor propio y Unreal son de otro equipo: aquí sala limpia), 014 (ninguna revisión se afloja).

## Problema
El 3D del cuerpo se dibuja con las luces de fábrica de SceneKit: una luz pareja y, si acaso, una de lado. Sale plano, sobre un
fondo liso, y no se parece a lo que Juan pide para todo lo de Alma: que se vea cinemático, nítido, con luz y sin nada oscuro.

Juan (30-dic-2026): subir todo el dibujo a nivel de cine en tiempo real: luz de ambiente por imagen, materiales físicos con relieve
y rugosidad, sombras de contacto, profundidad con neblina, reflejos, HDR con curva de cine, brillo suave, suavizado en el tiempo,
desenfoque por movimiento, «y aplicarlo igual en todo». Después mandó un video de referencia: plantillas delante de la luz (una
ventana de cuadros, una persiana, hojas) para que las sombras sean interesantes.

## Solución
Una sola **receta de imagen**, con lo que ya trae SceneKit y nada de terceros: cada imagen (el cielo que alumbra, la plantilla de
la luz, el relieve de la pared, la sombra de contacto) se dibuja por código.

- **Una pieza de reglas** (`ImagenCineReglas`) dice qué lleva cada lugar en cada nivel, y **un montaje** (`ImagenCineMontaje`) lo
  arma en la escena. Las tres escenas usan el mismo montaje.
- **Tres niveles** según el aparato: alto, medio y bajo. Baja solo un escalón con el ahorro de batería y otro con el calor; con
  calor crítico, al más bajo. Los colores no cambian entre niveles: solo lo caro (sombra, plantilla, brillo, suavizado).
- **Reducir movimiento:** sin desenfoque por movimiento y la plantilla se queda quieta.
- **Health (Decisión 247):** el cuerpo sigue en sombra y su material no se toca. La luz principal, con su ventana de cuadros,
  alumbra solo el piso y la pared. En los cubos chicos, que van sobre la página, solo la sombra de contacto (sin HDR, por lo mismo
  que el coach).
- **Body:** el modelo con su piel, en un escenario claro, con luz de persiana suave sobre el cuerpo y su sombra en el piso.
- **La figura del coach:** va sobre la cámara o sobre la página, sin fondo: lleva el cielo que alumbra, la luz principal con hojas
  y materiales físicos; no lleva HDR, brillo ni neblina: SceneKit los dibuja sobre negro y taparían la cámara.
- **Nítido:** no hay desenfoque de fondo; la exposición es fija, para que la imagen no «respire».

## Historias
1. Como persona, abro Health y mi silueta está en un lugar con luz de ventana, sin que se vea mi cuerpo.
2. Como persona, abro mi 3D en Body y se ve con volumen, sombra en el piso y luz suave, no plano.
3. Como persona con un teléfono viejo, caliente o en ahorro de batería, el 3D sigue fluido: la imagen baja sola de nivel.
4. Como persona con «Reducir movimiento», nada se mece ni se desenfoca.

## Fuera de este pedido
El motor propio del Hub y lo de Unreal (otro equipo). Cambiar a Alma, la figura (solo Juan). Texturas o librerías de terceros.
