#!/usr/bin/env python3
# Una sola vez: registra en Apple el identificador de la app aparte del navegador (com.spacioam.navegador), que la ficha de
# App Store Connect pide para poder crearse. Si ya existe, no hace nada. No crea fichas, no borra y no toca otros.
import json, os, sys, time, urllib.request, urllib.error, urllib.parse
import jwt
API = "https://api.appstoreconnect.apple.com/v1"
IDENT, NOMBRE = "com.spacioam.navegador", "Navegador"

def pedir(metodo, ruta, params=None, cuerpo=None):
    ahora = int(time.time())
    tk = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": ahora, "exp": ahora + 600, "aud": "appstoreconnect-v1"},
                    os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    url = API + ruta + ("?" + urllib.parse.urlencode(params, safe="[],") if params else "")
    req = urllib.request.Request(url, method=metodo, data=json.dumps(cuerpo).encode() if cuerpo else None,
                                 headers={"Authorization": "Bearer " + tk, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        errores = json.loads(e.read() or b"{}").get("errors", [])
        print(f"::error::Apple respondió {e.code}: " + "; ".join(x.get("detail", "")[:200] for x in errores)); sys.exit(1)

def existe(ident):
    return any(b["attributes"]["identifier"] == ident
               for b in pedir("GET", "/bundleIds", {"filter[identifier]": ident, "limit": "50"})["data"])

for viejo in ("com.spacioam.findbyalma", IDENT):
    fichas = [a for a in pedir("GET", "/apps", {"filter[bundleId]": viejo, "fields[apps]": "bundleId"})["data"]
              if a["attributes"]["bundleId"] == viejo]
    print(viejo, "· identificador:", "sí" if existe(viejo) else "no", "· ficha:", "sí" if fichas else "no")
if existe(IDENT):
    print("Ya estaba registrado.")
else:
    pedir("POST", "/bundleIds", cuerpo={"data": {"type": "bundleIds",
          "attributes": {"identifier": IDENT, "name": NOMBRE, "platform": "IOS"}}})
    print("Registrado:", "sí" if existe(IDENT) else "NO")
