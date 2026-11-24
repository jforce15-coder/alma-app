# Arma las listas del bloqueo de rastreadores y anuncios del Navegador de Alma (Alma/Recursos/Bloqueo/*.txt) desde una
# copia de EasyList (https://github.com/easylist/easylist). Solo toma las reglas que empiezan con un dominio (||dominio^ o
# ||dominio/ruta, con tipos simples; nada de reglas por sitio ni cosméticas) de los rastreadores de EasyPrivacy y de los
# anuncios de terceros de EasyList, y sus excepciones por sitio.
# Las listas salen bajo CC BY-SA 3.0 (EasyList tiene doble licencia: GPLv3 o CC BY-SA 3.0; se usa la segunda).
# Uso, desde la carpeta que tiene el clon «easylist»:
#   python3 -I listas-bloqueo.py <commit corto> rastreadores.txt anuncios.txt
# Al cambiar las listas, sube Bloqueo.version (Alma/Bloqueo.swift) para que WebKit las vuelva a compilar.
import re,sys,glob
TIPOS={'script':'script','image':'image','xmlhttprequest':'raw','ping':'raw','subdocument':'document','stylesheet':'style-sheet','media':'media','font':'font','websocket':'raw','other':'raw'}
blk=re.compile(r'^\|\|([a-z0-9][a-z0-9.-]*\.[a-z]{2,})((?:\^\*)?/[^$^|]*)?\^?(?:\$(.*))?$')
def bloqueos(files):
    d={}
    for f in files:
        for l in open(f,encoding='utf-8'):
            m=blk.match(l.strip())
            if not m: continue
            h=m.group(1); ruta=m.group(2) or ''
            if re.match(r'^[0-9.]+$',h): continue
            if ruta.startswith('^*'): ruta='/*'+ruta[3:]
            ruta=re.sub(r'\*+','*',ruta).rstrip('*')
            if ' ' in ruta or ruta=='/': ruta=ruta.strip('/')
            pref=h+(ruta if ruta else '')
            tipos=set(); ok=True
            for o in (m.group(3) or '').split(','):
                o=o.strip()
                if not o or o=='third-party' or o=='3p': continue
                if o in TIPOS: tipos.add(TIPOS[o])
                else: ok=False
            if not ok: continue
            if pref in d and (not d[pref] or not tipos): d[pref]=set()
            elif pref in d: d[pref]|=tipos
            else: d[pref]=tipos
    return d
def podar(d):
    out={}
    for h,t in d.items():
        hh=h.split('/')[0]
        if '/' in h and hh in d and not d[hh]: continue   # ya se bloquea todo el host
        p=hh.split('.')
        if any('.'.join(p[i:]) in d and not d['.'.join(p[i:])] for i in range(1,len(p)-1)): continue
        out[h]=t
    return out
alw=re.compile(r'^@@\|\|([a-z0-9][a-z0-9.-]*\.[a-z]{2,})([^$]*)(?:\$(.*))?$')
def permisos(files,hosts):
    out=[]
    hosts={x.split('/')[0] for x in hosts}
    def bloqueado(h):
        p=h.split('.'); return any('.'.join(p[i:]) in hosts for i in range(0,len(p)-1))
    for f in files:
        for l in open(f,encoding='utf-8'):
            m=alw.match(l.strip())
            if not m: continue
            h,resto,ops=m.group(1),m.group(2),m.group(3) or ''
            if not bloqueado(h): continue
            resto=resto.replace('^','*').rstrip('|')
            resto=re.sub(r'\*+','*',resto)
            if resto.startswith('/'): resto=resto[1:]
            if resto=='*': resto=''   # cualquier ruta
            if ' ' in resto or '|' in resto: continue
            sitios=[]
            for o in ops.split(','):
                if o.startswith('domain='):
                    sitios=[x for x in o[7:].split('|') if x and not x.startswith('~') and re.match(r'^[a-z0-9.-]+\.[a-z]{2,}$',x)]
                    if not sitios: sitios=None
            if sitios is None: continue
            pref=h+('/'+resto if resto else '')
            out.append('@ '+pref+(' '+'|'.join(sitios) if sitios else ''))
    return sorted(set(out))
def escribir(path,titulo,fuentes,d,perm,commit):
    with open(path,'w') as o:
        o.write(f'# {titulo} para el Navegador de Alma (Alma/BloqueoReglas.swift, Bloqueo.swift).\n')
        o.write('# Sacado de EasyList/EasyPrivacy (https://easylist.to, https://github.com/easylist/easylist), commit '+commit+'.\n')
        o.write('# Licencia: EasyList y EasyPrivacy tienen doble licencia, GPLv3 o Creative Commons Attribution-ShareAlike 3.0.\n')
        o.write('# Este archivo es una adaptación (solo dominios y excepciones) y se reparte bajo CC BY-SA 3.0:\n')
        o.write('# https://creativecommons.org/licenses/by-sa/3.0/ . Créditos: los autores de EasyList (The EasyList authors).\n')
        o.write('# Fuentes: '+', '.join(fuentes)+'\n')
        o.write('# Formato: «host[/ruta]» bloquea lo de terceros · «host[/ruta] tipo1,tipo2» solo esos tipos · «@ prefijo [sitio1|sitio2]» excepción.\n')
        for h in sorted(d): o.write(h+((' '+','.join(sorted(d[h]))) if d[h] else '')+'\n')
        for p in perm: o.write(p+'\n')
commit=sys.argv[1]
E='easylist/easyprivacy/'
fp=['easyprivacy_thirdparty.txt','easyprivacy_thirdparty_international.txt','easyprivacy_trackingservers.txt','easyprivacy_trackingservers_general.txt','easyprivacy_trackingservers_thirdparty.txt','easyprivacy_trackingservers_international.txt','easyprivacy_trackingservers_mining.txt','easyprivacy_trackingservers_notifications.txt']
priv=podar(bloqueos([E+f for f in fp]))
fa=['easylist_adservers.txt','easylist_thirdparty.txt']
ads=podar(bloqueos(['easylist/easylist/'+f for f in fa]))
ads={h:t for h,t in ads.items() if h not in priv and not any('.'.join(h.split('/')[0].split('.')[i:]) in priv and not priv['.'.join(h.split('/')[0].split('.')[i:])] for i in range(0 if '/' in h else 1,len(h.split('/')[0].split('.'))-1))}
pp=permisos([E+'easyprivacy_allowlist.txt',E+'easyprivacy_allowlist_international.txt'],set(priv))
pa=permisos(sorted(glob.glob('easylist/easylist/easylist_allowlist*.txt')),set(ads))
print(len(priv),len(pp),len(ads),len(pa),file=sys.stderr)
escribir(sys.argv[2],'Rastreadores (EasyPrivacy)',['easyprivacy/'+f for f in fp]+['easyprivacy/easyprivacy_allowlist*.txt'],priv,pp,commit)
escribir(sys.argv[3],'Anuncios (EasyList, servidores de anuncios)',['easylist/'+f for f in fa]+['easylist/easylist_allowlist*.txt'],ads,pa,commit)
