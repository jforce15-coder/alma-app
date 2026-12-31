#!/usr/bin/env python3
"""La versión especial de Alma (con «Alma usa tu iPhone») para un solo iPhone: lo que se le pide a Apple, a TestFlight y a la puerta de entrega.
Lo corre .github/workflows/version-especial.yml. El registro de Actions es PÚBLICO: aquí nunca se imprime el identificador del iPhone,
un nombre, un enlace ni la respuesta de Apple; solo cuentas y códigos.

  revisar            solo mira la cuenta: cuántos iPhone hay registrados, certificados de distribución e identificadores de Alma
  permisos           solo mira: si Alma y su camino (MandoTunel) ya tienen Network Extensions, y cuántos perfiles hay. Con --exige falla si falta
  activar            prende Network Extensions en Alma y crea el identificador de su camino, con ese mismo permiso y nada más. Cambia la
                     cuenta de Apple: solo a mano y con el sí de Juan. Se deshace como dice AlmaControl/INSTALAR.md
  quien              solo mira: a quién le llegaría una versión nueva de TestFlight. Con --exige falla si no es solo al titular de la cuenta
  procesada <numero> espera a que Apple procese esa versión y dice a cuántas personas les llegó
  numero <subida>    el de la especial: el de la última de main con «.1» (1281 → 1281.1; si ya existe, .2), sea la lista en TestFlight
                     o la que va subiendo. Queda por encima de la instalada y por debajo de la próxima
  registrar          pide a la puerta el identificador que mandó el iPhone y lo registra, si no estaba
  sacar <tgz> <dir>  saca Alma.xcarchive de lo que dejó la máquina que compila, en una carpeta vacía y sin salirse de ella
  entregar <ipa>     sube la app firmada a la puerta, en partes

Sin bibliotecas de afuera: donde está la llave de Apple no se instala nada; el pase se firma con el openssl de la máquina.
La puerta se abre con el token de identidad que GitHub le da a este workflow (sin llaves nuevas).
"""
import base64, hashlib, json, os, plistlib, re, subprocess, sys, tarfile, tempfile, time, urllib.error, urllib.parse, urllib.request, zipfile
from collections import Counter
from pathlib import Path

APPLE = 'https://api.appstoreconnect.apple.com/v1'
APP = 'com.spacioam.alma'
TUNEL = APP + '.tunel'
RED = 'NETWORK_EXTENSIONS'
PARTE = 20 * 1024 * 1024


def fuera(texto):
    print('::error::' + texto)
    sys.exit(1)


def pedir(url, metodo='GET', cuerpo=None, cabeceras=None, que='', otra=()):
    """→ el JSON. Con un código de `otra`, None: vale reintentar."""
    r = urllib.request.Request(url, data=cuerpo, method=metodo, headers=cabeceras or {})
    try:
        with urllib.request.urlopen(r, timeout=120) as x:
            return json.loads(x.read() or b'{}')
    except urllib.error.HTTPError as e:
        if e.code in otra:
            return None
        try:
            codigos = ', '.join(re.sub(r'[^A-Z_.0-9]', '', str(i.get('code', ''))) for i in json.loads(e.read()).get('errors', []))
        except Exception:
            codigos = ''
        fuera(f'{que}: respondió {e.code} {codigos}')
    except (urllib.error.URLError, TimeoutError):
        fuera(f'{que}: no contestó.')


def firmado(cabeza, cuerpo, llave):
    """Un JWT ES256. openssl da la firma en DER; el JWT la quiere como r y s de 32 bytes."""
    b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b'=')
    texto = b'.'.join(b64(json.dumps(x, separators=(',', ':')).encode()) for x in (cabeza, cuerpo))
    with tempfile.NamedTemporaryFile() as f:   # 0600 y se borra solo
        f.write(llave.strip().encode() + b'\n')
        f.flush()
        r = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', f.name], input=texto, capture_output=True)
    d = r.stdout
    if r.returncode or d[:1] != b'\x30':
        fuera('No pude firmar el pase de Apple.')
    partes, i = [], 2
    for _ in range(2):
        largo = d[i + 1]
        partes.append(int.from_bytes(d[i + 2:i + 2 + largo], 'big').to_bytes(32, 'big'))
        i += 2 + largo
    return (texto + b'.' + b64(b''.join(partes))).decode()


def apple(ruta, metodo='GET', cuerpo=None, **filtros):
    ahora = int(time.time())
    t = firmado({'alg': 'ES256', 'kid': os.environ['ASC_KEY_ID'], 'typ': 'JWT'},
                {'iss': os.environ['ASC_ISSUER_ID'], 'iat': ahora, 'exp': ahora + 600, 'aud': 'appstoreconnect-v1'}, os.environ['ASC_KEY_P8'])
    url = APPLE + ruta + ('?' + urllib.parse.urlencode(filtros) if filtros else '')
    return pedir(url, metodo, json.dumps(cuerpo).encode() if cuerpo else None,
                 {'Authorization': 'Bearer ' + t, 'Content-Type': 'application/json'}, 'Apple, ' + ruta)


def aparatos():
    return [d['attributes'] for d in apple('/devices', limit=200)['data']]


def puerta(ruta, metodo='GET', cuerpo=None, tipo='application/json', otra=()):
    base = os.environ['ENTREGA_URL'].rstrip('/')
    if not base.startswith('https://'):
        fuera('La puerta de entrega tiene que ser https.')
    pase = pedir(os.environ['ACTIONS_ID_TOKEN_REQUEST_URL'] + '&audience=alma-entrega',
                 cabeceras={'Authorization': 'bearer ' + os.environ['ACTIONS_ID_TOKEN_REQUEST_TOKEN']}, que='GitHub')['value']
    return pedir(base + ruta, metodo, cuerpo, {'Authorization': 'Bearer ' + pase, 'Content-Type': tipo,
                                              'User-Agent': 'alma-version-especial'}, 'La puerta', otra)


def revisar():
    a = [x for x in aparatos() if x.get('platform') == 'IOS']
    for clase in ('IPHONE', 'IPAD'):
        de = [x for x in a if x.get('deviceClass') == clase]
        print(f"{clase}: {sum(x['status'] == 'ENABLED' for x in de)} activos, {sum(x['status'] != 'ENABLED' for x in de)} apagados")
    c = [x['attributes']['certificateType'] for x in apple('/certificates', limit=200)['data']]
    print('Certificados: ' + (', '.join(f'{t} {c.count(t)}' for t in sorted(set(c))) or 'ninguno'))
    ids = [x['attributes']['identifier'] for x in apple('/bundleIds', **{'filter[identifier]': APP, 'limit': 200})['data']]
    print('Identificadores de Alma: ' + ', '.join(sorted(i for i in ids if i == APP or i.startswith(APP + '.'))))


def identificador(cual):
    """→ (id, permisos prendidos) del identificador exacto, o (None, vacío) si no existe."""
    d = [x for x in apple('/bundleIds', **{'filter[identifier]': cual, 'limit': 200})['data'] if x['attributes']['identifier'] == cual]
    if not d:
        return None, set()
    de = apple(f"/bundleIds/{d[0]['id']}/bundleIdCapabilities")['data']
    return d[0]['id'], {x['attributes']['capabilityType'] for x in de}


def permisos(exige=False):
    listo = True
    for cual in (APP, TUNEL):
        n, tiene = identificador(cual)
        print(f"{cual}: {'existe' if n else 'no existe'}, Network Extensions {'prendido' if RED in tiene else 'apagado'}, {len(tiene)} permisos en total")
        listo = listo and RED in tiene
        if n:
            c = Counter((x['attributes']['profileType'], x['attributes']['profileState']) for x in apple(f'/bundleIds/{n}/profiles', limit=200)['data'])
            print('  Perfiles: ' + (', '.join(f'{t} {e} {k}' for (t, e), k in sorted(c.items())) or 'ninguno'))
    if exige and not listo:
        fuera('Falta prender Network Extensions en la cuenta de Apple (paso «activar», con el sí de Juan). No firmo: firmar con ese permiso lo prendería solo.')
    return listo


def activar():
    print('Antes:')
    permisos()
    for cual in (APP, TUNEL):
        n, tiene = identificador(cual)
        if not n and cual == APP:
            fuera('No encontré el identificador de Alma.')
        if not n:
            n = apple('/bundleIds', 'POST', {'data': {'type': 'bundleIds', 'attributes': {
                'identifier': TUNEL, 'name': 'Alma camino', 'platform': 'IOS'}}})['data']['id']
        if RED not in tiene:
            apple('/bundleIdCapabilities', 'POST', {'data': {'type': 'bundleIdCapabilities', 'attributes': {'capabilityType': RED},
                  'relationships': {'bundleId': {'data': {'type': 'bundleIds', 'id': n}}}}})
    print('Después:')
    permisos(exige=True)


def alma():
    return apple('/apps', **{'filter[bundleId]': APP})['data'][0]['id']


def quien(exige=False):
    """Una versión nueva le llega sola a cada grupo interno con reparto automático. Aquí solo se cuentan: ni nombres ni correos."""
    titular = {(u['attributes'].get('username') or '').lower() for u in apple('/users', **{'filter[roles]': 'ACCOUNT_HOLDER', 'limit': 200})['data']}
    solos, todos = set(), []
    for g in apple('/betaGroups', **{'filter[app]': alma(), 'limit': 200})['data']:
        a = g['attributes']
        gente = {(t['attributes'].get('email') or t['id']).lower() for t in apple(f"/betaGroups/{g['id']}/betaTesters", limit=200)['data']}
        automatico = bool(a.get('hasAccessToAllBuilds'))
        todos.append(a)
        print(f"Grupo {len(todos)}: {'interno' if a.get('isInternalGroup') else 'externo'}, reparto {'automático' if automatico else 'a mano'}, "
              f"{len(gente)} personas, {'incluye' if gente & titular else 'sin'} al titular, enlace público {'sí' if a.get('publicLinkEnabled') else 'no'}")
        if automatico:
            solos |= gente
    solo_el = len(titular) == 1 and solos == titular
    print(f"Una versión nueva le llega sola a {len(solos)} personas. ¿Solo al titular de la cuenta? {'sí' if solo_el else 'NO'}")
    if exige and not solo_el:
        fuera('No puedo asegurar que le llegue solo a Juan: no la subo.')


def procesada(cual):
    for _ in range(40):
        d = apple('/builds', **{'filter[app]': alma(), 'filter[version]': cual, 'limit': 5})['data']
        estado = d[0]['attributes'].get('processingState') if d else None
        print(f"{cual}: {estado or 'todavía no aparece'}", flush=True)
        if estado == 'VALID':
            print(f"iOS mínimo {d[0]['attributes'].get('minOsVersion')} · solo para grupos internos: {d[0]['attributes'].get('buildAudienceType') == 'INTERNAL_ONLY'}")
            return quien()
        if estado in ('INVALID', 'FAILED'):
            fuera(f'Apple la marcó {estado}. El motivo (ITMS-…) le llega por correo al titular.')
        time.sleep(60)
    fuera('Apple no terminó de procesarla en 40 minutos.')


def numero(subida):
    hay = apple('/builds', **{'filter[app]': alma(), 'sort': '-uploadedDate', 'limit': 50})['data']
    for b in hay:
        if b['attributes'].get('processingState') == 'VALID' and re.fullmatch(r'\d+', b['attributes'].get('version') or ''):
            n = max(int(b['attributes']['version']), int(subida))
            usados = [int(v.split('.')[1]) for v in (x['attributes'].get('version') or '' for x in hay) if re.fullmatch(rf'{n}\.\d+', v)]
            print(f"{n}.{max(usados, default=0) + 1}")
            return
    fuera('No encontré una versión lista en TestFlight.')


def registrar():
    udid = str(puerta('/robot/aparato').get('udid') or '')
    print('::add-mask::' + (udid or 'nada'))
    if not re.fullmatch(r'[0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}|[0-9a-f]{40}', udid):
        fuera('La puerta todavía no tiene el identificador del iPhone (o caducó).')
    ya = [x for x in aparatos() if x['udid'].lower() == udid.lower()]
    if ya and ya[0]['status'] != 'ENABLED':
        fuera('Ese iPhone está registrado pero apagado: se prende en la cuenta de Apple.')
    if not ya:
        apple('/devices', 'POST', {'data': {'type': 'devices', 'attributes': {'name': 'iPhone de pruebas de Alma', 'platform': 'IOS', 'udid': udid}}})
    print('El iPhone ' + ('ya estaba registrado.' if ya else 'quedó registrado.'))


def sacar(tgz, destino):
    destino = Path(destino)
    if [x.name for x in Path(tgz).parent.iterdir()] != ['alma-sin-firmar.tgz'] or any(destino.iterdir()):
        fuera('Lo que llegó de la otra máquina no es solo alma-sin-firmar.tgz.')
    if not hasattr(tarfile, 'data_filter'):
        fuera('Este Python no sabe sacar archivos de forma segura.')
    try:
        with tarfile.open(tgz) as t:
            for m in t.getmembers():
                p = m.name.split('/')
                if p[0] != 'Alma.xcarchive' or '..' in p or not (m.isfile() or m.isdir() or m.issym()):
                    fuera('Trae algo que no es Alma.xcarchive.')
            t.extractall(destino, filter='data')   # rechaza rutas absolutas, «..» y enlaces que salen de la carpeta
    except tarfile.TarError:
        fuera('Lo que llegó de la otra máquina no se puede sacar.')


def entregar(ruta):
    with zipfile.ZipFile(ruta) as z:
        n = next(x for x in z.namelist() if re.fullmatch(r'Payload/[^/]+\.app/Info\.plist', x))
        info = plistlib.loads(z.read(n))
    if info['CFBundleIdentifier'] != APP:
        fuera('Esa app no es Alma.')
    # iOS compara el número del manifiesto con el de la app instalada: los dos números de la app son el mismo y ese va en la hoja.
    if info['CFBundleShortVersionString'] != info['CFBundleVersion']:
        fuera('La versión y el número de la app no coinciden.')
    with open(ruta, 'rb') as f:
        datos = f.read()
    partes = [datos[i:i + PARTE] for i in range(0, len(datos), PARTE)]
    if len(partes) > 40:
        fuera('La app pasa de 800 MB: la puerta no la recibe.')
    subida = hashlib.sha256(datos).hexdigest()
    for i, p in enumerate(partes):
        puerta(f'/robot/app/{subida}/{i}', 'PUT', p, 'application/octet-stream')
    hoja = json.dumps({'subida': subida, 'partes': len(partes), 'parte': PARTE, 'bytes': len(datos), 'bundle': APP,
                       'version': info['CFBundleShortVersionString'], 'numero': info['CFBundleVersion'], 'titulo': 'Alma'}).encode()
    # Cloudflare tarda hasta un minuto en ver todas las partes: mientras falte una responde 409.
    for _ in range(12):
        if puerta('/robot/app', 'POST', hoja, otra=(409,)):
            break
        time.sleep(15)
    else:
        fuera('La puerta no vio todas las partes.')
    print(f"Entregada la {info['CFBundleVersion']} en {len(partes)} partes ({len(datos) // 1048576} MB). El enlace no sale en este registro.")


HACE = {'revisar': revisar, 'permisos': permisos, 'activar': activar, 'quien': quien, 'procesada': procesada, 'numero': numero, 'registrar': registrar, 'sacar': sacar, 'entregar': entregar}
if __name__ == '__main__':
    if len(sys.argv) < 2 or sys.argv[1] not in HACE:
        sys.exit(__doc__)
    HACE[sys.argv[1]](*[True if a == '--exige' else a for a in sys.argv[2:]])
