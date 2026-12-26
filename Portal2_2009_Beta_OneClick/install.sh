#!/usr/bin/env bash
# ================================================================
#  Portal 2 2009 Beta (Corehub / build 852_0) —— Linux 一键安装
#  做了三件事：装 Wine + 32 位运行库 → 准备游戏文件 → 启动游戏
#  用法：
#    bash install.sh                 # 装依赖并直接启动
#    bash install.sh --no-launch     # 只装依赖，不启动
#  支持：Ubuntu 22.04+ / Debian 12+（x86_64）
# ================================================================
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GAME_DIR="$HERE/852_0"
ZIP="$HERE/portal_2_852_0.zip"
ZIP_URL="https://archive.thedatadungeon.com/temp/portal_2_852_0.zip"
ZIP_SHA256="7f139b1d998a64eb8c81ee4892b8effcaf923671de5a556dbbac47ad75b17a29"
export WINEPREFIX="${WINEPREFIX:-$HOME/.wine-portal2-2009}"
export WINEARCH=win32

say() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31m[错误] %s\033[0m\n' "$*" >&2; exit 1; }

# apt-get update；如果默认源拿不到软件包索引（比如 archive.ubuntu.com 503/超时），
# 就把系统源里的官方地址换成阿里云镜像重试（原文件备份为 *.portal2bak）。
apt_has_wine() { apt-cache show wine >/dev/null 2>&1; }

apt_update() {
  sudo apt-get update || true
  if apt_has_wine; then return 0; fi
  say "默认 apt 源拿不到软件包索引，改用阿里云镜像重试 ..."
  f=""
  for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
    [ -f "$f" ] || continue
    sudo cp -n "$f" "$f.portal2bak" 2>/dev/null || true
    sudo sed -i -E 's#https?://(archive|security)\.ubuntu\.com/ubuntu#https://mirrors.aliyun.com/ubuntu#g; s#https?://(deb|security)\.debian\.org#https://mirrors.aliyun.com#g' "$f"
  done
  sudo apt-get update || true
  if apt_has_wine; then return 0; fi
  # 系统源里没有可替换的官方地址（或格式特殊）时，再直接补一份阿里云源
  codename="$(. /etc/os-release 2>/dev/null; echo "${VERSION_CODENAME:-}")"
  [ -n "$codename" ] || die "apt-get update 失败，且识别不到发行版代号。"
  if grep -qi ubuntu /etc/os-release 2>/dev/null; then
    printf 'deb https://mirrors.aliyun.com/ubuntu/ %s main restricted universe multiverse\ndeb https://mirrors.aliyun.com/ubuntu/ %s-updates main restricted universe multiverse\ndeb https://mirrors.aliyun.com/ubuntu/ %s-security main restricted universe multiverse\n' \
      "$codename" "$codename" "$codename" | sudo tee /etc/apt/sources.list.d/portal2-temp-mirror.list >/dev/null
  elif grep -qi debian /etc/os-release 2>/dev/null; then
    printf 'deb https://mirrors.aliyun.com/debian/ %s main contrib non-free non-free-firmware\ndeb https://mirrors.aliyun.com/debian/ %s-updates main contrib non-free non-free-firmware\ndeb https://mirrors.aliyun.com/debian-security/ %s-security main contrib non-free non-free-firmware\n' \
      "$codename" "$codename" "$codename" | sudo tee /etc/apt/sources.list.d/portal2-temp-mirror.list >/dev/null
  else
    die "apt-get update 失败，且不认识这个发行版。"
  fi
  sudo apt-get update || true
  apt_has_wine || die "apt-get update 后仍找不到 wine 包，请检查网络或 /etc/apt/sources.list。"
}

# ---------- 0. 环境检查 ----------
[ "$(uname -s)" = "Linux" ] || die "这个脚本只支持 Linux。"
command -v apt-get >/dev/null 2>&1 || die "目前只支持 Debian/Ubuntu（需要 apt-get）。"
[ "$(dpkg --print-architecture)" = "amd64" ] || die "只支持 x86_64 架构。"
if [ "$(id -u)" = "0" ]; then
  echo "提示：请用普通用户运行这个脚本（脚本里自己调 sudo），不要直接 sudo bash install.sh。"
fi

# ---------- 1. 安装 Wine 与 32 位运行库 ----------
deps_ok() {
  local p
  for p in wine wine32:i386 libgl1:i386 libglx-mesa0:i386 libgl1-mesa-dri:i386 libegl1:i386; do
    dpkg -s "$p" >/dev/null 2>&1 || return 1
  done
  return 0
}

if deps_ok; then
  say "Wine 与 32 位运行库已就绪，跳过安装。"
else
  say "安装 Wine 与 32 位运行库（会要求输入 sudo 密码）..."
  sudo dpkg --add-architecture i386
  apt_update
  # Ubuntu 24.04+ 把部分库改名为 *t64，这里按候选名自动挑系统里有的那个。
  pkgs=()
  pick() {
    local p
    for p in "$@"; do
      if apt-cache show "$p" >/dev/null 2>&1; then pkgs+=("$p"); return 0; fi
    done
    echo "[警告] 找不到依赖包 $1（候选：$*），跳过" >&2
    return 0
  }
  pick wine
  pick wine64
  pick wine32:i386
  pick libgl1:i386
  pick libglx-mesa0:i386
  pick libgl1-mesa-dri:i386
  pick libegl1:i386
  pick libglu1-mesa:i386
  pick libx11-6:i386
  pick libxext6:i386
  pick libxcomposite1:i386
  pick libxi6:i386
  pick libxrandr2:i386
  pick libxcursor1:i386
  pick libxfixes3:i386
  pick libxinerama1:i386
  pick libxrender1:i386
  pick libxxf86vm1:i386
  pick libasound2:i386 libasound2t64:i386
  pick libpulse0:i386
  pick libfontconfig1:i386
  pick libfreetype6:i386
  pick libsdl2-2.0-0:i386 libsdl2-2.0-0t64:i386
  pick libv4l-0:i386 libv4l-0t64:i386
  pick libdbus-1-3:i386
  pick libgnutls30:i386 libgnutls30t64:i386
  pick unzip
  pick curl
  sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${pkgs[@]}"
  deps_ok || die "依赖安装后检查仍不完整，请把上面的 apt 输出发给我。"
fi

# ---------- 2. 游戏文件 ----------
if [ ! -f "$GAME_DIR/hl2.exe" ]; then
  say "没有找到 852_0/hl2.exe，开始下载 portal_2_852_0.zip（2.95 GB）..."
  if [ ! -f "$ZIP" ]; then
    curl -L -C - --retry 10 --retry-delay 3 -o "$ZIP" "$ZIP_URL"
  fi
  echo "$ZIP_SHA256  $ZIP" | sha256sum -c - || die "zip 校验失败，请删掉 $ZIP 重跑本脚本。"
  say "解压中（约 4.4 GB）..."
  unzip -q -o "$ZIP" -d "$HERE"
fi

# ---------- 3. Wine 前缀与桌面图标 ----------
if [ ! -d "$WINEPREFIX/drive_c" ]; then
  say "初始化 Wine 前缀（$WINEPREFIX）..."
  wineboot -u >/dev/null 2>&1 || true
fi

mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/portal2-2009-beta.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Portal 2 2009 Beta (Corehub 852_0)
Comment=Portal 2 July 2009 beta build, launched with Wine
Exec=bash "$HERE/start_wine.sh"
Path=$GAME_DIR
Terminal=false
Categories=Game;
DESKTOP
say "已创建桌面启动器：应用菜单里的 “Portal 2 2009 Beta (Corehub 852_0)”"

# ---------- 4. 启动 ----------
if [ "${1:-}" = "--no-launch" ]; then
  say "安装完成（--no-launch，不启动游戏）。以后运行：bash \"$HERE/start_wine.sh\""
  exit 0
fi

if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
  say "没有检测到图形会话（DISPLAY 为空）。依赖已经装好，到桌面里双击图标或运行 start_wine.sh 即可。"
  exit 0
fi

say "启动 Portal 2 2009 Beta ..."
exec bash "$HERE/start_wine.sh"
