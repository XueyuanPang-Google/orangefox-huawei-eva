#!/usr/bin/env bash
# Fast preflight: catches the cheap mistakes in ~1-2 minutes instead of after a
# 40 minute repo sync. Runs as the first job of every build.
set -uo pipefail

FAIL=0
ok()  { printf '  \033[32mOK\033[0m   %s\n' "$*"; }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$*"; FAIL=1; }

echo "== 1. shell syntax =="
for f in scripts/*.sh patches/*.sh; do
  if out=$(bash -n "$f" 2>&1); then ok "$f"; else bad "$f: $out"; fi
done

echo "== 2. manifest XML is well-formed =="
python3 - <<'PY' || FAIL=1
import glob, sys
import xml.etree.ElementTree as ET
bad = 0
for f in sorted(glob.glob('manifests/*.xml')):
    try:
        ET.parse(f); print(f'  OK   {f}')
    except Exception as e:
        print(f'  FAIL {f}: {e}'); bad = 1
sys.exit(bad)
PY

echo "== 3. workflow YAML parses =="
python3 - <<'PY' || FAIL=1
import glob, sys, yaml
bad = 0
for f in sorted(glob.glob('.github/workflows/*.yml')):
    try:
        list(yaml.safe_load_all(open(f))); print(f'  OK   {f}')
    except Exception as e:
        print(f'  FAIL {f}: {e}'); bad = 1
sys.exit(bad)
PY

echo "== 4. remote refs the build depends on =="
python3 - <<'PY' || FAIL=1
import subprocess, sys
refs = [
    ('https://github.com/TeamWin/android_device_huawei_eva', 'android-6.0'),
    ('https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni', 'twrp-8.1'),
    ('https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp', 'twrp-12.1'),
    ('https://gitlab.com/OrangeFox/sync.git', 'master'),
    ('https://gitlab.com/OrangeFox/build/make', 'fox_8.1'),
    ('https://gitlab.com/OrangeFox/bootable/Recovery', 'fox_9.0'),
    ('https://gitlab.com/OrangeFox/bootable/Recovery', 'fox_12.1'),
    ('https://gitlab.com/OrangeFox/vendor/recovery', 'legacy'),
    ('https://gitlab.com/OrangeFox/vendor/recovery', 'fox_12.1'),
    ('https://gitlab.com/OrangeFox/misc/theme.git', 'master'),
]
bad = 0
for url, ref in refs:
    try:
        r = subprocess.run(['git', 'ls-remote', '--exit-code', url, ref],
                           capture_output=True, text=True, timeout=180)
        if r.returncode == 0:
            print(f'  OK   {url} @ {ref}')
        else:
            print(f'  FAIL {url} @ {ref} (git ls-remote exit {r.returncode})'); bad = 1
    except Exception as e:
        print(f'  FAIL {url} @ {ref}: {e}'); bad = 1
sys.exit(bad)
PY

echo "== 5. projects declared in the local manifest are reachable =="
python3 - <<'PY' || FAIL=1
import glob, subprocess, sys
import xml.etree.ElementTree as ET
bad = 0
for f in sorted(glob.glob('manifests/*.xml')):
    root = ET.parse(f).getroot()
    remotes = {r.get('name'): r.get('fetch') for r in root.findall('remote')}
    default_rev = root.find('remote').get('revision') if root.find('remote') is not None else None
    for p in root.findall('project'):
        name, rev = p.get('name'), p.get('revision') or default_rev
        fetch = remotes.get(p.get('remote', ''))
        if not (fetch and name and rev):
            continue
        url = fetch.rstrip('/') + '/' + name + '.git'
        r = subprocess.run(['git', 'ls-remote', '--exit-code', url, rev],
                           capture_output=True, text=True, timeout=180)
        if r.returncode == 0:
            print(f'  OK   {name} @ {rev}')
        else:
            print(f'  FAIL {name} @ {rev} ({url})'); bad = 1
sys.exit(bad)
PY

echo "== 6. sanity of the pipeline wiring =="
for f in manifests/fox-8.1-local.xml scripts/sync-sources.sh scripts/build.sh patches/apply-tree-patches.sh; do
  if [ -f "$f" ]; then ok "$f exists"; else bad "$f missing"; fi
done
if grep -q 'orangefox_sync.sh --branch 12.1' scripts/sync-sources.sh; then
  ok "fox_12.1 uses the official OrangeFox sync script"
else
  bad "fox_12.1 sync path not wired up"
fi
if grep -q 'twrp_eva.mk' patches/apply-tree-patches.sh; then
  ok "fox_12.1 generates a twrp_eva product makefile"
else
  bad "fox_12.1 product makefile generation missing"
fi

echo
if [ "$FAIL" -ne 0 ]; then
  echo "PREFLIGHT: FAILED — fix the items above before the build starts"
  exit 1
fi
echo "PREFLIGHT: all checks passed"
