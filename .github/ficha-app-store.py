#!/usr/bin/env python3
# La ficha de Alma en el App Store y el App Clip de la Sala (Juan, 15-dic-2026). Con la llave de App Store Connect del robot
# (ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8: secretos de GitHub; nunca se imprime).
#   python3 .github/ficha-app-store.py revisar    -> qué existe: la app, su ficha, la versión 1.0, el App Clip y su experiencia,
#                                                     las builds con Clip (y cuánto pesa) y lo que falta.
#   python3 .github/ficha-app-store.py preparar   -> deja el BORRADOR con docs/app-store/ficha.json: textos, capturas, build,
#                                                     experiencia por defecto del Clip (tarjeta 1800x1200, subtítulo, «Abrir»)
#                                                     y la invocación de prueba del Clip en TestFlight.
#   python3 .github/ficha-app-store.py validar    -> solo revisa ficha.json y sus imágenes (sin llave; lo corre el PR).
# NUNCA envía a revisión, ni acepta acuerdos, ni contesta lo legal (privacidad, edad, cifrado, precio, países, URL de privacidad,
# contacto, cuenta de prueba): eso lo hace Juan. El repo es público y el registro del robot también: aquí no se imprime nada
# personal (ni el contacto de revisión ni la cuenta de prueba), solo si está o falta.
import hashlib, json, os, struct, sys, time, urllib.error, urllib.parse, urllib.request

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.spacioam.alma"
BUNDLE_CLIP = BUNDLE + ".Clip"
RAIZ = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
FICHA = os.path.join(RAIZ, "docs/app-store/ficha.json")
# Los tamaños que acepta Apple (px) por tipo de captura, y la tarjeta del Clip.
TAMANOS = {"APP_IPHONE_67": {(1290, 2796), (1320, 2868)}, "APP_IPAD_PRO_3GEN_129": {(2048, 2732), (2064, 2752)}}
TARJETA = (1800, 1200)
TOPES = {"subtitle": 30, "promotionalText": 170, "keywords": 100, "description": 4000, "notes": 4000, "clip_subtitle": 56}
resumen = []


def di(t=""):
    print(t, flush=True)
    resumen.append(t)


# MARK: - La llave y la API

def token():
    import jwt  # PyJWT
    ahora = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": ahora, "exp": ahora + 1100, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


class ErrorApple(Exception):
    def __init__(self, codigo, detalle):
        super().__init__(f"{codigo}: {detalle}")
        self.codigo, self.detalle = codigo, detalle


def pedir(metodo, ruta, params=None, cuerpo=None):
    url = (ruta if ruta.startswith("http") else API + ruta) + ("?" + urllib.parse.urlencode(params, safe="[],") if params else "")
    datos = json.dumps(cuerpo).encode() if cuerpo is not None else None
    req = urllib.request.Request(url, data=datos, method=metodo,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=90) as r:
            t = r.read()
            return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        t = e.read().decode(errors="replace")
        try:
            errs = json.loads(t).get("errors", [])
            det = " | ".join(f"{x.get('title', '')}: {x.get('detail', '')}" for x in errs)[:600]
        except Exception:
            det = t[:400]
        raise ErrorApple(e.code, det)


def get(ruta, params=None):
    return pedir("GET", ruta, params)


def intenta(que, f):
    """Corre f(); si Apple dice que no, lo anota (sin cortar lo demás) y devuelve None."""
    try:
        return f()
    except ErrorApple as e:
        di(f"  ✗ {que}: Apple respondió {e.codigo} · {e.detalle}")
        return None


# MARK: - Lo que existe

def estado():
    e = {}
    apps = get("/v1/apps", {"filter[bundleId]": BUNDLE})["data"]
    if not apps:
        di(f"::error::No existe la app {BUNDLE} en App Store Connect."); sys.exit(1)
    app = apps[0]
    e["app"] = app
    a = app["attributes"]
    di(f"App: «{a.get('name')}» · Apple ID {app['id']} · idioma principal {a.get('primaryLocale')} · bundle {a.get('bundleId')}")
    di(f"  Derechos de contenido de terceros: {a.get('contentRightsDeclaration') or 'SIN CONTESTAR (Juan)'}")
    infos = get(f"/v1/apps/{app['id']}/appInfos")["data"]
    e["info"] = None
    for i in infos:
        ia = i["attributes"]
        est = ia.get("state") or ia.get("appStoreState")
        di(f"  Información de la app: estado {est} · edad {ia.get('appStoreAgeRating') or 'sin calificar'}")
        if e["info"] is None or est not in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE"):
            e["info"] = i
    e["info_locs"] = get(f"/v1/appInfos/{e['info']['id']}/appInfoLocalizations")["data"] if e["info"] else []
    for l in e["info_locs"]:
        la = l["attributes"]
        di(f"    [{la['locale']}] nombre «{la.get('name')}» · subtítulo «{la.get('subtitle') or ''}» · "
           f"URL de privacidad {'puesta' if la.get('privacyPolicyUrl') else 'FALTA (Juan)'}")
    vers = get(f"/v1/apps/{app['id']}/appStoreVersions", {"filter[platform]": "IOS", "limit": "10"})["data"]
    e["version"] = None
    for v in vers:
        va = v["attributes"]
        est = va.get("appVersionState") or va.get("appStoreState")
        di(f"  Versión {va.get('versionString')}: {est}")
        if e["version"] is None and est in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"):
            e["version"] = v
    if not vers:
        di("  Versión del App Store: ninguna todavía (preparar crea la 1.0).")
    e["v_locs"], e["build_v"] = [], None
    if e["version"]:
        vid = e["version"]["id"]
        e["v_locs"] = get(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")["data"]
        for l in e["v_locs"]:
            la = l["attributes"]
            sets = get(f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets",
                       {"include": "appScreenshots"}).get("data", [])
            caps = ", ".join(f"{s['attributes']['screenshotDisplayType']} {len(s['relationships']['appScreenshots'].get('data') or [])}"
                             for s in sets) or "ninguna"
            di(f"    [{la['locale']}] descripción {len(la.get('description') or '')} letras · palabras clave "
               f"{'sí' if la.get('keywords') else 'no'} · URL de soporte {'puesta' if la.get('supportUrl') else 'FALTA (Juan)'} · capturas: {caps}")
        b = get(f"/v1/appStoreVersions/{vid}/build").get("data")
        e["build_v"] = b
        di(f"    Build elegida: {b['attributes']['version'] if b else 'ninguna'}")
        rd = intenta("detalle de revisión", lambda: get(f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data"))
        e["revision"] = rd
        if rd:
            ra = rd["attributes"]
            di(f"    Revisión: contacto {'puesto' if ra.get('contactEmail') and ra.get('contactPhone') else 'FALTA (Juan)'} · "
               f"cuenta de prueba {'puesta' if ra.get('demoAccountName') else 'FALTA (Juan)'} · notas {'sí' if ra.get('notes') else 'no'}")
        else:
            di("    Revisión: sin datos (contacto y cuenta de prueba: Juan)")
        cr = intenta("derechos y cifrado", lambda: get(f"/v1/appStoreVersions/{vid}", {"fields[appStoreVersions]": "copyright,releaseType"}))
        if cr:
            ca = cr["data"]["attributes"]
            di(f"    Copyright: {ca.get('copyright') or 'FALTA (Juan)'} · lanzamiento: {ca.get('releaseType')}")
    precio = intenta("precio", lambda: get(f"/v1/apps/{app['id']}/appPriceSchedule").get("data"))
    di(f"  Precio: {'puesto' if precio else 'FALTA (Juan)'}")
    try:   # 404 = todavía no hay países elegidos
        disp = get(f"/v1/apps/{app['id']}/appAvailabilityV2").get("data")
    except ErrorApple:
        disp = None
    di(f"  Países: {'puestos' if disp else 'FALTAN (Juan)'}")
    # El App Clip
    clips = intenta("App Clips", lambda: get(f"/v1/apps/{app['id']}/appClips").get("data")) or []
    e["clip"] = next((c for c in clips if c["attributes"].get("bundleId") == BUNDLE_CLIP), None)
    di(f"  App Clip {BUNDLE_CLIP}: {'existe (id ' + e['clip']['id'] + ')' if e['clip'] else 'todavía no (aparece cuando Apple procesa una build con el Clip)'}")
    e["experiencia"] = None
    if e["clip"]:
        exps = intenta("experiencias del Clip", lambda: get(f"/v1/appClips/{e['clip']['id']}/appClipDefaultExperiences",
                                                            {"include": "appClipDefaultExperienceLocalizations"}))
        for x in (exps or {}).get("data", []):
            e["experiencia"] = x
            locs = [i for i in exps.get("included", []) if i["type"] == "appClipDefaultExperienceLocalizations"]
            di(f"    Experiencia por defecto: acción {x['attributes'].get('action')} · " +
               (", ".join(f"[{l['attributes']['locale']}] «{l['attributes'].get('subtitle') or ''}»" for l in locs) or "sin textos"))
        if not e["experiencia"]:
            di("    Experiencia por defecto: todavía no")
    # Las builds con Clip
    bs = get("/v1/builds", {"filter[app]": app["id"], "sort": "-uploadedDate", "limit": "8", "include": "buildBundles",
                            "fields[builds]": "version,processingState,uploadedDate,buildBundles"})
    bund = {i["id"]: i for i in bs.get("included", []) if i["type"] == "buildBundles"}
    e["build_clip"] = None
    for b in bs.get("data", []):
        ids = [x["id"] for x in (b["relationships"].get("buildBundles", {}).get("data") or [])]
        tipos = [bund[i]["attributes"].get("bundleType") for i in ids if i in bund]
        clipb = next((bund[i] for i in ids if i in bund and bund[i]["attributes"].get("bundleType") == "APP_CLIP"), None)
        linea = f"  Build {b['attributes']['version']}: {b['attributes']['processingState']} · {'con App Clip' if clipb else 'sin App Clip'}"
        if clipb and e["build_clip"] is None and b["attributes"]["processingState"] == "VALID":
            e["build_clip"] = (b, clipb)
            pes = intenta("peso del Clip", lambda: get(f"/v1/buildBundles/{clipb['id']}/buildBundleFileSizes", {"limit": "50"}).get("data")) or []
            if pes:
                mx = max(pes, key=lambda p: p["attributes"].get("installBytes") or 0)["attributes"]
                linea += f" (instalado hasta {mx.get('installBytes', 0) / 1e6:.1f} MB, descarga {mx.get('downloadBytes', 0) / 1e6:.1f} MB)"
            inv = intenta("invocaciones de prueba", lambda: get(f"/v1/buildBundles/{clipb['id']}/betaAppClipInvocations").get("data")) or []
            linea += f" · invocaciones de prueba en TestFlight: {len(inv)}"
            e["invocaciones"] = inv
        di(linea)
    return e


# MARK: - Preparar el borrador

def png(ruta):
    with open(ruta, "rb") as f:
        cab = f.read(24)
    if cab[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(ruta + " no es PNG")
    return struct.unpack(">II", cab[16:24])


def subir_archivo(tipo, rel, rel_id, ruta):
    """Reserva, sube por partes y confirma una imagen (captura o tarjeta del Clip)."""
    datos = open(ruta, "rb").read()
    r = pedir("POST", f"/v1/{tipo}", cuerpo={"data": {"type": tipo, "attributes": {"fileName": os.path.basename(ruta), "fileSize": len(datos)},
                                                       "relationships": {rel: {"data": {"type": rel + "s" if not rel.endswith("s") else rel, "id": rel_id}}}}})
    obj = r["data"]
    for op in obj["attributes"].get("uploadOperations") or []:
        parte = datos[op["offset"]: op["offset"] + op["length"]]
        h = {x["name"]: x["value"] for x in op.get("requestHeaders") or []}
        req = urllib.request.Request(op["url"], data=parte, method=op["method"], headers=h)
        urllib.request.urlopen(req, timeout=120).read()
    pedir("PATCH", f"/v1/{tipo}/{obj['id']}", cuerpo={"data": {"type": tipo, "id": obj["id"],
                                                               "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(datos).hexdigest()}}})
    return obj["id"]


def preparar(e, f):
    app = e["app"]
    locales = [l for l in f["locales"]]
    principal = app["attributes"].get("primaryLocale")
    if principal and principal.startswith("es") and principal not in locales:
        locales.insert(0, principal)
    # 1. Subtítulo de la app (el nombre no se toca: ya está reservado así).
    if e["info"]:
        tiene = {l["attributes"]["locale"]: l for l in e["info_locs"]}
        for loc in locales:
            if loc in tiene:
                intenta(f"subtítulo [{loc}]", lambda: pedir("PATCH", f"/v1/appInfoLocalizations/{tiene[loc]['id']}", cuerpo={
                    "data": {"type": "appInfoLocalizations", "id": tiene[loc]["id"], "attributes": {"subtitle": f["app_info"]["subtitle"]}}}))
            else:
                nombre = app["attributes"].get("name")
                intenta(f"idioma {loc} de la app", lambda: pedir("POST", "/v1/appInfoLocalizations", cuerpo={"data": {
                    "type": "appInfoLocalizations", "attributes": {"locale": loc, "name": nombre, "subtitle": f["app_info"]["subtitle"]},
                    "relationships": {"appInfo": {"data": {"type": "appInfos", "id": e["info"]["id"]}}}}}))
        di(f"  ✓ Subtítulo «{f['app_info']['subtitle']}» en {', '.join(locales)}")
    # 2. La versión 1.0 (si no hay una en preparación).
    v = e["version"]
    if not v:
        r = intenta("crear la versión", lambda: pedir("POST", "/v1/appStoreVersions", cuerpo={"data": {"type": "appStoreVersions",
                    "attributes": {"platform": "IOS", "versionString": f["version"]["versionString"]},
                    "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}}))
        if not r:
            return
        v = r["data"]
        e["v_locs"] = get(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")["data"]
        di(f"  ✓ Versión {f['version']['versionString']} creada (en preparación)")
    # 3. Textos de la versión por idioma (se vuelven a leer: un idioma nuevo de la app crea también el de la versión).
    e["v_locs"] = get(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")["data"]
    attrs = {k: f["version"][k] for k in ("description", "keywords", "promotionalText")}
    tiene = {l["attributes"]["locale"]: l for l in e["v_locs"]}
    vlocs = {}
    for loc in locales:
        if loc in tiene:
            r = intenta(f"textos [{loc}]", lambda: pedir("PATCH", f"/v1/appStoreVersionLocalizations/{tiene[loc]['id']}", cuerpo={
                "data": {"type": "appStoreVersionLocalizations", "id": tiene[loc]["id"], "attributes": attrs}}))
            vlocs[loc] = tiene[loc]["id"]
        else:
            r = intenta(f"textos [{loc}]", lambda: pedir("POST", "/v1/appStoreVersionLocalizations", cuerpo={"data": {
                "type": "appStoreVersionLocalizations", "attributes": dict(attrs, locale=loc),
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}}))
            if r:
                vlocs[loc] = r["data"]["id"]
        if r:
            di(f"  ✓ Descripción, palabras clave y texto promocional [{loc}]")
    # 4. Capturas (sin datos reales): se reemplazan las del mismo tipo.
    for loc, lid in vlocs.items():
        sets = {s["attributes"]["screenshotDisplayType"]: s for s in get(f"/v1/appStoreVersionLocalizations/{lid}/appScreenshotSets",
                                                                         {"include": "appScreenshots"}).get("data", [])}
        for tipo, rutas in f["capturas"].items():
            def hacer():
                s = sets.get(tipo)
                if s:
                    for c in s["relationships"]["appScreenshots"].get("data") or []:
                        pedir("DELETE", f"/v1/appScreenshots/{c['id']}")
                    sid = s["id"]
                else:
                    sid = pedir("POST", "/v1/appScreenshotSets", cuerpo={"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": tipo},
                                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": lid}}}}})["data"]["id"]
                for ruta in rutas:
                    subir_archivo("appScreenshots", "appScreenshotSet", sid, os.path.join(RAIZ, ruta))
                return True
            if intenta(f"capturas {tipo} [{loc}]", hacer):
                di(f"  ✓ {len(rutas)} capturas {tipo} [{loc}]")
    # 5. Notas para el revisor (solo las notas: el contacto y la cuenta de prueba los pone Juan).
    rd = intenta("detalle de revisión", lambda: get(f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data"))
    if rd:
        ok = intenta("notas para el revisor", lambda: pedir("PATCH", f"/v1/appStoreReviewDetails/{rd['id']}", cuerpo={"data": {
            "type": "appStoreReviewDetails", "id": rd["id"], "attributes": {"notes": f["revision"]["notes"]}}}))
    else:
        ok = intenta("notas para el revisor", lambda: pedir("POST", "/v1/appStoreReviewDetails", cuerpo={"data": {
            "type": "appStoreReviewDetails", "attributes": {"notes": f["revision"]["notes"]},
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}}))
    if ok:
        di("  ✓ Notas para el revisor (cómo probar la Sala)")
    # 6. La build: la más nueva lista con el App Clip.
    if e["build_clip"]:
        b, clipb = e["build_clip"]
        if intenta("elegir la build", lambda: pedir("PATCH", f"/v1/appStoreVersions/{v['id']}/relationships/build",
                                                    cuerpo={"data": {"type": "builds", "id": b["id"]}})) is not None:
            di(f"  ✓ Build {b['attributes']['version']} (con el App Clip) elegida para la versión")
        # 7. Invocación de prueba del Clip en TestFlight (si no hay).
        if not e.get("invocaciones"):
            bi = f["beta_invocacion"]
            r = intenta("invocación de prueba", lambda: pedir("POST", "/v1/betaAppClipInvocations", cuerpo={
                "data": {"type": "betaAppClipInvocations", "attributes": {"url": bi["url"]},
                         "relationships": {"buildBundle": {"data": {"type": "buildBundles", "id": clipb["id"]}},
                                           "betaAppClipInvocationLocalizations": {"data": [{"type": "betaAppClipInvocationLocalizations", "id": "${loc}"}]}}},
                "included": [{"type": "betaAppClipInvocationLocalizations", "id": "${loc}",
                              "attributes": {"title": bi["title"], "locale": locales[0]}}]}))
            if r:
                di(f"  ✓ Invocación de prueba en TestFlight: «{bi['title']}» → {bi['url']}")
    else:
        di("  · Todavía no hay una build lista con el App Clip: la build y la invocación de prueba quedan para la próxima corrida.")
    # 8. Experiencia por defecto del Clip: acción «Abrir», subtítulo y tarjeta 1800x1200.
    if e["clip"]:
        x = e["experiencia"]
        if not x:
            r = intenta("experiencia por defecto", lambda: pedir("POST", "/v1/appClipDefaultExperiences", cuerpo={"data": {
                "type": "appClipDefaultExperiences", "attributes": {"action": f["clip"]["action"]},
                "relationships": {"appClip": {"data": {"type": "appClips", "id": e["clip"]["id"]}},
                                  "releaseWithAppStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}}))
            x = r["data"] if r else None
        else:
            intenta("acción del Clip", lambda: pedir("PATCH", f"/v1/appClipDefaultExperiences/{x['id']}", cuerpo={"data": {
                "type": "appClipDefaultExperiences", "id": x["id"], "attributes": {"action": f["clip"]["action"]}}}))
        if x:
            hay = {l["attributes"]["locale"]: l for l in get(f"/v1/appClipDefaultExperiences/{x['id']}/appClipDefaultExperienceLocalizations").get("data", [])}
            for loc in locales:
                if loc in hay:
                    lid = hay[loc]["id"]
                    intenta(f"subtítulo del Clip [{loc}]", lambda: pedir("PATCH", f"/v1/appClipDefaultExperienceLocalizations/{lid}", cuerpo={"data": {
                        "type": "appClipDefaultExperienceLocalizations", "id": lid, "attributes": {"subtitle": f["clip"]["subtitle"]}}}))
                else:
                    r = intenta(f"subtítulo del Clip [{loc}]", lambda: pedir("POST", "/v1/appClipDefaultExperienceLocalizations", cuerpo={"data": {
                        "type": "appClipDefaultExperienceLocalizations", "attributes": {"locale": loc, "subtitle": f["clip"]["subtitle"]},
                        "relationships": {"appClipDefaultExperience": {"data": {"type": "appClipDefaultExperiences", "id": x["id"]}}}}}))
                    lid = r["data"]["id"] if r else None
                if lid:
                    img = intenta("tarjeta actual", lambda: get(f"/v1/appClipDefaultExperienceLocalizations/{lid}/appClipHeaderImage").get("data"))
                    if img:
                        intenta("quitar la tarjeta vieja", lambda: pedir("DELETE", f"/v1/appClipHeaderImages/{img['id']}"))
                    if intenta(f"tarjeta del Clip [{loc}]", lambda: subir_archivo("appClipHeaderImages", "appClipDefaultExperienceLocalization", lid,
                                                                                 os.path.join(RAIZ, f["clip"]["header"]))):
                        di(f"  ✓ Experiencia por defecto del Clip [{loc}]: «Abrir», «{f['clip']['subtitle']}» y la tarjeta 1800x1200")
    else:
        di("  · El App Clip todavía no existe en App Store Connect: su experiencia queda para cuando Apple procese una build con él.")
    di("  · No se envió nada a revisión.")


# MARK: - Revisar la ficha (sin llave)

def validar(f):
    mal = []
    def tope(texto, n, que):
        if len(texto) > n:
            mal.append(f"{que}: {len(texto)} letras (máx. {n})")
    tope(f["app_info"]["subtitle"], TOPES["subtitle"], "subtítulo")
    for k in ("promotionalText", "keywords", "description"):
        tope(f["version"][k], TOPES[k], k)
    tope(f["revision"]["notes"], TOPES["notes"], "notas para el revisor")
    tope(f["clip"]["subtitle"], TOPES["clip_subtitle"], "subtítulo del Clip")
    if f["clip"]["action"] not in ("OPEN", "VIEW", "PLAY"):
        mal.append("la acción del Clip es OPEN, VIEW o PLAY")
    if " ," in f["version"]["keywords"] or ", " in f["version"]["keywords"]:
        mal.append("palabras clave separadas solo por comas, sin espacios")
    try:
        w, h = png(os.path.join(RAIZ, f["clip"]["header"]))
        if (w, h) != TARJETA:
            mal.append(f"la tarjeta del Clip mide {w}x{h} (Apple pide {TARJETA[0]}x{TARJETA[1]})")
    except Exception as ex:
        mal.append(f"tarjeta del Clip: {ex}")
    for tipo, rutas in f["capturas"].items():
        if not 1 <= len(rutas) <= 10:
            mal.append(f"{tipo}: de 1 a 10 capturas")
        for r in rutas:
            try:
                if png(os.path.join(RAIZ, r)) not in TAMANOS[tipo]:
                    mal.append(f"{r} mide {png(os.path.join(RAIZ, r))}: {tipo} acepta {sorted(TAMANOS[tipo])}")
            except Exception as ex:
                mal.append(f"{r}: {ex}")
    if not f["beta_invocacion"]["url"].startswith("https://hub.spacioam.com/sala/"):
        mal.append("la invocación de prueba abre la Sala del Hub")
    for m in mal:
        print("::error file=docs/app-store/ficha.json::" + m)
    print("Ficha OK" if not mal else f"La ficha tiene {len(mal)} problema(s)")
    return not mal


def main():
    accion = sys.argv[1] if len(sys.argv) > 1 else "revisar"
    f = json.load(open(FICHA, encoding="utf-8"))
    if accion == "validar":
        sys.exit(0 if validar(f) else 1)
    if not validar(f):
        sys.exit(1)
    for v in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8"):
        if not os.environ.get(v):
            print(f"::error::Falta el secreto {v}."); sys.exit(1)
    di("## Estado en App Store Connect")
    e = estado()
    if accion == "preparar":
        di("")
        di("## Borrador preparado")
        preparar(e, f)
        di("")
        di("## Después")
        estado()
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as s:
            s.write("\n".join(resumen) + "\n")


if __name__ == "__main__":
    main()
