import re, subprocess, time, xml.etree.ElementTree as ET
from pathlib import Path

pkg='com.example.alarm_clock'
out=Path('evidence')
out.mkdir(exist_ok=True)
def run(*args):
    return subprocess.check_output(args,timeout=50).decode().strip()
def shell(*args):
    return run('adb','shell',*args)
def nodes():
    # UiAutomator may give an empty hierarchy while a window or progress is changing.
    for _ in range(5):
        try:
            shell('rm','-f','/sdcard/update.xml')
            shell('uiautomator','dump','/sdcard/update.xml')
            raw=run('adb','exec-out','cat','/sdcard/update.xml')
            root=ET.fromstring(raw)
            if root.tag=='hierarchy':
                (out/'last-ui.xml').write_text(raw)
                return list(root.iter('node'))
        except (ET.ParseError, subprocess.CalledProcessError, subprocess.TimeoutExpired):
            pass
        time.sleep(1)
    return []
def find(labels,scope=None):
    labels=tuple(x.casefold() for x in labels)
    for n in reversed(nodes()):
        if scope and n.get('package') not in scope: continue
        vals=[n.get('text',''),*n.get('content-desc','').splitlines()]
        if any(x.strip().casefold() in labels for x in vals):
            return n
    return None
def press(labels,scope=None,attempts=6):
    if isinstance(labels,str): labels=[labels]
    for _ in range(attempts):
        n=find(labels,scope)
        if n is not None:
            x,y,X,Y=map(int,re.findall(r'\d+',n.get('bounds')))
            if X>x and Y>y:
                shell('input','tap',str((x+X)//2),str((y+Y)//2))
                print('Tapped',labels,flush=True)
                time.sleep(1)
                return True
        time.sleep(.7)
    return False
def scroll_to(label, attempts=12, click=True):
    for _ in range(attempts):
        if click and press(label,[pkg],1): return True
        if not click and find([label],[pkg]) is not None: return True
        shell('input','swipe','338','995','332','760','600')
    return False
def code():
    match=re.search(r'\bversionCode=(\d+)',shell('dumpsys','package',pkg))
    return int(match.group(1)) if match else 0
def capture(label):
    (out/(label+'.png')).write_bytes(subprocess.check_output(['adb','exec-out','screencap','-p'],timeout=15))
try:
    time.sleep(10)
    assert 'Success' in run('adb','install','-g','apk/updater-fixture.apk')
    assert code()==6009, code()
    shell('wm','size','720x1280')
    shell('wm','density','280')
    shell('input','keyevent','224')
    shell('wm','dismiss-keyguard')
    shell('dumpsys','deviceidle','whitelist','+'+pkg)
    shell('cmd','appops','set',pkg,'SCHEDULE_EXACT_ALARM','allow')
    run('adb','logcat','-c')
    shell('am','start','-W','-n',pkg+'/.MainActivity')
    assert press('添加闹钟',[pkg]),'Fixture alarm editor inaccessible'
    assert press('一次性 · 响铃一次',[pkg])
    assert press('每天 · 周一至周日',[pkg])
    assert scroll_to('保存'), 'Could not save the test alarm'
    assert press('设置',[pkg]), 'Could not open settings'
    assert scroll_to('检查更新'), 'Cannot find updater entry'
    assert press('下载 APK',[pkg],25),'Stable GitHub release not offered'
    capture('01-downloading')
    # Download is explicit. Wait until the SHA/identity/signer-verified client enables install.
    for _ in range(45):
        if find(['APK 下载地址未通过官方来源检查。','APK 文件损坏或摘要不符，请重新下载。','无法连接 GitHub，请检查网络后重试。'],[pkg]) is not None:
            raise AssertionError('Updater reached a terminal error; see last-ui.xml')
        n=find(['安装更新'],[pkg])
        if n is not None and n.get('enabled')=='true': break
        time.sleep(2)
    else: raise AssertionError('Downloaded release did not become installable')
    capture('02-verified')
    assert press('安装更新',[pkg]), 'The verified APK installation action was inaccessible'
    if press('打开安装授权设置',[pkg],2):
        capture('03-permission-explanation')
        assert press(['Allow from this source'],['com.android.settings'],5),'Unknown app install setting did not open'
        shell('input','keyevent','4')
        assert press('安装更新',[pkg]), 'Could not retry install after granting source permission'
    installer=['com.android.packageinstaller','com.google.android.packageinstaller','com.android.permissioncontroller','android']
    capture('04-system-confirmation')
    assert press(['Install','Update','安装','更新'],installer,10),'Could not find Android system confirmation'
    for _ in range(35):
        if code()>6009: break
        time.sleep(1)
    assert code()==6011, f'Expected official 2.0.9 x86_64 code 6011; got {code()}'
    print('UPDATER: system accepted version',code(),flush=True)
    shell('am','start','-W','-n',pkg+'/.MainActivity')
    assert find(['07:00'],[pkg]) is not None or '07:00' in (out/'last-ui.xml').read_text(), 'Existing scheduled alarm not visible after upgrade'
    capture('05-alarm-preserved')
    print('UPDATER PASS: downloaded official release through the app, completed Android confirmation and retained the existing alarm.')
finally:
    try:
        capture('finally')
        (out/'device-log.txt').write_text(run('adb','logcat','-d','-v','threadtime','flutter:V','AndroidRuntime:E','ActivityTaskManager:I','PackageInstaller:I','*:S'))
        print((out/'device-log.txt').read_text()[-16000:])
    except (subprocess.CalledProcessError,subprocess.TimeoutExpired) as error:
        (out/'adb-failure.txt').write_text(str(error))
