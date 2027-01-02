# -*- coding: utf-8 -*-
"""Build Windynamic release packages (x64 + ARM64 experimental) as deterministic zip files."""
import io
import json
import os
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FORBIDDEN = {'config/settings.json', 'config/settings.json.bak', 'config/settings.json.bad'}

INCLUDE_ROOT = ['README.md', 'version.json', 'Windynamic.ps1', 'Windynamic.cmd', 'Windynamic.vbs']
INCLUDE_DIRS = {
    'config': ['settings.example.json'],
    'docs': ['COMPARE.md'],
    'modules': None,  # all .ps1
    'tests': ['lint.ps1', 'selftest.ps1', 'render_test.ps1'],
    'assets': ['brand-blade.png', 'brand-phantalcon.png', 'windynamic-256.png', 'windynamic-512.miora',
               'windynamic-512.png', 'windynamic-tray.ico', 'windynamic.ico', 'windynamic.png', 'windynamic.svg'],
    'tools': ['make_logo.py', 'make_brand_assets.py'],
}

ARM_NOTICE = """Windynamic ARM64 实验版（windynamic.pages.dev）

本压缩包面向 Windows on ARM（ARM64 / ARM64EC）设备，程序代码与 x64 版完全一致（PowerShell 5.1 + WinForms，零外部依赖）。

⚠ 重要免责声明：ARM64 版本仅为架构适配构建（已加入架构识别、ARM64 更新通道与实验版提示），但未在真实 ARM64 设备上完成实机测试。
在 ARM64 设备上运行本版本可能遇到兼容性问题、功能异常或界面显示问题，使用本版本需要自行承担相应后果。
遇到问题时请回退到标准版（Windynamic.zip）并向项目仓库反馈。

启动方式：双击 Windynamic.cmd，或 wscript.exe Windynamic.vbs（无控制台窗口）。
需要：Windows 10/11（ARM64）自带的 PowerShell 5.1。
"""


def collect():
    files = []
    for name in INCLUDE_ROOT:
        p = os.path.join(ROOT, name)
        if os.path.isfile(p):
            files.append((name.replace(os.path.sep, '/'), p))
    for d, explicit in INCLUDE_DIRS.items():
        dp = os.path.join(ROOT, d)
        if not os.path.isdir(dp):
            continue
        if explicit is None:
            for name in sorted(os.listdir(dp)):
                if name.lower().endswith('.ps1'):
                    files.append((d + '/' + name, os.path.join(dp, name)))
        else:
            for name in explicit:
                p = os.path.join(dp, name)
                if os.path.isfile(p):
                    files.append((d + '/' + name, p))
    return files


def stamp_from_version():
    with io.open(os.path.join(ROOT, 'version.json'), 'r', encoding='utf-8-sig') as fh:
        v = json.load(fh)['version']
    # 2027.0101.1400 -> (2027, 1, 1, 14, 0, 0)
    y, md, hm = v.split('.')
    return (int(y), int(md[:2]), int(md[2:]), int(hm[:2]), int(hm[2:]), 0)


def build(out_name, extra=None):
    out_path = os.path.join(ROOT, out_name)
    files = collect()
    if extra:
        files = files + extra
    seen = set()
    clash = {arc for arc, _ in files} & FORBIDDEN
    if clash:
        raise RuntimeError('refuse to package real user config: %s' % sorted(clash))
    stamp = stamp_from_version()
    with zipfile.ZipFile(out_path, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for arc, src in files:
            if arc in seen:
                continue
            seen.add(arc)
            with open(src, 'rb') as fh:
                data = fh.read()
            zi = zipfile.ZipInfo(arc, date_time=stamp)
            zi.external_attr = 0o644 << 16
            zi.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(zi, data)
    print('%s -> %d files, %d bytes' % (out_name, len(seen), os.path.getsize(out_path)))


def main():
    build('Windynamic.zip')
    tmp = os.path.join(ROOT, 'tools', '_arm_notice.txt')
    with io.open(tmp, 'w', encoding='utf-8-sig', newline='\r\n') as f:
        f.write(ARM_NOTICE)
    try:
        build('Windynamic-arm64.zip', [('ARM64-NOTICE.txt', tmp)])
    finally:
        try:
            os.remove(tmp)
        except OSError:
            pass


if __name__ == '__main__':
    main()
