import sys,json,urllib.request,hashlib,zipfile,io,os,re
out,major=sys.argv[1],sys.argv[2]
get=lambda u:urllib.request.urlopen(u,timeout=120).read()
url={'17':'https://aka.ms/vs/17/release/channel','18':'https://aka.ms/vs/18/stable/channel'}[major]
ch=json.loads(get(url))
m=[i for i in ch['channelItems'] if i['type']=='Manifest'][0]
man=json.loads(get(m['payloads'][0]['url']))
ids={}
for p in man['packages']: ids.setdefault(p['id'].lower(),[]).append(p)
vs=sorted({tuple(map(int,x.group(1).split('.'))) for i in ids if (x:=re.match(r'microsoft\.vc\.([\d.]+)\.crt\.headers\.base$',i))})
print('versions',vs)
v='.'.join('%02d'%x if n else str(x) for n,x in enumerate(vs[-1]))
for s in ('crt.headers.base','crt.x64.desktop.base','crt.x64.store.base'):
    key=f'microsoft.vc.{v}.{s}'
    if key not in ids: print('absent',key,[i for i in ids if i.startswith(f'microsoft.vc.{v}.crt')][:20]); continue
    for pl in ids[key][0]['payloads']:
        d=get(pl['url']); assert hashlib.sha256(d).hexdigest()==pl['sha256'].lower()
        z=zipfile.ZipFile(io.BytesIO(d))
        for n in z.namelist():
            if n.startswith('Contents/') and not n.endswith('/'):
                t=os.path.join(out,*urllib.request.unquote(n).split('/')[1:]); assert '..' not in t.split(os.sep)
                os.makedirs(os.path.dirname(t),exist_ok=True); open(t,'wb').write(z.read(n))
        print(key,len(d))
