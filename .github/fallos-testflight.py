#!/usr/bin/env python3
# Los últimos fallos que TestFlight recibió de Alma: versión, aparato y la pila del hilo que falló. El registro es público:
# nunca imprime correo, nombre ni comentario de quien lo mandó.
import importlib.util, re, sys
s = importlib.util.spec_from_file_location("e", ".github/estado-testflight.py"); e = importlib.util.module_from_spec(s); s.loader.exec_module(e)
app = e.app_id()
d = e.pedir(f"/apps/{app}/betaFeedbackCrashSubmissions", {"sort": "-createdDate", "limit": "8", "include": "build",
            "fields[betaFeedbackCrashSubmissions]": "createdDate,deviceModel,osVersion,appUptimeInMilliseconds,build,crashLog", "fields[builds]": "version"})
v = {i["id"]: i["attributes"].get("version") for i in d.get("included", []) if i["type"] == "builds"}
print("fallos:", len(d.get("data", [])))
for x in d.get("data", []):
    a = x["attributes"]; b = ((x.get("relationships") or {}).get("build") or {}).get("data") or {}
    print("==", a.get("createdDate"), "build", v.get(b.get("id")), a.get("deviceModel"), a.get("osVersion"), "vivió ms", a.get("appUptimeInMilliseconds"))
    t = (e.pedir(f"/betaFeedbackCrashSubmissions/{x['id']}/crashLog").get("data") or {}).get("attributes", {}).get("logText") or ""
    for l in t.splitlines():
        if re.match(r"(Exception|Termination|Triggered|Last Exception|VM Region|Application Specific|abort|BUG|Fatal|Thread \d+ .*Crashed)", l): print("  ", l[:300])
    m = re.search(r"^Thread \d+.*Crashed.*?$.*?(?=^\s*$)", t, re.S | re.M)
    if m: print("\n".join(l[:230] for l in m.group(0).splitlines()[:70]))
