#!/usr/bin/env python3
"""Le suma a la copia de compilación de Device Hub lo que hace falta para preparar el iPhone sin computadora.

Lo llama build-glide-pairing.sh (adaptar-piezas.py le agrega el renglón), parado en .build/glide-pairing. De idevice (MIT) trae,
de una versión más nueva y fija, el servicio cryptexd y su saludo RSD; nada más de esa versión. Cada cambio busca su texto exacto y,
si no está una sola vez, se detiene: nunca adivina.
    ALMA_IDEVICE=<clon de idevice> python3 -I preparar-rust.py
"""
import os, re, subprocess, sys
from pathlib import Path

VIEJA = 'a64b8867815b3da17b5c927531bdba877e8456ef'  # la que fija Device Hub
NUEVA = 'b15a9d092c2dd71c1933498a89aacca11d2360bf'
AQUI = Path(__file__).resolve().parent
REPO = os.environ.get('ALMA_IDEVICE') or sys.exit('Falta ALMA_IDEVICE.')
DESTINO = Path('Vendor/idevice')
SRC = DESTINO / 'idevice/src'


def git(*a):
    return subprocess.run(['git', '-C', REPO, *a], check=True, capture_output=True, text=True).stdout


def cambiar(ruta, cambios):
    s = Path(ruta).read_text(encoding='utf-8')
    for antes, despues in cambios:
        if s.count(antes) != 1:
            sys.exit(f'{ruta}: esperaba una sola vez este texto y está {s.count(antes)}:\n{antes}')
        s = s.replace(antes, despues)
    Path(ruta).write_text(s, encoding='utf-8')


def trozo(texto, desde, hasta):
    """Del renglón `desde` (con sus comentarios de arriba) hasta antes de `hasta`."""
    if texto.count(desde) != 1:
        sys.exit(f'tss.rs nuevo: no encuentro «{desde}».')
    i = texto.index(desde)
    while texto[:i].rstrip('\n').rsplit('\n', 1)[-1].lstrip().startswith('///'):
        i = texto[:i].rstrip('\n').rindex('\n') + 1
    return texto[i:texto.index(hasta, i)] if hasta else texto[i:]


# 1. Los archivos nuevos, tal cual, y los cambios de XPC y RSD (Device Hub no los toca).
for f in ('darwin_errno.rs', 'services/cryptexd.rs', 'services/cryptexd/assets.rs', 'services/cryptexd/errors.rs'):
    (SRC / f).parent.mkdir(parents=True, exist_ok=True)
    (SRC / f).write_text(git('show', f'{NUEVA}:idevice/src/{f}'), encoding='utf-8')
parche = git('diff', VIEJA, NUEVA, '--', 'idevice/src/xpc', 'idevice/src/services/rsd.rs', 'idevice/src/services/mod.rs')
subprocess.run(['patch', '--batch', '--forward', '-F', '0', '-p1', '-d', str(DESTINO)], input=parche, text=True, check=True)

# 2. El error y la función en lib.rs y Cargo.toml.
cambiar(SRC / 'lib.rs', [
    ('pub mod cursor;\n', 'pub mod cursor;\npub mod darwin_errno;\n'),
    ('    CoreDevice(#[from] services::core_device::CoreDeviceError),\n',
     '    CoreDevice(#[from] services::core_device::CoreDeviceError),\n    #[cfg(feature = "cryptexd")]\n'
     '    #[error(transparent)]\n    Cryptexd(#[from] services::cryptexd::CryptexdError),\n'),
    ('            IdeviceError::CoreDevice(_) => 108,\n',
     '            IdeviceError::CoreDevice(_) => 108,\n            #[cfg(feature = "cryptexd")]\n            IdeviceError::Cryptexd(_) => 110,\n'),
    ('            IdeviceError::CoreDevice(e) => e.sub_code(),\n',
     '            IdeviceError::CoreDevice(e) => e.sub_code(),\n            #[cfg(feature = "cryptexd")]\n            IdeviceError::Cryptexd(e) => e.sub_code(),\n'),
])
cambiar(DESTINO / 'idevice/Cargo.toml', [('crashreportcopymobile = ["afc"]\n', 'crashreportcopymobile = ["afc"]\ncryptexd = ["xpc", "rsd", "tss"]\n')])

# 3. El pedido de firma Cryptex1 en tss.rs.
nuevo = git('show', f'{NUEVA}:idevice/src/tss.rs')
metodo = trozo(nuevo, '    pub fn add_cryptex1_tags(', '    /// Adds the common `Ap*` identity tags')
libres = trozo(nuevo, 'pub fn cryptex1_udid(', None)
cambiar(SRC / 'tss.rs', [('    /// Adds the common `Ap*` identity tags', metodo + '    /// Adds the common `Ap*` identity tags')])
with open(SRC / 'tss.rs', 'a', encoding='utf-8') as f:
    f.write('\n' + libres)

# 4. La función en Device Hub y su candado de versiones (se compila con --locked).
cambiar('Rust/DeviceHubFFI/Cargo.toml', [('"display_stream", "mobile_image_mounter"]', '"display_stream", "mobile_image_mounter", "cryptexd"]')])
candado = Path('Rust/Cargo.lock').read_text(encoding='utf-8')
cabeza, *paquetes = candado.split('[[package]]\n')
if any(p.startswith('name = "webpki-roots"\n') for p in paquetes):
    sys.exit('Cargo.lock ya trae webpki-roots.')
paquetes = [re.sub(r'(?m)^ "web-time",\n', ' "web-time",\n "webpki-roots",\n', p) if p.startswith('name = "idevice"\n') else p for p in paquetes]
if sum(' "webpki-roots",\n' in p for p in paquetes) != 1:
    sys.exit('Cargo.lock: no pude sumar webpki-roots a idevice.')
paquetes[-1] = paquetes[-1].rstrip('\n') + '\n\n'
paquetes.append('name = "webpki-roots"\nversion = "1.0.12"\nsource = "registry+https://github.com/rust-lang/crates.io-index"\n'
                'checksum = "7265c9301c16a8711c992c2d8da90ee77ef54b1ed51482d6dfeb00dc756b1297"\ndependencies = [\n "rustls-pki-types",\n]\n\n')
paquetes.sort(key=lambda p: re.search(r'^name = "([^"]+)"\nversion = "([^"]+)"', p).groups()[0])
Path('Rust/Cargo.lock').write_text((cabeza + ''.join('[[package]]\n' + p for p in paquetes)).rstrip('\n') + '\n', encoding='utf-8')

protocolo = 'Rust/DeviceHubFFI/src/protocol.rs'
cambiar(protocolo, [('    let readiness = verify_developer_readiness(&mut adapter, &mut handshake).await?;\n',
                     '    let readiness = alma_preparar::listo(&mut adapter, &mut handshake, rsd_port).await?;\n')])
(Path('Rust/DeviceHubFFI/src') / 'alma_preparar.rs').write_text((AQUI / 'alma_preparar.rs').read_text(encoding='utf-8'), encoding='utf-8')
with open(protocolo, 'a', encoding='utf-8') as f:
    f.write('\ninclude!("alma_preparar.rs");\n')
print('Rust: preparar el iPhone sin computadora, listo.')
