"""Exercise real application UI and Android install confirmation using fixture APKs."""

import hashlib
import importlib
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread

ui = importlib.import_module('updater-candidate-2012')
future = Path('apk/future.apk').read_bytes()
sha256 = hashlib.sha256(future).hexdigest()
bad_digest = True
requests = []

class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        requests.append(self.path)
        if self.path == '/latest':
            body = json.dumps({
                'draft': False,
                'prerelease': False,
                'tag_name': 'v2.0.11+2013',
                'assets': [{
                    'name': 'app-x86_64-release.apk',
                    'state': 'uploaded',
                    'size': len(future),
                    'digest': 'sha256:' + ('0' * 64 if bad_digest else sha256),
                    'browser_download_url': 'https://github.com/JOJO-5/NonStopPony/releases/download/v2.0.11%2B2013/app-x86_64-release.apk',
                }],
            }).encode()
        elif self.path == '/future.apk':
            body = future
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

def main():
    global bad_digest
    ui.run('adb','reverse','tcp:8765','tcp:8765')
    assert 'Success' in ui.run('adb','install','-g','apk/fixture.apk')
    assert ui.code()==6012
    ui.shell('wm','size','720x1280')
    ui.shell('wm','density','280')
    ui.shell('dumpsys','deviceidle','whitelist','+'+ui.pkg)
    ui.home()
    assert ui.press('设置',[ui.pkg])
    assert ui.scroll_to('检查更新')
    assert ui.press('下载 APK',[ui.pkg],15), 'Future APK not offered'
    bad = 'APK 文件损坏或摘要不符，请重新下载。'
    assert ui.press(bad,[ui.pkg],18), 'Native hash check failed to reject intentionally wrong digest'
    assert ui.find(['安装更新'],[ui.pkg]) is None
    ui.capture('01-digest-rejected')
    bad_digest = False
    assert ui.press('检查更新',[ui.pkg]), 'Retry action inaccessible'
    assert ui.press('下载 APK',[ui.pkg],12)
    assert ui.press('安装更新',[ui.pkg],24), 'Same-package/signer/ABI-verified APK not offered'
    assert ui.press('打开安装授权设置',[ui.pkg],10)
    assert ui.press(['Allow from this source'],['com.android.settings'],10)
    ui.shell('input','keyevent','4')
    assert ui.press('安装更新',[ui.pkg],12)
    installer=['com.android.packageinstaller','com.google.android.packageinstaller','com.android.permissioncontroller']
    assert ui.press(['Cancel','取消'],installer,15), 'Android did not show its install confirmation'
    assert ui.press('已取消安装，可再次安装。',[ui.pkg],10)
    assert ui.code()==6012
    ui.capture('02-cancelled')
    assert ui.press('安装更新',[ui.pkg])
    ui.capture('03-system-retry')
    assert ui.press(['Update','Install','更新','安装'],installer,15)
    for _ in range(30):
        if ui.code()==6013: break
        ui.time.sleep(1)
    assert ui.code()==6013
    print('Fixture passed: rejected invalid SHA, checked and downloaded verified APK, authorized source, cancelled and retried standard installation.')
    print('Fixture requests:', requests)

with ThreadingHTTPServer(('127.0.0.1',8765),Fixture) as server:
    Thread(target=server.serve_forever,daemon=True).start()
    try:
        main()
    finally:
        ui.capture('finally')
        (ui.out/'fixture-log.txt').write_text(ui.run(
            'adb','logcat','-d','-v','threadtime','flutter:I','AndroidRuntime:E','ActivityTaskManager:I','*:S'))
