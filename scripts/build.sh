#!/usr/bin/env bash
# Build the recovery image. Everything is logged to build.log so a failed run
# still has usable evidence in the artifact.
set -euo pipefail

TREE="${GITHUB_WORKSPACE}/fox"
LOG="${GITHUB_WORKSPACE}/build.log"
LUNCH_TARGET="${LUNCH_TARGET:-omni_eva-eng}"

cd "$TREE"

# android-8.1 still calls `python` and expects python2. If apt could not give us
# a python2, fall back to the prebuilt interpreter that ships with the tree.
if ! command -v python2 >/dev/null 2>&1; then
  PY_DIR="$TREE/prebuilts/python/linux-x86/2.7.5/bin"
  if [ -x "$PY_DIR/python2.7" ]; then
    mkdir -p "$GITHUB_WORKSPACE/bin"
    ln -sf "$PY_DIR/python2.7" "$GITHUB_WORKSPACE/bin/python"
    ln -sf "$PY_DIR/python2.7" "$GITHUB_WORKSPACE/bin/python2"
    export PATH="$GITHUB_WORKSPACE/bin:$PATH"
    echo "using prebuilt python2.7 from the AOSP tree"
  fi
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
  . build/envsetup.sh

  echo "### lunch $LUNCH_TARGET"
  lunch "$LUNCH_TARGET"

  echo "### mka adbd recoveryimage"
  mka adbd recoveryimage
} 2>&1 | tee "$LOG"

echo "----- build finished, results: -----"
ls -all out/target/product/eva/ || true
