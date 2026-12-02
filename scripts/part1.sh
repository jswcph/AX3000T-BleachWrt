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
# [1/6] 安装编译依赖
#=================================================

echo "==== [1/6] 安装编译依赖 ===="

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
# [2/6] 拉取 LEDE 源码（钉住提交，保证和原固件同一版）
#=================================================

echo "==== [2/6] 拉取源码: ${REPO_URL} ===="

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
# [3/6] 写入并规范化自定义 Feeds
#=================================================

echo "==== [3/6] 规范化自定义 Feeds ===="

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

# feeds.conf 的版本钉住语法：
#   src-git <名> <地址>;<分支>   —— 分号后面只能是分支名（不能是提交号）
#   src-git <名> <地址>^<提交>   —— ^ 后面才是提交号，feeds 脚本会 clone 后 checkout 到该提交
# PassWall 钉住 2026-11-23 的提交（原固件 luci-app-passwall 26.11.23 对应的版本）
managed = {
    "passwall": f"https://github.com/Openwrt-Passwall/openwrt-passwall^{passwall_commit}",
    "passwall_packages": "https://github.com/Openwrt-Passwall/openwrt-passwall-packages",
    "appfilter": "https://github.com/destan19/OpenAppFilter",
}

# Argon 主题不在这里加 Feed（见下方 [5/5] 的说明）。
# 即使源码自带的 feeds.conf 里有 luci_theme_argon，也要去掉，改走 package/ 目录。
removed = {
    "luci_theme_argon",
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

    if name in managed or name in removed:
        # 自定义 Feed 由下方统一写入，避免保留源码中的旧地址或重复项。
        # luci_theme_argon 被去掉是因为它改走 package/ 目录（见下方 [5/5]）。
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

print(">>> Feed 名称无重复，三个自定义 Feed 均已配置")
PY

echo ">>> 生效的 Feed 配置文件: ${FEEDS_FILE}"
grep -nE '^[[:space:]]*src-' "${FEEDS_FILE}" || true
unset FEEDS_FILE

#=================================================
# [4/6] 更新并安装所有 Feeds
#=================================================

echo "==== [4/6] 更新并安装所有 Feeds ===="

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
# [5/6] 给 open-app-filter 打补丁（内核 6.15+ 改名）
#=================================================

echo "==== [5/6] 给 open-app-filter 打补丁 ===="

# 原因：LEDE 自带的 packages feed 里的 open-app-filter 内核模块（oaf）调用了
# del_timer_sync()，这个函数在内核 6.15 改名成 timer_delete_sync()、旧名字被删了，
# 而这次构建用的内核是 6.18，所以第 9 步编译在 app_filter.c:1568 报错。
# 上游最新版也没修，只能自己打补丁。只改这两处调用，mod_timer / setup_timer
# 在 6.18 下还能用，不用动。
# 补丁放在这个包的 patches/ 目录下，编译时 OpenWrt 会自动打上。
# 补丁文件存在仓库的 patches/ 目录里（已用 patch --dry-run 验过能干净打上）。
BASE_DIR="${GITHUB_WORKSPACE:-$(pwd)}"
OAF_PATCH_SRC="${BASE_DIR}/patches/001-fix-del_timer_sync-for-kernel-6.15.patch"
OAF_PATCH_DIR="${SRC_DIR}/feeds/packages/net/open-app-filter/patches"
if [ ! -f "${OAF_PATCH_SRC}" ]; then
  echo "错误：找不到补丁文件 ${OAF_PATCH_SRC}"
  exit 1
fi
mkdir -p "${OAF_PATCH_DIR}"
cp "${OAF_PATCH_SRC}" "${OAF_PATCH_DIR}/"
echo ">>> 补丁已放入: ${OAF_PATCH_DIR}/001-fix-del_timer_sync-for-kernel-6.15.patch"

#=================================================
# [6/6] 拉取 Argon 主题源码到 package/ 目录
#=================================================

echo "==== [6/6] 拉取 Argon 主题源码 ===="

# 注意：Argon 主题不能走 Feed。
# 它的根 Makefile 末尾有一行注释 "# call BuildPackage - OpenWrt buildroot signature"，
# LEDE 的 include/scan.mk 在生成 Feed 索引时会把这行注释当成 BuildPackage 调用解析，
# 导致 feeds update 生成索引失败（2026-12-02 首次构建就是这么挂的）。
# 改成直接放到源码的 package/ 目录下：同样是源码的一部分，编译时照常被扫描和选中，
# 而且包目录名 luci-theme-argon 带连字符，扫描出的包名就是 luci-theme-argon。
# 钉住 v3.2.0（2026-11-24），和原固件里的 Argon 3.2.0-r20261124 同一版。
cd "${SRC_DIR}"

rm -rf package/luci-theme-argon

git clone \
  --depth=1 \
  --single-branch \
  --branch v3.2.0 \
  https://github.com/jerrykuku/luci-theme-argon \
  package/luci-theme-argon

echo ">>> Argon 主题源码目录: ${SRC_DIR}/package/luci-theme-argon"
ls "${SRC_DIR}/package/luci-theme-argon/Makefile"

#=================================================
# 完成
#=================================================

echo "==============================================="
echo "       part1.sh 执行完毕"
echo "==============================================="

echo ">>> LEDE 源码:"
echo "${SRC_DIR}"

echo ">>> part1.sh 完成"
