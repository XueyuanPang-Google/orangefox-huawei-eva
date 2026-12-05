#!/usr/bin/env bash
# Build the recovery image. Everything is logged to build.log so a failed run
# still has usable evidence in the artifact.
set -eo pipefail

TREE="${GITHUB_WORKSPACE}/fox"
LOG="${GITHUB_WORKSPACE}/build.log"
LUNCH_TARGET="${LUNCH_TARGET:-omni_eva-eng}"

cd "$TREE"

# android-8.1 still calls plain `python` and expects python2. Ubuntu 22.04 points
# `python` at python3, so always shim `python` -> python2 (apt python2, else the
# prebuilt interpreter that ships inside the AOSP tree).
PY2="$(command -v python2 || true)"
if [ -z "$PY2" ]; then
  PY_DIR="$TREE/prebuilts/python/linux-x86/2.7.5/bin"
  [ -x "$PY_DIR/python2.7" ] && PY2="$PY_DIR/python2.7"
fi
if [ -n "$PY2" ]; then
  mkdir -p "$GITHUB_WORKSPACE/bin"
  ln -sf "$PY2" "$GITHUB_WORKSPACE/bin/python"
  export PATH="$GITHUB_WORKSPACE/bin:$PATH"
  echo "python -> $PY2"
else
  echo "WARN: no python2 available; the 8.1 build system may fail"
fi

export ALLOW_MISSING_DEPENDENCIES=true
export FOX_BUILD_DEVICE=eva
export LC_ALL=C
export TZ=UTC

echo "----- toolchain -----"
which python python2 java javac || true
java -version 2>&1 | head -n2 || true

set -o pipefail
{
  echo "### envsetup"
  set +u
  . build/envsetup.sh

  echo "### lunch $LUNCH_TARGET"
  lunch "$LUNCH_TARGET"

  echo "### mka adbd recoveryimage"
  mka adbd recoveryimage
} 2>&1 | tee "$LOG"

echo "----- build finished, results: -----"
ls -all out/target/product/eva/ || true
