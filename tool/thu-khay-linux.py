#!/usr/bin/env python3
"""Chạy bản Linux thật với một khay và một cổng chụp màn hình giả, rồi bấm thử như người dùng.

    dbus-run-session -- xvfb-run -a -s "-screen 0 1400x1000x24" python3 tool/thu-khay-linux.py <ứng dụng> [<bản dựng từ integration_test/linux_screen.dart> <ảnh mã QR>]

Cần xdotool, python3-gi, python3-dbus và gir1.2-gtk-3.0. Dữ liệu nằm trong thư mục tạm, không đụng tới kho thật.
"""
import ctypes, json, os, subprocess, sys, tempfile, time

import dbus, dbus.service
import gi
gi.require_version('Gtk', '3.0')
gi.require_version('Gdk', '3.0')
gi.require_version('GdkPixbuf', '2.0')
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk

app, home = os.path.abspath(sys.argv[1]), tempfile.mkdtemp(prefix='htc-khay-')
APP, ITEM, MENU = 'vn.hitechcloud.authenticator', 'org.kde.StatusNotifierItem', 'com.canonical.dbusmenu'
DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
loop, items, notices, shots, layouts = GLib.MainLoop(), [], [], [], []


class Watcher(dbus.service.Object):
    @dbus.service.method('org.kde.StatusNotifierWatcher', in_signature='s', sender_keyword='sender')
    def RegisterStatusNotifierItem(self, service, sender=None):
        items.append((str(service), sender))


class Portal(dbus.service.Object):
    """Trả lời như xdg-desktop-portal: đưa đường dẫn một tệp ảnh qua tín hiệu Response."""
    answer = None

    @dbus.service.method('org.freedesktop.portal.Screenshot', in_signature='sa{sv}', out_signature='o', sender_keyword='sender')
    def Screenshot(self, parent, options, sender=None):
        path = '/org/freedesktop/portal/desktop/request/%s/%s' % (sender[1:].replace('.', '_'), options['handle_token'])
        shots.append(path)
        code, details = (1, {}) if self.answer is None else (0, {'uri': 'file://' + self.answer})
        GLib.timeout_add(50, lambda: Request(bus, path).Response(code, dbus.Dictionary(details, signature='sv')))
        return dbus.ObjectPath(path)


class Request(dbus.service.Object):
    @dbus.service.signal('org.freedesktop.portal.Request', signature='ua{sv}')
    def Response(self, code, details):
        pass


class Notices(dbus.service.Object):
    @dbus.service.method('org.freedesktop.Notifications', in_signature='susssasa{sv}i', out_signature='u')
    def Notify(self, name, replaces, icon, title, body, actions, hints, timeout):
        notices.append(str(body))
        return 1

    @dbus.service.method('org.freedesktop.Notifications', out_signature='as')
    def GetCapabilities(self):
        return ['body']

    @dbus.service.method('org.freedesktop.Notifications', in_signature='u')
    def CloseNotification(self, n):
        pass


def wait(test, what, seconds=20):
    end = time.time() + seconds
    while time.time() < end:
        while loop.get_context().iteration(False):
            pass
        value = test()
        if value:
            print('dat  ' + what, flush=True)
            return value
        time.sleep(.05)
    print('HONG ' + what, main.poll(), flush=True)
    main.kill()
    sys.exit(1)


def windows():
    """Tên các cửa sổ đang hiện của ứng dụng."""
    return subprocess.run(['xdotool', 'search', '--onlyvisible', '--name', '^HiTechCloud 2FA$'], capture_output=True, text=True).stdout.split()


def close(window):
    """Như bấm nút đóng: gửi WM_DELETE_WINDOW, vì màn hình ảo không có trình quản lý cửa sổ."""
    class Message(ctypes.Structure):
        _fields_ = [('type', ctypes.c_int), ('serial', ctypes.c_ulong), ('sent', ctypes.c_int), ('display', ctypes.c_void_p),
                    ('window', ctypes.c_ulong), ('kind', ctypes.c_ulong), ('format', ctypes.c_int), ('data', ctypes.c_long * 5), ('pad', ctypes.c_long * 24)]
    x = ctypes.CDLL('libX11.so.6')
    x.XOpenDisplay.restype, x.XInternAtom.restype = ctypes.c_void_p, ctypes.c_ulong
    d = ctypes.c_void_p(x.XOpenDisplay(None))
    atom = lambda name: x.XInternAtom(d, name, 0)
    m = Message(type=33, window=int(window), kind=atom(b'WM_PROTOCOLS'), format=32)
    m.data[0] = atom(b'WM_DELETE_WINDOW')
    x.XSendEvent(d, ctypes.c_ulong(int(window)), 0, 0, ctypes.byref(m))
    x.XCloseDisplay(d)


def settings(**x):
    folder = os.path.join(home, 'data', APP)
    os.makedirs(folder, exist_ok=True)
    json.dump({'language': 'vi', **x}, open(os.path.join(folder, 'settings.json'), 'w'))


def start(*args, **env):
    e = {**os.environ, 'HOME': home, 'XDG_DATA_HOME': home + '/data', 'XDG_CONFIG_HOME': home + '/config', 'GTK_USE_PORTAL': '0', 'LIBGL_ALWAYS_SOFTWARE': '1', **env}
    return subprocess.Popen([app, *args], env=e)


names = [dbus.service.BusName(n, bus) for n in ('org.kde.StatusNotifierWatcher', 'org.freedesktop.portal.Desktop', 'org.freedesktop.Notifications')]
Watcher(bus, '/StatusNotifierWatcher')
portal = Portal(bus, '/org/freedesktop/portal/desktop')
Notices(bus, '/org/freedesktop/Notifications')
settings(tray=True)

main = start('--hidden')
service = wait(lambda: items, 'dang ky voi khay')[0][0]
time.sleep(2)
wait(lambda: not windows(), 'khoi dong cung may: khong bat cua so')
item = dbus.Interface(bus.get_object(service, '/StatusNotifierItem'), dbus.PROPERTIES_IFACE)
props = item.GetAll(ITEM)
w, h, pixels = props['IconPixmap'][0]
wait(lambda: len(pixels) == w * h * 4 and any(pixels), 'bieu tuong o khay co hinh')
menu = dbus.Interface(bus.get_object(service, props['Menu']), MENU)
bus.add_signal_receiver(lambda *a: layouts.append(a), 'LayoutUpdated', MENU)


def labels():
    revision, (root, _, children) = menu.GetLayout(0, -1, [])
    return {str(c[1].get('label', '')): int(c[0]) for c in children}


wait(lambda: 'Thoát' in labels() and 'Quét mã trên màn hình' in labels(), 'bang chon dung ngon ngu')
wait(lambda: len(menu.GetGroupProperties([], [])) == 5, 'hoi thuoc tinh cua ca bang chon')
dbus.Interface(bus.get_object(service, '/StatusNotifierItem'), ITEM).Activate(0, 0)
wait(windows, 'bam bieu tuong: hien cua so')
close(windows()[0])
wait(lambda: not windows(), 'dong cua so chi la an di')
assert main.poll() is None

second = start()
wait(lambda: second.poll() == 0 and windows(), 'mo lan hai: dua cua so cu len')
second = start('hitechcloud-2fa://lock')
wait(lambda: second.poll() == 0, 'chuyen lenh sang ban dang chay')

menu.Event(labels()['Thoát'], 'clicked', '', 0)
wait(lambda: main.poll() == 0, 'thoat tu khay')
wait(lambda: os.path.exists(f'{home}/config/{APP}/window.ini'), 'nho co cua so')

# Chụp màn hình: chương trình thử gọi đúng hàm của ứng dụng rồi ghi mã đọc được ra tệp.
if len(sys.argv) > 2:
    probe, picture = os.path.abspath(sys.argv[2]), os.path.join(home, 'chup.png')
    result = os.path.join(home, 'ket-qua')

    def scan(what, expected, **env):
        if os.path.exists(result):
            os.remove(result)
        global main
        main = subprocess.Popen([probe], env={**os.environ, 'HOME': home, 'XDG_CONFIG_HOME': home + '/config', 'KET_QUA': result, 'LIBGL_ALWAYS_SOFTWARE': '1', **env})
        got = wait(lambda: os.path.exists(result) and open(result).read(), what)
        if not got.startswith(expected):
            sys.exit(f'HONG {what}: {got}')
        if expected == 'otpauth://':
            board = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
            wait(lambda: got.endswith(' 123456') and board.wait_is_target_available(Gdk.Atom.intern('x-kde-passwordManagerHint', False)),
                 'ma chep ra duoc danh dau la mat khau')
        main.kill()
        main.wait()

    qr = sys.argv[3]
    scan('Wayland: nguoi dung tu choi', 'PlatformException(denied', WAYLAND_DISPLAY='khong-co', GDK_BACKEND='x11')
    GdkPixbuf.Pixbuf.new_from_file(qr).savev(picture, 'png', [], [])
    Portal.answer = picture
    scan('Wayland: doc ma tu anh cua cong', 'otpauth://', WAYLAND_DISPLAY='khong-co', GDK_BACKEND='x11')
    wait(lambda: not os.path.exists(picture), 'xoa anh chup sau khi doc')
    window = Gtk.Window(title='trang web')
    window.add(Gtk.Image.new_from_file(qr))
    window.show_all()
    scan('X11: doc ma dang hien tren man hinh', 'otpauth://')
print('xong')
