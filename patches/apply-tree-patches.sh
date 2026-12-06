#!/usr/bin/env bash
# Adapt the 2016 Android-6.0 TWRP device tree for the selected OrangeFox branch.
set -euo pipefail

FOX_BRANCH="${FOX_BRANCH:-fox_8.1}"
TREE="${GITHUB_WORKSPACE}/fox"
DT="$TREE/device/huawei/eva"

[ -d "$DT" ] || { echo "device tree missing: $DT"; exit 1; }

# 1) Standalone recovery builds must not use RECOVERY_VARIANT (there is no
#    bootable/recovery-twrp in the tree).
if grep -q '^RECOVERY_VARIANT' "$DT/BoardConfig.mk"; then
  sed -i 's/^RECOVERY_VARIANT/# RECOVERY_VARIANT/' "$DT/BoardConfig.mk"
  echo "patched: RECOVERY_VARIANT commented out"
fi

# 2) OrangeFox build variables belong in a shell script, never in a .mk file.
if ! grep -q 'FOX_BUILD_DEVICE' "$DT/vendorsetup.sh"; then
  cat >> "$DT/vendorsetup.sh" <<'EOF'

# --- added by orangefox-huawei-eva CI ---
export FOX_BUILD_DEVICE=eva
export ALLOW_MISSING_DEPENDENCIES=true
EOF
  echo "patched: FOX_BUILD_DEVICE exported from vendorsetup.sh"
fi

if [ "$FOX_BRANCH" = "fox_8.1" ]; then
  # The 6.0 tree inherits vendor/omni/config/gsm.mk; drop it if the synced
  # vendor/omni does not ship that file.
  if [ ! -f "$TREE/vendor/omni/config/gsm.mk" ]; then
    sed -i '/vendor\/omni\/config\/gsm.mk/d' "$DT/omni_eva.mk"
    echo "patched: dropped missing vendor/omni/config/gsm.mk inherit"
  fi
  echo "----- BoardConfig (key lines) -----"
  grep -nE 'PREBUILT_KERNEL|RECOVERY_FSTAB|KERNEL_BASE|PAGESIZE|RECOVERYIMAGE_PARTITION_SIZE|RECOVERY_VARIANT' "$DT/BoardConfig.mk" || true
  exit 0
fi

# ---- fox_12.1 and newer: the 6.0 product makefile is useless (it inherits
# vendor/omni, which does not exist any more). Generate a TWRP-style product.
cat > "$DT/twrp_eva.mk" <<'EOF'
# Product config for TWRP/OrangeFox builds on Android 12.1
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/aosp_base_telephony.mk)
$(call inherit-product, vendor/twrp/config/common.mk)

PRODUCT_NAME := twrp_eva
PRODUCT_DEVICE := eva
PRODUCT_BRAND := HUAWEI
PRODUCT_MODEL := EVA-L09
PRODUCT_MANUFACTURER := HUAWEI
EOF

cat > "$DT/AndroidProducts.mk" <<'EOF'
PRODUCT_MAKEFILES := \
    $(LOCAL_DIR)/twrp_eva.mk
EOF

# add_lunch_combo is obsolete from android-10 on; drop the old vendorsetup line
sed -i '/add_lunch_combo/d' "$DT/vendorsetup.sh" || true

# The 2016 BoardConfig wraps BOARD_KERNEL_CMDLINE in literal single quotes
# ('mmcparts=...p1(vrl)...'). In the 12.1 build that value is embedded inside a
# single-quoted shell argument, so those quotes break the recipe with
# "syntax error near unexpected token `('" (the (vrl) groups become subshells).
if grep -q "^BOARD_KERNEL_CMDLINE := '" "$DT/BoardConfig.mk"; then
  sed -i "s/^BOARD_KERNEL_CMDLINE := '\(.*\)'/BOARD_KERNEL_CMDLINE := \1/" "$DT/BoardConfig.mk"
  echo "patched: removed literal quotes from BOARD_KERNEL_CMDLINE"
fi

# The 2016 tree's system.prop carries build identity props (ro.build.host,
# ro.build.version.release=6.0, ro.build.flavor=EVA-user, ...). They are appended
# to the generated system/build.prop and make post_process_props abort with
# "found duplicate sysprop assignments". Keep everything else, drop ro.build.*
if [ -f "$DT/system.prop" ]; then
  cp "$DT/system.prop" "$DT/system.prop.orig"
  grep -vE '^[[:space:]]*ro\.build\.' "$DT/system.prop.orig" > "$DT/system.prop" || true
  echo "patched: stripped ro.build.* from system.prop ($(wc -l < "$DT/system.prop.orig") -> $(wc -l < "$DT/system.prop") lines)"
fi

echo "patched: generated twrp_eva.mk + AndroidProducts.mk for $FOX_BRANCH"

# android-12's recovery ramdisk recipe rsyncs $(TARGET_ROOT_OUT) over
# $(TARGET_RECOVERY_ROOT_OUT). On this tree the baseline ramdisk already carries a
# non-empty recovery/root/vendor directory while root/vendor is a symlink, so
# rsync dies with:
#   could not make way for new symlink: root/vendor
#   cannot delete non-empty directory: root/vendor
# Drop the stale directory right before the rsync so the symlink can be created.
MK="$TREE/build/make/core/Makefile"
if [ -f "$MK" ] && ! grep -q 'rm -rf $(TARGET_RECOVERY_ROOT_OUT)/vendor' "$MK"; then
  python3 - "$MK" <<'PY'
import sys
p = sys.argv[1]
lines = open(p).read().split('\n')
out = []
patched = 0
for l in lines:
    if l.lstrip().startswith('rsync -a --exclude=sdcard') and '$(TARGET_ROOT_OUT)' in l:
        out.append('\trm -rf $(TARGET_RECOVERY_ROOT_OUT)/vendor')
        patched += 1
    out.append(l)
open(p, 'w').write('\n'.join(out))
print(f'patched: inserted vendor cleanup before {patched} rsync line(s)')
PY
fi

echo "----- BoardConfig (key lines) -----"
grep -nE 'PREBUILT_KERNEL|RECOVERY_FSTAB|KERNEL_BASE|PAGESIZE|RECOVERYIMAGE_PARTITION_SIZE|RECOVERY_VARIANT|BOARD_KERNEL_CMDLINE' "$DT/BoardConfig.mk" || true
