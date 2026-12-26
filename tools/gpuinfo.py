"""gpuinfo.py <port> [seconds]: ask a running Chromium/Electron app (started with --remote-debugging-port) which GPU path it uses"""
import sys,json,socket,base64,os,struct,time,urllib.request
port=int(sys.argv[1]); end=time.time()+float(sys.argv[2] if len(sys.argv)>2 else 25)
while 1:
    try: u=json.load(urllib.request.urlopen(f'http://127.0.0.1:{port}/json/version',timeout=2))['webSocketDebuggerUrl']; break
    except Exception as e:
        if time.time()>end: sys.exit(f'no answer: {e}')
        time.sleep(.5)
time.sleep(4)
s=socket.create_connection(('127.0.0.1',port),10); s.sendall(f"GET {u.split(str(port),1)[1]} HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: {base64.b64encode(os.urandom(16)).decode()}\r\nSec-WebSocket-Version: 13\r\n\r\n".encode())
f=s.makefile('rb')
while f.readline().strip(): pass
m=json.dumps({'id':1,'method':'SystemInfo.getInfo'}).encode(); k=os.urandom(4)
s.sendall(bytes([0x81,0x80|len(m)])+k+bytes(c^k[i%4] for i,c in enumerate(m)))
b=b''
while 1:
    h=f.read(2); n=h[1]&127
    if n==126: n=struct.unpack('>H',f.read(2))[0]
    elif n==127: n=struct.unpack('>Q',f.read(8))[0]
    b+=f.read(n)
    if h[0]&0x80: break
g=json.loads(b)['result']['gpu']; a=g.get('auxAttributes',{})
print('devices',[(hex(int(d['vendorId'])),hex(int(d['deviceId'])),d.get('deviceString','')) for d in g['devices']])
for x in ('glRenderer','glVendor','glVersion','skiaBackendType','softwareRendering','sandboxed','passthroughCmdDecoder'): print(' ',x,'=',a.get(x))
print('  features',{k:v for k,v in g.get('featureStatus',{}).items() if k in('gpu_compositing','webgl','rasterization','webgpu','skia_graphite','video_decode')})
