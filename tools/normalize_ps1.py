# -*- coding: utf-8 -*-
"""Normalize every .ps1 under the Windynamic project to UTF-8 BOM + CRLF (PowerShell 5.1 safe)."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    count = 0
    for base, dirs, files in os.walk(ROOT):
        for name in files:
            if not name.lower().endswith('.ps1'):
                continue
            path = os.path.join(base, name)
            with open(path, 'rb') as fh:
                raw = fh.read()
            if raw.startswith(b'\xef\xbb\xbf'):
                raw = raw[3:]
            text = raw.decode('utf-8', errors='replace')
            text = text.replace('\r\n', '\n').replace('\r', '\n').replace('\n', '\r\n')
            with open(path, 'wb') as fh:
                fh.write(b'\xef\xbb\xbf' + text.encode('utf-8'))
            count += 1
    print('normalized %d ps1 files' % count)


if __name__ == '__main__':
    main()
