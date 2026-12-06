#!/usr/bin/env bash
# Build the recovery image. Everything is logged to build.log so a failed run
# still has usable evidence in the artifact.
set -eo pipefail

FOX_BRANCH="${FOX_BRANCH:-fox_8.1}"
TREE="${GITHUB_WORKSPACE}/fox"
LOG="${GITHUB_WORKSPACE}/build.log"
LUNCH_TARGET="${LUNCH_TARGET:-omni_eva-eng}"

cd "$TREE"

case "$FOX_BRANCH" in
  fox_7.*|fox_8.1|fox_9.0)
    # android-8.1 still calls plain `python` and expects python2. Ubuntu 22.04
    # points `python` at python3, so shim `python` -> python2 for these branches.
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
    ;;
  *)
    # android-12.1 builds with python3 and its own prebuilt JDKs (11 + 8).
    # Keeping Temurin 8 first on PATH breaks the Java 11 parts, so drop it.
    echo "branch $FOX_BRANCH: using python3 + the tree's prebuilt JDKs"
    unset JAVA_HOME
    export PATH="$(printf '%s' "$PATH" | tr ':' '\n' | grep -v '^/opt/jdk8/bin$' | paste -sd: -)"
    ;;
esac

export ALLOW_MISSING_DEPENDENCIES=true
export FOX_BUILD_DEVICE=eva
export LC_ALL=C
export TZ=UTC
export FOX_BUILD_TYPE=Unofficial

echo "----- toolchain -----"
which python python2 java javac || true
java -version 2>&1 | head -n2 || true

set -o pipefail
{
  echo "### envsetup"
  set +u
  set +e
  . build/envsetup.sh
  rc=$?
  echo "[envsetup rc=$rc]"
  # OrangeFox patches envsetup.sh so that its last statement is a bare test that
  # evaluates false on most trees, which makes `source` return 1. That is
  # harmless, so only warn instead of dying under `set -e`.
  if [ "$rc" -ne 0 ]; then
    echo "WARN: envsetup.sh returned $rc (expected on OrangeFox-patched trees), continuing"
  fi
  set -e

  echo "### lunch $LUNCH_TARGET"
  set +e
  lunch "$LUNCH_TARGET"
  rc=$?
  set -e
  echo "[lunch rc=$rc]"
  if [ "$rc" -ne 0 ]; then
    echo "ERROR: lunch failed, available products:"
    ls -d device/*/*/AndroidProducts.mk 2>/dev/null | head -20
    exit 1
  fi

  echo "### mka adbd recoveryimage"
  mka adbd recoveryimage
} 2>&1 | tee "$LOG"

echo "----- build finished, results: -----"
ls -all out/target/product/eva/ || true
