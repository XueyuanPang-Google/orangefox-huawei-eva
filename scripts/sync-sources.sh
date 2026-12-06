#!/usr/bin/env bash
# Sync sources for either branch:
#   fox_8.1  -> TWRP 8.1 (omni) minimal manifest + hand-written local manifest
#   fox_12.1 -> official OrangeFox sync script (it patches the 12.1 minimal manifest)
set -euo pipefail

FOX_BRANCH="${FOX_BRANCH:-fox_8.1}"
TREE="${GITHUB_WORKSPACE}/fox"

git config --global user.email "ci@orangefox-eva.invalid"
git config --global user.name "OrangeFox CI"
git config --global color.ui false

mkdir -p "$HOME/bin"
if [ ! -x "$HOME/bin/repo" ]; then
  curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o "$HOME/bin/repo"
  chmod +x "$HOME/bin/repo"
fi
export PATH="$HOME/bin:$PATH"
repo version

mkdir -p "$TREE"

case "$FOX_BRANCH" in
  fox_8.1)
    TWRP_BRANCH="twrp-8.1"
    cd "$TREE"
    echo "::group::repo init ($TWRP_BRANCH)"
    repo init --depth=1 --no-repo-verify \
      -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni \
      -b "$TWRP_BRANCH"
    echo "::endgroup::"

    mkdir -p .repo/local_manifests
    cp "${GITHUB_WORKSPACE}/manifests/fox-8.1-local.xml" .repo/local_manifests/

    echo "::group::repo sync ($TWRP_BRANCH)"
    repo sync -c -j"$(nproc)" --force-sync --no-clone-bundle --no-tags --retry-fetches=3
    echo "::endgroup::"
    ;;

  fox_12.1)
    echo "::group::OrangeFox sync script (fox_12.1)"
    rm -rf "${GITHUB_WORKSPACE}/of_sync"
    git clone --depth=1 https://gitlab.com/OrangeFox/sync.git "${GITHUB_WORKSPACE}/of_sync"
    cd "${GITHUB_WORKSPACE}/of_sync"
    bash orangefox_sync.sh --branch 12.1 --path "$TREE"
    echo "::endgroup::"
    ;;

  *)
    echo "Unsupported FOX_BRANCH: $FOX_BRANCH"
    exit 1
    ;;
esac

echo "::group::OrangeFox recovery submodules"
if [ -d "$TREE/bootable/recovery" ]; then
  cd "$TREE/bootable/recovery"
  git config submodule.gui/theme.url https://gitlab.com/OrangeFox/misc/theme.git || true
  git submodule update --init --recursive --depth=1 || {
    echo "WARN: submodule update failed, trying direct clone"
    rm -rf gui/theme
    git clone --depth=1 https://gitlab.com/OrangeFox/misc/theme.git gui/theme
  }
  ls gui/theme || true
  cd "$TREE"
fi
echo "::endgroup::"

echo "::group::device tree"
git clone --depth=1 -b android-6.0 \
  https://github.com/TeamWin/android_device_huawei_eva device/huawei/eva
echo "::endgroup::"

echo "::group::apply device tree patches ($FOX_BRANCH)"
FOX_BRANCH="$FOX_BRANCH" bash "${GITHUB_WORKSPACE}/patches/apply-tree-patches.sh"
echo "::endgroup::"

df -h "$TREE" || true
du -sh "$TREE" 2>/dev/null || true
