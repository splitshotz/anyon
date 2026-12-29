#!/usr/bin/env python3
"""kwinshot.py <seconds> <out.png> <command...>: like shot.sh, but on a hidden KDE desktop (KWin), which gives windows its title bars.
Also prints each window's title, place, size and whether KWin draws a title bar for it. Needs kwin_wayland, Xwayland and python-dbus."""
import json,os,shlex,shutil,signal,subprocess,sys,tempfile,time
# Qt 6 QImage::Format values returned by KWin's ScreenShot2.CaptureWorkspace (https://doc.qt.io/qt-6/qimage.html#Format-enum).
_WORD_RGBA = ('bgra' if sys.byteorder == 'little' else 'argb', 4)
_FORMATS = {
    4: _WORD_RGBA,    # Format_RGB32
    5: _WORD_RGBA,    # Format_ARGB32
    6: _WORD_RGBA,    # Format_ARGB32_Premultiplied
    13: ('rgb', 3),   # Format_RGB888
    16: ('rgba', 4),  # Format_RGBX8888
    17: ('rgba', 4),  # Format_RGBA8888
    18: ('rgba', 4),  # Format_RGBA8888_Premultiplied
    29: ('bgr', 3),   # Format_BGR888
}

def save_raw(meta, data, out):
    fmt = int(meta['format'])
    if fmt not in _FORMATS:
        raise ValueError(f'unsupported KWin screenshot format {fmt}')
    magick_fmt, bpp = _FORMATS[fmt]
    w, h, stride = int(meta['width']), int(meta['height']), int(meta['stride'])
    row = w * bpp
    if stride < row or len(data) < stride * h:
        raise ValueError(f'invalid KWin screenshot buffer: {w}x{h} stride={stride} bytes={len(data)} format={fmt}')
    packed = data if stride == row else b''.join(data[y * stride:y * stride + row] for y in range(h))
    subprocess.run(['magick', '-size', f'{w}x{h}', '-depth', '8', f'{magick_fmt}:-', '-alpha', 'off', out], input=packed, check=True)

def main():
    H=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    if os.environ.get('KWINSHOT')!='1': # on a bus of its own, so that nothing reaches the real desktop
        os.execvp('dbus-run-session',['dbus-run-session','--config-file='+H+'/tools/testbus.conf','--','env','KWINSHOT=1','python3',*sys.argv])
    import dbus
    secs,out,cmd=float(sys.argv[1]),os.path.abspath(sys.argv[2]),sys.argv[3:]; T=tempfile.mkdtemp(prefix='kwinshot'); sock=f'kwinshot-{os.getpid()}'; LOG=out.rsplit('.',1)[0]+'.log'
    env={k:v for k,v in os.environ.items() if k not in('WAYLAND_DISPLAY','DISPLAY','HYPRLAND_INSTANCE_SIGNATURE')}
    env.update(XDG_CONFIG_HOME=T,XDG_CACHE_HOME=T,XDG_CURRENT_DESKTOP='KDE',KWIN_SCREENSHOT_NO_PERMISSION_CHECKS='1',QT_LOGGING_RULES='*=false')
    # KWin starts this file in its session: it becomes the program
    open(T+'/run','w').write(f'#!/bin/sh\nunset WAYLAND_DISPLAY; exec {shlex.join(cmd)} >{T}/app.log 2>&1\n'); os.chmod(T+'/run',0o755)
    k=subprocess.Popen(['kwin_wayland','--virtual','--xwayland','--no-lockscreen','--no-global-shortcuts','--width','1280','--height','900','--socket',sock,'--exit-with-session',T+'/run'],
        env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True)
    try:
        time.sleep(secs)
        if k.poll() is not None: sys.exit('the program ended early: see '+LOG)
        bus=dbus.SessionBus(); r,w=os.pipe()
        m=dbus.Interface(bus.get_object('org.kde.KWin','/org/kde/KWin/ScreenShot2'),'org.kde.KWin.ScreenShot2').CaptureWorkspace({'include-cursor':False},dbus.types.UnixFd(w)); os.close(w)
        data=b''
        try:
            while b:=os.read(r,1<<20): data+=b
        finally:
            os.close(r)
        save_raw(m,data,out)
        js=T+'/w.js'; open(js,'w').write('var r=[];workspace.windowList().forEach(function(w){if(w.normalWindow||w.dialog)r.push({title:w.caption,title_bar:!w.noBorder&&w.frameGeometry.height>w.clientGeometry.height,x:w.frameGeometry.x,y:w.frameGeometry.y,w:w.frameGeometry.width,h:w.frameGeometry.height})});callDBus("anyon.kwinshot","/","anyon.kwinshot","Put",JSON.stringify(r));')
        import dbus.service,dbus.mainloop.glib; from gi.repository import GLib
        dbus.mainloop.glib.DBusGMainLoop(set_as_default=True); b2=dbus.bus.BusConnection(os.environ['DBUS_SESSION_BUS_ADDRESS']); loop=GLib.MainLoop()
        class O(dbus.service.Object):
            @dbus.service.method('anyon.kwinshot',in_signature='s')
            def Put(self,s):
                for x in json.loads(s): print(json.dumps(x,ensure_ascii=False))
                loop.quit()
        n=dbus.service.BusName('anyon.kwinshot',b2); o=O(b2,'/'); s=dbus.Interface(b2.get_object('org.kde.KWin','/Scripting'),'org.kde.kwin.Scripting')
        i=s.loadScript(js); dbus.Interface(b2.get_object('org.kde.KWin',f'/Scripting/Script{i}'),'org.kde.kwin.Script').run(ignore_reply=True); GLib.timeout_add(3000,loop.quit); loop.run()
    finally:
        if os.path.exists(T+'/app.log'): shutil.move(T+'/app.log',LOG)
        if k.poll() is None: os.killpg(k.pid,signal.SIGTERM)
        try: k.wait(8)
        except subprocess.TimeoutExpired: os.killpg(k.pid,signal.SIGKILL)
        shutil.rmtree(T,ignore_errors=True)

if __name__ == '__main__':
    main()
