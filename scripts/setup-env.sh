#!/usr/bin/env bash
# Install everything an Android 8.1 (oreo) recovery build needs on ubuntu-22.04.
# Individual package failures are tolerated on purpose: jammy renamed/removed a few
# of the 2017-era packages, and we print exactly which ones are missing.
set -uo pipefail

export DEBIAN_FRONTEND=noninteractive

sudo dpkg --add-architecture i386 || true
sudo apt-get update -qq || true

PKGS=(
  bc bison build-essential ccache curl flex g++-multilib gcc-multilib git gnupg
  gperf imagemagick lib32z1-dev lib32ncurses-dev lib32readline-dev libc6-dev-i386
  libgl1-mesa-dev libssl-dev libxml2-utils lzop pngcrush rsync schedtool
  squashfs-tools xsltproc zip zlib1g-dev
  libncurses5 libncurses5-dev libtinfo5
  python2 python-is-python2
  libc6:i386 libstdc++6:i386 zlib1g:i386
)

missing=()
for p in "${PKGS[@]}"; do
  if ! sudo apt-get install -y -qq --no-install-recommends "$p" >/dev/null 2>&1; then
    missing+=("$p")
  fi
done

echo "----- package install report -----"
if [ ${#missing[@]} -eq 0 ]; then
  echo "all packages installed"
else
  printf 'NOT INSTALLED: %s\n' "${missing[@]}"
fi

# The 8.1 build system expects a real JDK 8 (javac 1.8). Ubuntu 22.04 may not
# ship one, so always take Temurin 8 and put it at the front of PATH.
echo "----- installing Temurin JDK 8 -----"
JDK_TMP=/tmp/jdk8.tar.gz
curl -fsSL -o "$JDK_TMP" \
  "https://api.adoptium.net/v3/binary/latest/8/ga/linux/x64/jdk/hotspot/normal/eclipse?project=jdk" \
  || echo "WARN: JDK 8 download failed"
if [ -s "$JDK_TMP" ]; then
  sudo mkdir -p /opt/jdk8
  sudo tar -xzf "$JDK_TMP" -C /opt/jdk8 --strip-components=1
  echo "JAVA_HOME=/opt/jdk8" >> "$GITHUB_ENV"
  echo "/opt/jdk8/bin" >> "$GITHUB_PATH"
  /opt/jdk8/bin/java -version || true
fi

# libncurses.so.5 is linked by some prebuilt 32/64-bit host tools in the 8.1 tree;
# jammy only ships .so.6, so add compatibility symlinks when needed.
for d in /usr/lib/x86_64-linux-gnu /usr/lib/i386-linux-gnu; do
  if [ -e "$d/libncurses.so.6" ] && [ ! -e "$d/libncurses.so.5" ]; then
    sudo ln -sf "$d/libncurses.so.6" "$d/libncurses.so.5" || true
  fi
  if [ -e "$d/libtinfo.so.6" ] && [ ! -e "$d/libtinfo.so.5" ]; then
    sudo ln -sf "$d/libtinfo.so.6" "$d/libtinfo.so.5" || true
  fi
done

echo "----- versions -----"
python3 --version || true
python2 --version || true
gcc --version | head -n1 || true
echo "done"
