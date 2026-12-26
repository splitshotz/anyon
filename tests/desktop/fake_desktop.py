"""fake_desktop.py <command...>: on the message bus it is started on, take the desktop's place for notifications and links, run
the command and print what arrives. Nothing reaches the real desktop."""
import subprocess, sys
from gi.repository import Gio, GLib
N = '''<node><interface name="org.freedesktop.Notifications">
<method name="Notify"><arg type="s" direction="in"/><arg type="u" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="as" direction="in"/><arg type="a{sv}" direction="in"/><arg type="i" direction="in"/><arg type="u" direction="out"/></method>
<method name="CloseNotification"><arg type="u" direction="in"/></method>
<method name="GetCapabilities"><arg type="as" direction="out"/></method>
<method name="GetServerInformation"><arg type="s" direction="out"/><arg type="s" direction="out"/><arg type="s" direction="out"/><arg type="s" direction="out"/></method>
</interface></node>'''
O = '''<node><interface name="org.freedesktop.portal.OpenURI">
<method name="OpenURI"><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{sv}" direction="in"/><arg type="o" direction="out"/></method>
<property name="version" type="u" access="read"/></interface></node>'''
bus = Gio.bus_get_sync(Gio.BusType.SESSION); loop = GLib.MainLoop(); n = 0
def call(c, sender, path, iface, method, args, inv):
    global n
    print("DESKTOP", method, args.print_(False), flush=True)
    r = {"GetCapabilities": lambda: GLib.Variant("(as)", (["body", "actions"],)), "GetServerInformation": lambda: GLib.Variant("(ssss)", ("fake", "anyon", "1", "1.2")),
         "OpenURI": lambda: GLib.Variant("(o)", ("/org/freedesktop/portal/desktop/request/1",)), "CloseNotification": lambda: None}
    if method == "Notify": n += 1; inv.return_value(GLib.Variant("(u)", (n,)))
    else: inv.return_value(r[method]())
    for word, scheme in (("/dark", 1), ("/light", 2)):
        if method == "OpenURI" and args.unpack()[1].endswith(word):
            bus.emit_signal(None, "/org/freedesktop/portal/desktop", "org.freedesktop.portal.Settings", "SettingChanged",
                            GLib.Variant("(ssv)", ("org.freedesktop.appearance", "color-scheme", GLib.Variant("u", scheme))))
def prop(*a): return GLib.Variant("u", 4)
bus.register_object("/org/freedesktop/Notifications", Gio.DBusNodeInfo.new_for_xml(N).interfaces[0], call, None, None)
bus.register_object("/org/freedesktop/portal/desktop", Gio.DBusNodeInfo.new_for_xml(O).interfaces[0], call, prop, None)
for name in ("org.freedesktop.Notifications", "org.freedesktop.portal.Desktop"): Gio.bus_own_name_on_connection(bus, name, 0, None, None)
def start():
    p = subprocess.Popen(sys.argv[1:]); GLib.child_watch_add(GLib.PRIORITY_DEFAULT, p.pid, lambda *a: GLib.timeout_add(300, loop.quit))
GLib.idle_add(start); loop.run()
