#!/usr/bin/env python3
"""La versión especial de Alma (con «Alma usa tu iPhone») para un solo iPhone: lo que se le pide a Apple y a la puerta de entrega.
Lo corre .github/workflows/version-especial.yml. El registro de Actions es PÚBLICO: aquí nunca se imprime el identificador del iPhone,
un nombre, un enlace ni la respuesta de Apple; solo cuentas y códigos.

  revisar            solo mira la cuenta: cuántos iPhone hay registrados, certificados de distribución e identificadores de Alma
  numero             el número de la última versión que Apple dejó lista en TestFlight (la especial usa el mismo)
  registrar          pide a la puerta el identificador que mandó el iPhone y lo registra, si no estaba
  entregar <ipa>     sube la app firmada a la puerta, en partes

La puerta se abre con el token de identidad que GitHub le da a este workflow (sin llaves nuevas).
"""
import hashlib, json, os, plistlib, re, sys, time, urllib.error, urllib.parse, urllib.request, zipfile

APPLE = 'https://api.appstoreconnect.apple.com/v1'
APP = 'com.spacioam.alma'
PARTE = 20 * 1024 * 1024


def fuera(texto):
    print('::error::' + texto)
    sys.exit(1)


def pedir(url, metodo='GET', cuerpo=None, cabeceras=None, que=''):
    r = urllib.request.Request(url, data=cuerpo, method=metodo, headers=cabeceras or {})
    try:
        with urllib.request.urlopen(r, timeout=120) as x:
            return json.loads(x.read() or b'{}')
    except urllib.error.HTTPError as e:
        try:
            codigos = ', '.join(re.sub(r'[^A-Z_.0-9]', '', str(i.get('code', ''))) for i in json.loads(e.read()).get('errors', []))
        except Exception:
            codigos = ''
        fuera(f'{que}: respondió {e.code} {codigos}')
    except (urllib.error.URLError, TimeoutError):
        fuera(f'{que}: no contestó.')


def apple(ruta, metodo='GET', cuerpo=None, **filtros):
    import jwt
    ahora = int(time.time())
    t = jwt.encode({'iss': os.environ['ASC_ISSUER_ID'], 'iat': ahora, 'exp': ahora + 600, 'aud': 'appstoreconnect-v1'},
                   os.environ['ASC_KEY_P8'], algorithm='ES256', headers={'kid': os.environ['ASC_KEY_ID'], 'typ': 'JWT'})
    url = APPLE + ruta + ('?' + urllib.parse.urlencode(filtros) if filtros else '')
    return pedir(url, metodo, json.dumps(cuerpo).encode() if cuerpo else None,
                 {'Authorization': 'Bearer ' + t, 'Content-Type': 'application/json'}, 'Apple, ' + ruta)


def aparatos():
    return [d['attributes'] for d in apple('/devices', limit=200)['data']]


def puerta(ruta, metodo='GET', cuerpo=None, tipo='application/json'):
    base = os.environ['ENTREGA_URL'].rstrip('/')
    if not base.startswith('https://'):
        fuera('La puerta de entrega tiene que ser https.')
    pase = pedir(os.environ['ACTIONS_ID_TOKEN_REQUEST_URL'] + '&audience=alma-entrega',
                 cabeceras={'Authorization': 'bearer ' + os.environ['ACTIONS_ID_TOKEN_REQUEST_TOKEN']}, que='GitHub')['value']
    return pedir(base + ruta, metodo, cuerpo, {'Authorization': 'Bearer ' + pase, 'Content-Type': tipo,
                                              'User-Agent': 'alma-version-especial'}, 'La puerta')


def revisar():
    a = [x for x in aparatos() if x.get('platform') == 'IOS']
    for clase in ('IPHONE', 'IPAD'):
        de = [x for x in a if x.get('deviceClass') == clase]
        print(f"{clase}: {sum(x['status'] == 'ENABLED' for x in de)} activos, {sum(x['status'] != 'ENABLED' for x in de)} apagados")
    c = [x['attributes']['certificateType'] for x in apple('/certificates', limit=200)['data']]
    print('Certificados: ' + (', '.join(f'{t} {c.count(t)}' for t in sorted(set(c))) or 'ninguno'))
    ids = [x['attributes']['identifier'] for x in apple('/bundleIds', **{'filter[identifier]': APP, 'limit': 200})['data']]
    print('Identificadores de Alma: ' + ', '.join(sorted(i for i in ids if i == APP or i.startswith(APP + '.'))))


def numero():
    app = apple('/apps', **{'filter[bundleId]': APP})['data'][0]['id']
    for b in apple('/builds', **{'filter[app]': app, 'sort': '-uploadedDate', 'limit': 20})['data']:
        if b['attributes'].get('processingState') == 'VALID' and re.fullmatch(r'\d+', b['attributes'].get('version') or ''):
            print(b['attributes']['version'])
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


def entregar(ruta):
    with zipfile.ZipFile(ruta) as z:
        n = next(x for x in z.namelist() if re.fullmatch(r'Payload/[^/]+\.app/Info\.plist', x))
        info = plistlib.loads(z.read(n))
    if info['CFBundleIdentifier'] != APP:
        fuera('Esa app no es Alma.')
    with open(ruta, 'rb') as f:
        datos = f.read()
    partes = [datos[i:i + PARTE] for i in range(0, len(datos), PARTE)]
    subida = hashlib.sha256(datos).hexdigest()
    for i, p in enumerate(partes):
        puerta(f'/robot/app/{subida}/{i}', 'PUT', p, 'application/octet-stream')
    puerta('/robot/app', 'POST', json.dumps({'subida': subida, 'partes': len(partes), 'parte': PARTE, 'bytes': len(datos), 'bundle': APP,
                                             'version': info['CFBundleShortVersionString'], 'numero': info['CFBundleVersion'], 'titulo': 'Alma'}).encode())
    print(f'Entregada en {len(partes)} partes ({len(datos) // 1048576} MB). El enlace lo da el Hub, no este registro.')


HACE = {'revisar': revisar, 'numero': numero, 'registrar': registrar, 'entregar': entregar}
if __name__ == '__main__':
    if len(sys.argv) < 2 or sys.argv[1] not in HACE:
        sys.exit(__doc__)
    HACE[sys.argv[1]](*sys.argv[2:])
