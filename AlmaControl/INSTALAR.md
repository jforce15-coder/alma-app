# Instalar Alma Control en tu iPhone

Es una prueba para tu propio teléfono. No está en TestFlight ni en la App Store, y no puede estarlo. La computadora se usa solo
para instalar y preparar; después Alma Control funciona sola en el iPhone.

> **Todavía nadie la probó en un iPhone de verdad.** Está comprobado que compila y que sus reglas funcionan. Esta guía sale de
> la del proyecto original y del código; si un paso se ve distinto en tu pantalla, para ahí y cuéntalo.

## Qué necesitas

- Un **iPhone con iOS 27** (Ajustes › General › Información) y su cable.
- Una computadora: **Mac con Xcode 27** (el camino recomendado) o **Windows** (con límites, abajo).
- Con Mac: la cuenta de **Apple Developer de pago**, por el permiso de red de la app.

## Con Mac (recomendado: unos 40 minutos, casi todo esperando)

1. **Instala lo necesario.** Xcode 27 desde la App Store (ábrelo una vez y acepta) y [Homebrew](https://brew.sh). Luego, en la app
   Terminal, pega esto:
   ```
   brew install git python ripgrep rustup
   echo 'export PATH="$(brew --prefix rustup)/bin:$PATH"' >> ~/.zprofile && source ~/.zprofile
   ```
2. **Prepara el iPhone.** Conéctalo con el cable, desbloquéalo y toca «Confiar». En Xcode, abre la ventana de aparatos (menú
   Window) y espera a que termine de prepararlo. En el iPhone: Ajustes › Privacidad y seguridad › **Modo de desarrollador** ›
   prender. Se reinicia; al volver, confirma. Déjalo conectado un momento más en Xcode.
3. **Baja el proyecto.** En Terminal (cuando esté unido, quita `-b claude/alma-control`):
   ```
   git clone -b claude/alma-control https://github.com/jforce15-coder/alma-app.git && cd alma-app
   ```
4. **Pon tu equipo de Apple.** Es un código de 10 letras y números: developer.apple.com/account › Membership › Team ID.
   ```
   echo "EQUIPO = TU_CODIGO" > AlmaControl/Local.xcconfig
   ```
5. **Ármalo** (de 10 a 20 minutos la primera vez) y ábrelo:
   ```
   bash AlmaControl/Herramientas/compilar.sh --proyecto && open AlmaControl/AlmaControl.xcodeproj
   ```
6. **Instala.** Arriba en Xcode elige «AlmaControl» y tu iPhone, y toca ▶. Si pregunta por macros, «Trust & Enable». Xcode crea
   el permiso y el identificador en tu cuenta. Cuando se abra en el iPhone, detén Xcode (■) y **desconecta el cable**.

## Con Windows (con límites)

La copia para Windows no lleva su propio camino de red: usa otra app, LocalDevVPN. Si la firmas con una cuenta gratis, vence a los
7 días y hay que instalarla otra vez. Además, es posible que iOS solo la deje trabajar unos 25 segundos por orden.

1. Instala **iTunes** desde la página de Apple (no la de Microsoft Store), [Sideloadly](https://sideloadly.io) y
   [Python](https://www.python.org/downloads/) (marca «Add to PATH»).
2. En el iPhone, instala [LocalDevVPN](https://apps.apple.com/us/app/localdevvpn/id6755608044) de la App Store.
3. Baja la app: GitHub › alma-app › Actions › **Alma Control** › la última en verde › Artifacts › `alma-control-sin-firmar`.
   Descomprime el archivo: vas a usar **AlmaControl-windows.ipa**.
4. Conecta el iPhone, desbloquéalo y toca «Confiar». Abre Sideloadly, arrastra el archivo, escribe tu Apple ID **solo ahí** y toca
   Start. Si te deja, conserva el identificador `com.spacioam.almacontrol`: así iOS da el turno largo.
5. En el iPhone: Ajustes › General › VPN y gestión de dispositivos › confía en tu cuenta. Luego Ajustes › Privacidad y seguridad ›
   **Modo de desarrollador** › prender, y reinicia.
6. Prepara el iPhone (con el cable y desbloqueado). Abre «Símbolo del sistema» en Windows y pega, una línea a la vez:
   ```
   py -m pip install pymobiledevice3
   py -m pymobiledevice3 mounter auto-mount
   ```
7. Abre LocalDevVPN y préndela. En Alma Control, prende **«La instalé con Windows y uso LocalDevVPN»**. Desconecta el cable.

## La primera vez que la abres (Mac o Windows)

1. Wi-Fi prendido, el iPhone derecho y el giro bloqueado. Si usas otra VPN, apágala.
2. Toca **Conectar** y acepta lo que pide iOS: avisos, red local y VPN (es un camino dentro del teléfono, no sale a internet).
3. Toca **Vincular**. Salen seis números: apréndetelos. Ve a Ajustes › Privacidad y seguridad › Modo de desarrollador, elige
   **Alma Control** y escríbelos. Vuelve rápido.
4. Cuando diga **Conectado**, prueba en este orden: `abre Reloj` · `abre Reloj, toca Alarmas, baja` ·
   `abre Reloj, toca Alarmas, baja y vuelve al inicio`.

**Para pararla:** vuelve a Alma Control (se detiene sola), toca **Parar**, o para su aviso en la isla.

## Si algo no sale

| Dice | Haz esto |
|---|---|
| Falta preparar el iPhone | Mac: conéctalo a Xcode y espera. Windows: repite el paso 6. Puede hacer falta después de reiniciar o actualizar el iPhone |
| No se abrió el camino | Acepta la VPN y apaga otra que tengas. Windows: prende LocalDevVPN |
| Otro programa está controlando este iPhone | Desconecta el cable y cierra Xcode |
| La app no se abrió | Tiene que estar instalada y en la lista de `MandoApps.swift` |

## Para quitarla

Borra la app, borra «Alma Control» en Ajustes › General › VPN y gestión de dispositivos, y **apaga el Modo de desarrollador**: con él
prendido el iPhone queda menos protegido, así que conviene tenerlo solo mientras pruebas.
