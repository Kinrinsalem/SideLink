#!/usr/bin/env python3
"""Exercise production Swift, Java and C# protocol code on a single development machine."""
import os, subprocess, time, pathlib, hashlib, select, socket
root=pathlib.Path(__file__).resolve().parent.parent
os.chdir(root)
java=os.environ.get('JAVA_HOME','/Applications/Android Studio.app/Contents/jbr/Contents/Home')+'/bin/java'
dotnet=os.environ.get('DOTNET_BIN','dotnet')
j=[java,'-cp','Build/CrossPlatform/java:Build/Dependencies/*','Interop']
d=[dotnet,'Tests/CrossPlatform/DotNet/bin/Debug/net10.0/Interop.dll']
s=['Build/CrossPlatform/swift-interop']
expected=hashlib.pbkdf2_hmac('sha256',b'K7M4QX',b'SideLink-pairing-v2',200000).hex()
for command in [j,d]:
    result=subprocess.check_output(command,text=True,timeout=30)
    assert 'KDF='+expected in result
    print(result,flush=True)
def pair(server,client):
    with socket.socket() as available:
        available.bind(('127.0.0.1',0));port=str(available.getsockname()[1])
    server=server+[port];client=client+[port]
    process=subprocess.Popen(server,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,bufsize=0)
    try:
        start=time.monotonic(); buffered=b''
        # Server readiness appears on stdout; no fixed delay makes test order deterministic.
        while True:
            if time.monotonic()-start>20: raise RuntimeError('Server did not become ready')
            ready,_,_=select.select([process.stdout],[],[],1)
            if not ready: continue
            chunk=os.read(process.stdout.fileno(),4096);buffered+=chunk;print(chunk.decode(),end='',flush=True)
            if b'READY\n' in buffered:break
            if process.poll() is not None:raise RuntimeError('Server exited before listening')
        result=subprocess.run(client,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30)
        print(result.stdout,flush=True);assert result.returncode==0
        output=process.communicate(timeout=15)[0].decode();print(output,flush=True);assert process.returncode==0
        assert 'PASS' in output
    finally:
        if process.poll() is None:process.kill();process.wait()
pair(j+['serve'],s)
pair(j+['serve'],d+['client'])
pair(s+['server'],d+['client'])
pair(j+['serve'],d+['usbclient'])
pair(j+['reject'],d+['reject'])
print('PASS all cross-platform interoperability checks')
