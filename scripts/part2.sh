#!/bin/bash
#=================================================
# part2.sh — 24.10 线
# 功能：合并 通用配置 + 设备配置 生成 .config
#       写入默认系统设置覆盖目录 files/
#       执行 defconfig 解析依赖 + 硬校验关键包（丢了就报错，不静默）
#=================================================
set -e

SRC_DIR="${SRC_DIR:-$(pwd)/openwrt}"
BASE_DIR="$GITHUB_WORKSPACE"   # 仓库根目录（本地调试可自行改成绝对路径）
[ -z "$BASE_DIR" ] && BASE_DIR="$(pwd)"

if [ -z "${DEVICE}" ]; then
  echo "错误：未指定 DEVICE 环境变量（例如 export DEVICE=xiaomi_mi-router-ax3000t）"
  exit 1
fi

DEVICE_CONFIG="${BASE_DIR}/config/devices/${DEVICE}.config"
if [ ! -f "${DEVICE_CONFIG}" ]; then
  echo "错误：找不到设备配置文件 ${DEVICE_CONFIG}"
  echo "请检查 config/devices/ 目录下是否有对应的 .config 文件"
  exit 1
fi

echo "==== 写入通用配置 + 设备配置：${DEVICE} ===="
cat "${BASE_DIR}/config/base.config" "${DEVICE_CONFIG}" > "${SRC_DIR}/.config"

echo "==== 写入默认系统设置覆盖目录 files/ ===="
rm -rf "${SRC_DIR}/files"
mkdir -p "${SRC_DIR}/files"
cp -r "${BASE_DIR}/files/." "${SRC_DIR}/files/"
# 确保首次开机脚本有执行权限（git 有时不保留执行位）
find "${SRC_DIR}/files/etc/uci-defaults" -type f -exec chmod +x {} \;

echo "==== 执行 make defconfig 解析依赖 ===="
cd "${SRC_DIR}"
make defconfig

echo "==== 硬校验：关键包和内核必须选上（防 #5 静默丢包重演）===="
# #5 的教训：base.config 里下划线写法的包名被 kconfig 静默忽略，
# 构建全程绿灯，出的是缺插件的固件。这里逐个核对，缺一个就报错停掉。
REQUIRED_SYMBOLS="
CONFIG_LINUX_6_12=y
CONFIG_PACKAGE_luci-app-passwall=y
CONFIG_PACKAGE_luci-app-oaf=y
CONFIG_PACKAGE_luci-app-turboacc=y
CONFIG_PACKAGE_luci-app-ddnsto=y
CONFIG_PACKAGE_luci-app-eqos=y
CONFIG_PACKAGE_luci-app-mwan3=y
CONFIG_PACKAGE_luci-app-ttyd=y
CONFIG_PACKAGE_luci-app-zerotier=y
CONFIG_PACKAGE_luci-app-wechatpush=y
CONFIG_PACKAGE_luci-app-syncdial=y
CONFIG_PACKAGE_luci-app-ddns=y
CONFIG_PACKAGE_luci-app-package-manager=y
CONFIG_PACKAGE_luci-app-arpbind=y
CONFIG_PACKAGE_luci-app-autoreboot=y
CONFIG_PACKAGE_luci-app-firewall=y
CONFIG_PACKAGE_luci-app-upnp=y
CONFIG_PACKAGE_luci-theme-argon=y
CONFIG_PACKAGE_sing-box=y
CONFIG_PACKAGE_chinadns-ng=y
CONFIG_PACKAGE_dnsmasq-full=y
CONFIG_PACKAGE_haproxy=y
CONFIG_PACKAGE_appfilter=y
CONFIG_PACKAGE_kmod-oaf=y
"
MISSING=""
for sym in ${REQUIRED_SYMBOLS}; do
  if ! grep -q "^${sym}$" .config; then
    MISSING="${MISSING} ${sym}"
  fi
done
# 原版没有、LEDE 默认会塞进来的包，必须保持未选
UNWANTED_SYMBOLS="
CONFIG_PACKAGE_luci-app-ssr-plus=y
CONFIG_PACKAGE_luci-app-vlmcsd=y
CONFIG_PACKAGE_luci-app-filetransfer=y
CONFIG_PACKAGE_luci-app-nlbwmon=y
CONFIG_PACKAGE_luci-app-vsftpd=y
CONFIG_PACKAGE_luci-app-wol=y
CONFIG_PACKAGE_luci-app-accesscontrol=y
CONFIG_PACKAGE_luci-theme-design=y
CONFIG_PACKAGE_luci-app-smartdns=y
CONFIG_PACKAGE_smartdns=y
"
for sym in ${UNWANTED_SYMBOLS}; do
  if grep -q "^${sym}$" .config; then
    MISSING="${MISSING} UNWANTED:${sym}"
  fi
done
if [ -n "${MISSING}" ]; then
  echo "ERROR: defconfig 后关键配置缺失/多余，停止构建：${MISSING}"
  echo ">>> 可能原因：24.10 树里缺对应 feed/包（如 ddnsto/eqos/turboacc），或符号名不对。"
  echo ">>> 先查 feed，再改 base.config，不要放过让构建继续。"
  exit 1
fi
echo ">>> 硬校验通过：内核 6.12 + 关键包 24 项全部选上，多余包均未选"

echo ">>> part2.sh 执行完毕，当前编译设备：${DEVICE}"
