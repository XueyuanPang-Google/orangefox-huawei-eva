#!/usr/bin/env bash
# Adapt the 2016 Android-6.0 TWRP device tree so it can be built by the
# OrangeFox R10 / fox_8.1 (android-8.1) build system.
set -euo pipefail

TREE="${GITHUB_WORKSPACE}/fox"
DT="$TREE/device/huawei/eva"

[ -d "$DT" ] || { echo "device tree missing: $DT"; exit 1; }

# 1) RECOVERY_VARIANT := twrp makes omni/lineage build systems look for
#    bootable/recovery-twrp. Our bootable/recovery *is* OrangeFox, so drop it.
if grep -q '^RECOVERY_VARIANT' "$DT/BoardConfig.mk"; then
  sed -i 's/^RECOVERY_VARIANT/# RECOVERY_VARIANT/' "$DT/BoardConfig.mk"
  echo "patched: RECOVERY_VARIANT commented out in BoardConfig.mk"
fi

# 2) The 6.0 tree inherits vendor/omni/config/gsm.mk (telephony). Only strip it
#    if the synced vendor/omni really does not provide it.
if [ ! -f "$TREE/vendor/omni/config/gsm.mk" ]; then
  sed -i '/vendor\/omni\/config\/gsm.mk/d' "$DT/omni_eva.mk"
  echo "patched: dropped vendor/omni/config/gsm.mk inherit (file not in tree)"
else
  echo "ok: vendor/omni/config/gsm.mk exists, keeping the inherit"
fi

# 3) OrangeFox build variables must be exported from a shell script (never from a
#    .mk file). vendorsetup.sh is sourced by envsetup.sh on lunch.
cat >> "$DT/vendorsetup.sh" <<'EOF'

# --- added by orangefox-huawei-eva CI ---
export FOX_BUILD_DEVICE=eva
export ALLOW_MISSING_DEPENDENCIES=true
EOF
echo "patched: FOX_BUILD_DEVICE exported from vendorsetup.sh"

echo "----- BoardConfig.mk (kernel/stab section) -----"
grep -nE 'PREBUILT_KERNEL|RECOVERY_FSTAB|KERNEL_BASE|PAGESIZE|RECOVERYIMAGE_PARTITION_SIZE|RECOVERY_VARIANT' "$DT/BoardConfig.mk" || true

echo "----- device tree kernel blob -----"
ls -all "$DT/recovery/kernel" "$DT/recovery/root/etc/twrp.fstab"
