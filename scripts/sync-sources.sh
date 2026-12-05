#!/usr/bin/env bash
# Sync the OrangeFox build system + the Huawei P9 (eva) device tree.
set -euo pipefail

FOX_BRANCH="${FOX_BRANCH:-fox_8.1}"
TREE="${GITHUB_WORKSPACE}/fox"

case "$FOX_BRANCH" in
  fox_8.1) TWRP_BRANCH="twrp-8.1" ;;
  *) echo "Unsupported branch: $FOX_BRANCH (this repo is set up for fox_8.1)"; exit 1 ;;
esac

git config --global user.email "ci@orangefox-eva.invalid"
git config --global user.name "OrangeFox CI"
git config --global color.ui false

mkdir -p "$HOME/bin"
curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o "$HOME/bin/repo"
chmod +x "$HOME/bin/repo"
export PATH="$HOME/bin:$PATH"
repo version

mkdir -p "$TREE"
cd "$TREE"

echo "::group::repo init ($TWRP_BRANCH)"
repo init --depth=1 --no-repo-verify \
  -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni \
  -b "$TWRP_BRANCH"
echo "::endgroup::"

mkdir -p .repo/local_manifests
cp "${GITHUB_WORKSPACE}/manifests/fox-8.1-local.xml" .repo/local_manifests/
echo "----- local manifest -----"
cat .repo/local_manifests/fox-8.1-local.xml

echo "::group::repo sync (this is the long part)"
repo sync -c -j"$(nproc)" --force-sync --no-clone-bundle --no-tags --retry-fetches=3
echo "::endgroup::"

echo "::group::OrangeFox recovery submodules"
# gui/theme is a git submodule with an SSH url; point it at https and fetch it,
# otherwise the build dies with "Could not find ui.xml for TW_THEME".
cd bootable/recovery
git config submodule.gui/theme.url https://gitlab.com/OrangeFox/misc/theme.git
git submodule update --init --recursive --depth=1 || {
  echo "WARN: submodule update failed, trying full clone"
  rm -rf gui/theme
  git clone --depth=1 https://gitlab.com/OrangeFox/misc/theme.git gui/theme
}
ls gui/theme
cd "$TREE"
echo "::endgroup::"

echo "::group::device tree"
git clone --depth=1 -b android-6.0 \
  https://github.com/TeamWin/android_device_huawei_eva device/huawei/eva
echo "::endgroup::"

echo "::group::apply device tree patches"
bash "${GITHUB_WORKSPACE}/patches/apply-tree-patches.sh"
echo "::endgroup::"

df -h .
du -sh "$TREE" 2>/dev/null || true
