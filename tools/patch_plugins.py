#!/usr/bin/env python3
"""Patches Flutter Android plugin build files to upgrade compileSdk/targetSdk to 36."""
import json
import os
import pathlib
import re


def patch_pub_cache():
    # Collect plugin paths from Flutter's generated plugin manifests
    plugin_dirs = []

    f_deps = pathlib.Path('.flutter-plugins-dependencies')
    if f_deps.exists():
        try:
            data = json.loads(f_deps.read_text(encoding='utf-8'))
            for p in data.get('plugins', {}).get('android', []):
                if 'path' in p:
                    plugin_dirs.append(pathlib.Path(p['path']))
        except Exception as e:
            print(f'Warning reading {f_deps}: {e}')

    f_plugins = pathlib.Path('.flutter-plugins')
    if f_plugins.exists():
        try:
            for line in f_plugins.read_text(encoding='utf-8').splitlines():
                if '=' in line:
                    plugin_dirs.append(pathlib.Path(line.split('=', 1)[1].strip()))
        except Exception as e:
            print(f'Warning reading {f_plugins}: {e}')

    if not plugin_dirs:
        candidates = [
            pathlib.Path.home() / '.pub-cache',
            pathlib.Path.home() / 'AppData/Local/Pub/Cache',
        ]
        pub_cache = os.environ.get('PUB_CACHE', '').strip()
        if pub_cache:
            candidates.insert(0, pathlib.Path(pub_cache))
        plugin_dirs.extend(r for r in candidates if r.exists())

    patched = 0
    checked_files = set()

    for base in plugin_dirs:
        if not base.exists():
            continue
        print(f'Scanning plugin/cache path: {base}')
        for g in base.rglob('*build.gradle*'):
            resolved = str(g.resolve())
            if resolved in checked_files:
                continue
            checked_files.add(resolved)
            try:
                txt = g.read_text(encoding='utf-8', errors='ignore')
                new_txt = txt
                new_txt = re.sub(r'compileSdk(Version)?\s+([0-9]{2})', r'compileSdkVersion 36', new_txt)
                new_txt = re.sub(r'compileSdk(Version)?\s*=\s*([0-9]{2})', r'compileSdk = 36', new_txt)
                new_txt = re.sub(r'targetSdk(Version)?\s+([0-9]{2})', r'targetSdkVersion 36', new_txt)
                new_txt = re.sub(r'targetSdk(Version)?\s*=\s*([0-9]{2})', r'targetSdk = 36', new_txt)
                if new_txt != txt:
                    g.write_text(new_txt, encoding='utf-8')
                    print(f'  Patched {g.parent.name}/{g.name} -> SDK 36')
                    patched += 1
            except Exception:
                pass

    print(f'Done. Successfully patched {patched} plugin build file(s).')


if __name__ == '__main__':
    patch_pub_cache()
