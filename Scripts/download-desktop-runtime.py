#!/usr/bin/env python3
"""Download pinned Electron archives in resumable ranges; verify upstream SHA-256."""
import concurrent.futures, hashlib, json, pathlib, re, subprocess, sys, time, urllib.request
root=pathlib.Path(__file__).resolve().parent.parent
version=json.loads((root/'Desktop/package.json').read_text())['devDependencies']['electron']
checks=json.loads((root/'Desktop/node_modules/electron/checksums.json').read_text())
out=root/'Build/ElectronArchives';out.mkdir(parents=True,exist_ok=True)
targets=sys.argv[1:] or ['win32-x64','darwin-arm64','darwin-x64']
def digest(file):
    value=hashlib.sha256()
    with file.open("rb") as source:
        while chunk:=source.read(1024*1024):value.update(chunk)
    return value.hexdigest()
def download(target):
    name=f'electron-v{version}-{target}.zip';dest=out/name
    expected=checks[name]
    if dest.exists() and digest(dest)==expected:return print('Verified cached '+name,flush=True)
    url=f'https://github.com/electron/electron/releases/download/v{version}/{name}'
    # Resolve the signed release-asset URL once. Each part gets an independent resumable file.
    with urllib.request.urlopen(urllib.request.Request(url,method='HEAD'),timeout=60) as response:
        resolved=response.url;size=int(response.headers['Content-Length'])
    parts=out/(name+'.parts');parts.mkdir(exist_ok=True);step=4*1024*1024
    def part(index):
        start=index*step;end=min(size,start+step)-1;file=parts/str(index)
        for attempt in range(5):
            have=file.stat().st_size if file.exists() else 0
            if have==end-start+1:return
            if have>end-start+1:raise RuntimeError('Invalid range size')
            request=urllib.request.Request(resolved,headers={'Range':f'bytes={start+have}-{end}'})
            try:
                with urllib.request.urlopen(request,timeout=45) as response:
                    if response.status!=206 or not response.headers.get('Content-Range','').startswith(f'bytes {start+have}-{end}/'):raise RuntimeError('Server did not honor range')
                    with file.open('ab') as sink:
                        while chunk:=response.read(128*1024):sink.write(chunk)
                if file.stat().st_size==end-start+1:return
            except Exception:
                if attempt==4:raise
                time.sleep(2)
        raise RuntimeError('Incomplete range')
    with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
        for i,_ in enumerate(pool.map(part,range((size+step-1)//step)),1):print(f'{target}: {min(i*step,size)}/{size} bytes',flush=True)
    with dest.open('wb') as sink:
        for i in range((size+step-1)//step):sink.write((parts/str(i)).read_bytes())
    if digest(dest)!=expected:raise RuntimeError('Runtime checksum mismatch')
    print('Verified '+name,flush=True)
for target in targets:download(target)
