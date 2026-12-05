#!/bin/bash
#=================================================
# part1.sh（24.10 复刻线）
# AX3000T-BleachWrt：准备编译环境 + 拉取钉住版本的 LEDE 源码 + 规范 Feeds
# 复刻目标：博主正式版 bleachwrt mini 20260629（2026-06-29 构建，
# OpenWrt 24.10.5 / 内核 6.12.93 / LuCI openwrt-24.10 分支）
# 与主线（LEDE master + 内核 6.18）的区别见 PREP-REPORT.md
#=================================================
set -e

REPO_URL="${REPO_URL:-https://github.com/coolsnowwolf/lede}"
REPO_BRANCH="${REPO_BRANCH:-master}"
LEDE_COMMIT="${LEDE_COMMIT:-19ee132838ed55d1fbf32fdc59437b2df7def708}"
PASSWALL_COMMIT="${PASSWALL_COMMIT:-f04c2c3f2fef157a200454c564d9a561cac650f3}"
PASSWALL_PACKAGES_COMMIT="${PASSWALL_PACKAGES_COMMIT:-3be1c8ac62561a55d6a7033a95185f8e6df4733e}"
APPFILTER_COMMIT="${APPFILTER_COMMIT:-569f93bfd56afc3ae8c21f13fc973926ff6629a5}"
KENZOK8_COMMIT="${KENZOK8_COMMIT:-fe38627b2c1b4024cc7bb8b7d270b3499676eeb4}"
SRC_DIR="${SRC_DIR:-$(pwd)/openwrt}"

echo "==============================================="
echo "      AX3000T-BleachWrt Build Environment"
echo "==============================================="
echo ">>> LEDE 源码: ${REPO_URL} @ ${LEDE_COMMIT}"
echo ">>> PassWall feed: ${PASSWALL_COMMIT}"
echo ">>> PassWall packages feed: ${PASSWALL_PACKAGES_COMMIT}"
echo ">>> AppFilter feed: ${APPFILTER_COMMIT}"
echo ">>> kenzok8 feed (仅为 ddnsto): ${KENZOK8_COMMIT}"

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

python3 - "${FEEDS_FILE}" "${PASSWALL_COMMIT}" "${PASSWALL_PACKAGES_COMMIT}" "${APPFILTER_COMMIT}" "${KENZOK8_COMMIT}" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
passwall_commit = sys.argv[2]
passwall_packages_commit = sys.argv[3]
appfilter_commit = sys.argv[4]
kenzok8_commit = sys.argv[5]
lines = path.read_text().splitlines()

# feeds.conf 的版本钉住语法：
#   src-git <名> <地址>;<分支>   —— 分号后面只能是分支名（不能是提交号）
#   src-git <名> <地址>^<提交>   —— ^ 后面才是提交号，feeds 脚本会 clone 后 checkout 到该提交
# 四个自定义 Feed 全部钉住 2026-06-29 及之前的提交（版本逐个核对过，见 PREP-REPORT.md）：
#   passwall          —— luci-app-passwall 26.6.2-r1（与原固件一致）
#   passwall_packages —— sing-box 1.13.14-1 / chinadns-ng 2025.08.09-1（与原固件一致）
#   appfilter         —— luci-app-oaf 6.1.4-r1（与原固件一致；luci feed 里没有 oaf，
#                        不钉住的话现在 HEAD 已经是 7.0-r3，会漂）
#   kenzok8           —— 只为 luci-app-ddnsto 4.2.2-r1 + ddnsto（luci / LEDE 本体 /
#                        packages feed 三处都没有 ddnsto，只有这个聚合源里有且版本对得上）。
#                        它同时自带 luci-theme-argon、smartdns 等与 luci feed 重名的包，
#                        所以必须排在所有 Feed 最后（feeds 按先列优先），只让它补缺。
managed = {
    "passwall": f"https://github.com/Openwrt-Passwall/openwrt-passwall^{passwall_commit}",
    "passwall_packages": f"https://github.com/Openwrt-Passwall/openwrt-passwall-packages^{passwall_packages_commit}",
    "appfilter": f"https://github.com/destan19/OpenAppFilter^{appfilter_commit}",
    "kenzok8": f"https://github.com/kenzok8/openwrt-packages^{kenzok8_commit}",
}

# luci feed 必须切到 openwrt-24.10 分支：19ee13283 的 feeds.conf.default 里
# 生效的是 ;openwrt-25.12，;openwrt-24.10 那行是注释掉的备选。
# 原固件的 LuCI 是 openwrt-24.10 branch（页脚 25.260.20797~ae8b040），
# Argon 2.4.3 也在这个分支的 luci feed 里（25.12 线是 3.x）。
LUCI_LINE = "src-git luci https://github.com/coolsnowwolf/luci.git;openwrt-24.10"

feed_line = re.compile(
    r"^\s*src-[\w-]+((?:\s+--\w+(?:=\S+)?)*)\s+(\w+)(?:\s+(\S.*))?$"
)

seen = set()
output = []
duplicates = []
luci_written = False

for line_number, line in enumerate(lines, 1):
    # 注释行也要识别：luci 的 24.10 备选行本身就是注释形式
    uncommented = line.lstrip()
    if uncommented.startswith("#"):
        uncommented = uncommented[1:].strip()
    match = feed_line.match(uncommented)
    if match and match.group(2) == "luci":
        # 所有 luci 行（生效的、注释的、各分支的）统一收敛成一行 24.10
        if not luci_written:
            output.append(LUCI_LINE)
            seen.add("luci")
            luci_written = True
        continue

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

if not luci_written:
    raise SystemExit("ERROR: feeds 文件里没找到任何 luci 行，无法切换到 openwrt-24.10 分支")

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
if "luci" not in check_seen:
    raise SystemExit("ERROR: 缺少 luci Feed")

print(">>> Feed 名称无重复，luci 已切到 openwrt-24.10，四个自定义 Feed 均已配置")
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

#=================================================
# [5/6] 去除重复的 open-app-filter 定义（不打补丁）
#=================================================

echo "==== [5/6] 去除重复的 open-app-filter 定义 ===="

# kmod-oaf 和 appfilter 被两个 feed 各定义了一份——
# packages feed 的 net/open-app-filter（已核对：2026-06 的 packages feed 里
# 同样有 KernelPackage/oaf + Package/appfilter）和 destan19 的 appfilter feed
#（oaf 目录是第二份 kmod-oaf，open-app-filter 目录是第二份 appfilter）。
# 重复定义会让 defconfig 丢弃 kmod-oaf 符号，oaf.ko 编出来了但 ipk 没打包，
# 安装阶段报 "cannot find dependency kmod-oaf for appfilter"（主线构建 #4）。
# 这里删掉 appfilter feed 里的两份重复定义，只留它的 luci-app-oaf；
# kmod-oaf / appfilter 由 packages feed 提供。
for oaf_dup in oaf open-app-filter; do
  rm -rf "${SRC_DIR}/feeds/appfilter/${oaf_dup}"
  rm -rf "${SRC_DIR}/package/feeds/appfilter/${oaf_dup}"
done
if [ ! -e "${SRC_DIR}/package/feeds/appfilter/luci-app-oaf" ]; then
  echo "错误：luci-app-oaf 不在 package/feeds/appfilter 下，feeds 安装可能不完整"
  exit 1
fi
if [ ! -e "${SRC_DIR}/package/feeds/packages/open-app-filter" ]; then
  echo "错误：packages feed 的 open-app-filter 不在 package/feeds/packages 下"
  exit 1
fi
echo ">>> 已删除 appfilter feed 中重复的 oaf / open-app-filter 定义"

# 注意：本分支不打主线的 001/002 补丁。那两个补丁修的是内核 6.15 改名删除的
# 函数（del_timer_sync -> timer_delete_sync、from_timer -> timer_container_of），
# 本分支内核是 6.12，旧名字就是原生 API，新名字在 6.12 头文件里根本不存在，
# 打上反而编不过。6.12 + 当时的 open-app-filter 是博主原版的组合，已被原版证明可编。
# 如果以后这条线换到 6.15+ 内核，再把主线 patches/ 的补丁抄回来。

# ddnsto 只能来自 kenzok8 feed，这里顺手验一下它真的装上了
if [ ! -e "${SRC_DIR}/package/feeds/kenzok8/luci-app-ddnsto" ]; then
  echo "错误：luci-app-ddnsto 不在 package/feeds/kenzok8 下，feeds 安装可能不完整"
  exit 1
fi
echo ">>> luci-app-ddnsto 已就位（kenzok8 feed）"

#=================================================
# [6/6] 校验 Argon 主题（用 luci feed 自带的，不再单独拉源码）
#=================================================

echo "==== [6/6] 校验 Argon 主题 ===="

# 主线把 Argon 单独克隆到 package/，是因为它的复刻目标是 3.2.0（luci master 线），
# 且独立主题仓库当 Feed 用会让 feeds 索引失败。
# 本分支目标是原固件的 Argon 2.4.3-r20250722，它就是 luci feed openwrt-24.10
# 分支自带的 themes/luci-theme-argon（PKG_VERSION 2.4.3 / PKG_RELEASE 20250722，
# 已逐字核对），原版就是从这个 feed 编出来的，直接用 feed 的即可。
ARGON_MK="${SRC_DIR}/package/feeds/luci/luci-theme-argon/Makefile"
if [ ! -f "${ARGON_MK}" ]; then
  echo "错误：luci feed 里找不到 luci-theme-argon，feeds 安装可能不完整"
  exit 1
fi
grep -E '^PKG_VERSION|^PKG_RELEASE' "${ARGON_MK}"
if ! grep -q '^PKG_VERSION:=2.4.3' "${ARGON_MK}"; then
  echo "错误：luci feed 的 Argon 版本不是 2.4.3，与原固件对不上"
  exit 1
fi
echo ">>> Argon 2.4.3 已就位（luci feed openwrt-24.10 分支）"

#=================================================
# 完成
#=================================================

echo "==============================================="
echo "       part1.sh 执行完毕"
echo "==============================================="

echo ">>> LEDE 源码:"
echo "${SRC_DIR}"

echo ">>> part1.sh 完成"
