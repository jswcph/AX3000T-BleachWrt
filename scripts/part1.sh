#!/bin/bash
#=================================================
# part1.sh
# AX3000T-BleachWrt：准备编译环境 + 拉取钉住版本的 LEDE 源码 + 规范 Feeds
# 复刻目标：bleachwrt-mini（2026-11-27 构建，LEDE @ bc7f99dd4）
#=================================================
set -e

REPO_URL="${REPO_URL:-https://github.com/coolsnowwolf/lede}"
REPO_BRANCH="${REPO_BRANCH:-master}"
LEDE_COMMIT="${LEDE_COMMIT:-bc7f99dd449ac05543d8bbbd42b21ddb33c70cae}"
PASSWALL_COMMIT="${PASSWALL_COMMIT:-bc622894605a7b4d88028cb172e9807c57e6cdca}"
SRC_DIR="${SRC_DIR:-$(pwd)/openwrt}"

echo "==============================================="
echo "      AX3000T-BleachWrt Build Environment"
echo "==============================================="
echo ">>> LEDE 源码: ${REPO_URL} @ ${LEDE_COMMIT}"
echo ">>> PassWall feed: ${PASSWALL_COMMIT}"

#=================================================
# [1/4] 安装编译依赖
#=================================================

echo "==== [1/4] 安装编译依赖 ===="

sudo -E apt-get -qq update

sudo -E apt-get -qq install -y \
  ack \
  antlr3 \
  aria2 \
  asciidoc \
  autoconf \
  automake \
  autopoint \
  binutils \
  bison \
  build-essential \
  bzip2 \
  ccache \
  cmake \
  cpio \
  curl \
  device-tree-compiler \
  fastjar \
  flex \
  gawk \
  gettext \
  gcc-multilib \
  g++-multilib \
  git \
  gperf \
  haveged \
  help2man \
  intltool \
  libc6-dev-i386 \
  libelf-dev \
  libglib2.0-dev \
  libgmp3-dev \
  libltdl-dev \
  libmpc-dev \
  libmpfr-dev \
  libncurses5-dev \
  libncursesw5-dev \
  libreadline-dev \
  libssl-dev \
  libtool \
  lrzsz \
  mkisofs \
  msmtp \
  ninja-build \
  p7zip \
  p7zip-full \
  patch \
  pkgconf \
  python3 \
  python3-pip \
  libpython3-dev \
  python3-ply \
  python3-docutils \
  qtbase5-dev \
  rsync \
  scons \
  squashfs-tools \
  subversion \
  swig \
  texinfo \
  unzip \
  vim \
  wget \
  xmlto \
  xxd \
  zlib1g-dev

sudo timedatectl set-timezone "Asia/Shanghai" || true

#=================================================
# [2/4] 拉取 LEDE 源码（钉住提交，保证和原固件同一版）
#=================================================

echo "==== [2/4] 拉取源码: ${REPO_URL} ===="

rm -rf "${SRC_DIR}"

if [ -n "${LEDE_COMMIT}" ]; then
  echo ">>> 钉住提交 ${LEDE_COMMIT}"
  mkdir -p "${SRC_DIR}"
  cd "${SRC_DIR}"
  git init -q
  git remote add origin "${REPO_URL}"
  git fetch -q --depth 1 origin "${LEDE_COMMIT}"
  git checkout -q FETCH_HEAD
else
  git clone \
    --depth=1 \
    --single-branch \
    --branch "${REPO_BRANCH}" \
    "${REPO_URL}" \
    "${SRC_DIR}"
  cd "${SRC_DIR}"
fi

echo ">>> LEDE 源码目录: ${SRC_DIR}"
git log -1 --format='>>> HEAD: %H %ci %s'

#=================================================
# [3/4] 写入并规范化自定义 Feeds
#=================================================

echo "==== [3/4] 规范化自定义 Feeds ===="

# scripts/feeds 优先读取 feeds.conf；不存在时才读取 feeds.conf.default。
# 必须修改实际生效的文件，不能只修改 feeds.conf.default。
FEEDS_FILE="${SRC_DIR}/feeds.conf"
if [ ! -f "${FEEDS_FILE}" ]; then
  FEEDS_FILE="${SRC_DIR}/feeds.conf.default"
fi
if [ ! -f "${FEEDS_FILE}" ]; then
  echo "ERROR: 找不到 feeds.conf 或 feeds.conf.default"
  exit 1
fi

python3 - "${FEEDS_FILE}" "${PASSWALL_COMMIT}" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
passwall_commit = sys.argv[2]
lines = path.read_text().splitlines()

# feeds.conf 支持 src-git <名> <地址>[;<分支/标签/提交>]
# PassWall 钉住 2026-11-23 的提交（原固件 luci-app-passwall 26.11.23 对应的版本）
managed = {
    "passwall": f"https://github.com/Openwrt-Passwall/openwrt-passwall;{passwall_commit}",
    "passwall_packages": "https://github.com/Openwrt-Passwall/openwrt-passwall-packages",
    "appfilter": "https://github.com/destan19/OpenAppFilter",
    "luci_theme_argon": "https://github.com/jerrykuku/luci-theme-argon",
}

feed_line = re.compile(
    r"^\s*src-[\w-]+((?:\s+--\w+(?:=\S+)?)*)\s+(\w+)(?:\s+(\S.*))?$"
)

seen = set()
output = []
duplicates = []

for line_number, line in enumerate(lines, 1):
    active = line.split("#", 1)[0].strip()
    if not active:
        output.append(line)
        continue

    match = feed_line.match(active)
    if not match:
        output.append(line)
        continue

    name = match.group(2)

    if name in managed:
        # 自定义 Feed 由下方统一写入，避免保留源码中的旧地址或重复项。
        continue

    if name in seen:
        duplicates.append((name, line_number))
        continue

    seen.add(name)
    output.append(line)

for name, url in managed.items():
    output.append(f"src-git {name} {url}")

path.write_text("\n".join(output).rstrip() + "\n")

for name, line_number in duplicates:
    print(f">>> 删除重复 Feed 定义: {name}（原第 {line_number} 行，保留首次定义）")

print(f">>> 已规范化 Feed 文件: {path}")

check_seen = set()
for line_number, line in enumerate(path.read_text().splitlines(), 1):
    active = line.split("#", 1)[0].strip()
    if not active:
        continue
    match = feed_line.match(active)
    if not match:
        continue
    name = match.group(2)
    if name in check_seen:
        raise SystemExit(f"ERROR: Feed 名称仍然重复: {name}，第 {line_number} 行")
    check_seen.add(name)

for name in managed:
    if name not in check_seen:
        raise SystemExit(f"ERROR: 缺少自定义 Feed: {name}")

print(">>> Feed 名称无重复，四个自定义 Feed 均已配置")
PY

echo ">>> 生效的 Feed 配置文件: ${FEEDS_FILE}"
grep -nE '^[[:space:]]*src-' "${FEEDS_FILE}" || true
unset FEEDS_FILE

#=================================================
# [4/4] 更新并安装所有 Feeds
#=================================================

echo "==== [4/4] 更新并安装所有 Feeds ===="

cd "${SRC_DIR}"

./scripts/feeds update -a

./scripts/feeds install -a

echo "==== 查找 Argon 源码目录 ===="

find "${SRC_DIR}/package" \
     "${SRC_DIR}/feeds" \
     -maxdepth 5 \
     -type d \
     -iname "*argon*" \
     2>/dev/null || true

#=================================================
# 完成
#=================================================

echo "==============================================="
echo "       part1.sh 执行完毕"
echo "==============================================="

echo ">>> LEDE 源码:"
echo "${SRC_DIR}"

echo ">>> part1.sh 完成"
