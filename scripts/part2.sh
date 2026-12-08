#!/bin/bash
#=================================================
# part2.sh（Lede-lite 轻量线）
# 拼接设备配置 + 复制自定义文件 + 生成 .config + 硬性校验
#
# 校验原则：base.config 里要求编入的每个软件包，defconfig 之后必须
# 真的在 .config 里是 =y；设备配置里明确关掉的软件包，必须真的
# 没被选上。任何一项不符 → 立即报错终止，绝不静默丢包
#（复刻线和 main 都吃过符号被静默丢弃的亏：39 个下划线符号、
# dnsmasq-full 被设备配置关掉，都是没校验才漏过去的）。
#=================================================
set -e

BASE_DIR="${BASE_DIR:-$GITHUB_WORKSPACE}"
SRC_DIR="${SRC_DIR:-${BASE_DIR}/openwrt}"

if [ -z "${DEVICE:-}" ]; then
  echo "ERROR: DEVICE 环境变量为空"
  exit 1
fi

DEVICE_CONFIG="${BASE_DIR}/config/devices/${DEVICE}.config"
BASE_CONFIG="${BASE_DIR}/config/base.config"

echo "==============================================="
echo "      Lede-lite part2"
echo "==============================================="
echo ">>> 工作目录: ${BASE_DIR}"
echo ">>> 源码目录: ${SRC_DIR}"
echo ">>> 编译设备: ${DEVICE}"
echo ">>> 基础配置: ${BASE_CONFIG}"
echo ">>> 设备配置: ${DEVICE_CONFIG}"

#=================================================
# [1/5] 生成设备 .config（base + 设备配置拼接，设备行在后、可覆盖）
#=================================================

echo "==== [1/5] 生成设备 .config ===="

if [ ! -d "${SRC_DIR}" ]; then
  echo "ERROR: 找不到源码目录 ${SRC_DIR}"
  exit 1
fi

if [ ! -f "${BASE_CONFIG}" ]; then
  echo "ERROR: 找不到基础配置 ${BASE_CONFIG}"
  exit 1
fi

if [ ! -f "${DEVICE_CONFIG}" ]; then
  echo "ERROR: 找不到设备配置 ${DEVICE_CONFIG}"
  exit 1
fi

cat "${BASE_CONFIG}" > "${SRC_DIR}/.config"

echo "" >> "${SRC_DIR}/.config"
echo "#=================================================" >> "${SRC_DIR}/.config"
echo "# Device Config: ${DEVICE}" >> "${SRC_DIR}/.config"
echo "#=================================================" >> "${SRC_DIR}/.config"

cat "${DEVICE_CONFIG}" >> "${SRC_DIR}/.config"

echo ">>> .config 已生成"

#=================================================
# 修订号：换掉 LEDE 默认的 R 年.月.日（例如 R26.05.20）
# base.config 里 CONFIG_VERSION_CODE 留空时，LEDE 的 version.mk
# 会回退到自带修订号，系统里固件版本就会显示成 LEDE 的 R 码。
# 这里在 defconfig 之前把它写成 Frp-GDQ-<构建日期>。
#=================================================
BUILD_DATE="$(date +%Y%m%d)"
if grep -q '^CONFIG_VERSION_CODE=' "${SRC_DIR}/.config"; then
  sed -i "s/^CONFIG_VERSION_CODE=.*/CONFIG_VERSION_CODE=\"Frp-GDQ-${BUILD_DATE}\"/" "${SRC_DIR}/.config"
else
  echo "CONFIG_VERSION_CODE=\"Frp-GDQ-${BUILD_DATE}\"" >> "${SRC_DIR}/.config"
fi
echo ">>> 固件修订号已设为 Frp-GDQ-${BUILD_DATE}"

#=================================================
# [2/5] 复制自定义 files（主题/背景/Argon 默认/LAN/WiFi/插件默认关）
#=================================================

echo "==== [2/5] 复制自定义 files ===="

if [ -d "${BASE_DIR}/files" ]; then
  rm -rf "${SRC_DIR}/files"
  cp -a "${BASE_DIR}/files" "${SRC_DIR}/files"
  echo ">>> 自定义 files 已复制到源码"
else
  echo "ERROR: 找不到自定义 files 目录 ${BASE_DIR}/files"
  exit 1
fi

# Mihomo 核心写回（与 main 一致）：part1 把编好的 clash_meta 放在源码
# 根目录，这里在 files 覆盖之后再放回去；H3C 机型不编 OpenClash，
# 直接删掉 files 里的 openclash 目录。
if [ "${DEVICE:-}" != "h3c_magic-nx30-pro" ]; then
  if [ -f "${SRC_DIR}/clash_meta" ]; then
    mkdir -p "${SRC_DIR}/files/etc/openclash/core"
    cp "${SRC_DIR}/clash_meta" "${SRC_DIR}/files/etc/openclash/core/clash_meta"
    chmod 0755 "${SRC_DIR}/files/etc/openclash/core/clash_meta"
    echo ">>> Mihomo 核心已写回 files"
  else
    echo "ERROR: 找不到 ${SRC_DIR}/clash_meta，part1 的 Mihomo 编译可能失败"
    exit 1
  fi
else
  rm -rf "${SRC_DIR}/files/etc/openclash"
  echo ">>> H3C 机型：已移除 files/etc/openclash"
fi

#=================================================
# [3/5] 生成最终 .config
#=================================================

echo "==== [3/5] 执行 make defconfig ===="

cd "${SRC_DIR}"
make defconfig

echo ">>> defconfig 完成"

#=================================================
# [4/5] 硬性校验（核心部分，失败即终止）
#=================================================

echo "==== [4/5] 校验最终 .config ===="

FINAL_CONFIG="${SRC_DIR}/.config"

# ---- 4a. 按拼接顺序计算每个 CONFIG_PACKAGE_* 符号的最终意图 ----
# 拼接语义是「后面的行覆盖前面的行」，所以逐行扫描 base + 设备配置，
# 记住每个符号最后一次出现的指令（=y 或 is not set）及其来源文件。
#   最终意图 =y           → .config 里必须恰好是 =y
#   最终意图 = 关、且最后一次指令来自「设备配置」
#                         → .config 里必须不是 =y
# base.config 里自己的禁用行不做反向校验：有些组件（如 chinadns-ng）
# 是 PassWall 的硬依赖，会被依赖关系重新选上，main 的禁用块里这类
# 历史行不少，逐行反查只会误报；真正要防的漂移由 4c 的黑名单兜底。
EFFECTIVE="$(mktemp)"
trap 'rm -f "${EFFECTIVE}"' EXIT

awk '
  FNR == 1 { src = (FILENAME ~ /devices/) ? "device" : "base" }
  /^# (CONFIG_[A-Za-z0-9_-]+) is not set[[:space:]]*$/ {
    line = $0
    sub(/^# /, "", line); sub(/ is not set.*$/, "", line)
    state[line] = "unset"; from[line] = src; next
  }
  /^(CONFIG_[A-Za-z0-9_-]+)=y[[:space:]]*$/ {
    line = $0; sub(/=y.*$/, "", line)
    state[line] = "y"; from[line] = src; next
  }
  END { for (s in state) print state[s], from[s], s }
' "${BASE_CONFIG}" "${DEVICE_CONFIG}" > "${EFFECTIVE}"

MISSING=""
WRONGLY_ON=""
while read -r st src sym; do
  case "${sym}" in
    CONFIG_PACKAGE_*) ;;
    *) continue ;;
  esac
  if [ "${st}" = "y" ]; then
    if ! grep -qx "${sym}=y" "${FINAL_CONFIG}"; then
      MISSING="${MISSING} ${sym}"
    fi
  elif [ "${st}" = "unset" ] && [ "${src}" = "device" ]; then
    if grep -qx "${sym}=y" "${FINAL_CONFIG}"; then
      WRONGLY_ON="${WRONGLY_ON} ${sym}"
    fi
  fi
done < "${EFFECTIVE}"

if [ -n "${MISSING}" ]; then
  echo "ERROR: 以下要求编入的软件包在 defconfig 后丢失（符号不存在或依赖不满足）："
  for s in ${MISSING}; do echo "  - ${s}"; done
  exit 1
fi
echo ">>> 要求编入的软件包全部在 .config 中确认 =y"

if [ -n "${WRONGLY_ON}" ]; then
  echo "ERROR: 以下被设备配置明确关掉的软件包仍被选上了："
  for s in ${WRONGLY_ON}; do echo "  - ${s}"; done
  exit 1
fi
echo ">>> 设备配置关掉的软件包确认均未选上"

# ---- 4a2. 目标符号存活校验 ----
# 设备配置里的 CONFIG_TARGET_*（板/子目标/设备）若被 defconfig 丢弃，
# 说明老树里根本没有这台设备（part1 注入没生效、或上游压根不存在，
# 如 Airoha 三台），4a 的软件包校验发现不了这类问题——符号不在
# CONFIG_PACKAGE_* 里。这里逐个核对：设备配置写了 =y 的每个
# CONFIG_TARGET_* 符号，最终 .config 里必须仍是 =y，缺一个就报错。
TARGET_SYMS="$(mktemp)"
trap 'rm -f "${EFFECTIVE}" "${TARGET_SYMS}"' EXIT
grep -oE '^CONFIG_TARGET_[A-Za-z0-9_-]+=y' "${DEVICE_CONFIG}" | sed 's/=y$//' | sort -u > "${TARGET_SYMS}"
TARGET_MISSING=""
while read -r sym; do
  [ -n "${sym}" ] || continue
  if ! grep -qx "${sym}=y" "${FINAL_CONFIG}"; then
    TARGET_MISSING="${TARGET_MISSING} ${sym}"
  fi
done < "${TARGET_SYMS}"
if [ -n "${TARGET_MISSING}" ]; then
  echo "ERROR: 以下目标符号在 defconfig 后丢失（老树缺少该设备支持，检查 part1 的设备注入是否生效）："
  for s in ${TARGET_MISSING}; do echo "  - ${s}"; done
  exit 1
fi
echo ">>> 目标板/子目标/设备符号全部存活"

# ---- 4b. 固定校验 ----
# 内核版本：轻量底子必须是 6.12
if ! grep -qx 'CONFIG_LINUX_6_12=y' "${FINAL_CONFIG}"; then
  echo "ERROR: 最终内核不是 6.12（轻量底子漂移）"
  exit 1
fi
echo ">>> 内核 6.12 已确认"

# 品牌名：base.config 的 CONFIG_VERSION_DIST 必须真的生效
if ! grep -qx 'CONFIG_VERSION_DIST="Frp-GDQ"' "${FINAL_CONFIG}"; then
  echo "ERROR: 固件版本名不是 Frp-GDQ（CONFIG_VERSION_DIST 未生效）"
  exit 1
fi
echo ">>> 固件版本名 Frp-GDQ 已确认"

# 修订号：必须是 Frp-GDQ-<8 位日期>，不能回退成 LEDE 的 R 码
if ! grep -qE '^CONFIG_VERSION_CODE="Frp-GDQ-[0-9]{8}"$' "${FINAL_CONFIG}"; then
  echo "ERROR: 固件修订号不是 Frp-GDQ-<日期>（CONFIG_VERSION_CODE 未生效）"
  exit 1
fi
echo ">>> 固件修订号 Frp-GDQ-<日期> 已确认"

# ZRAM：zram-swap 的内核模块必须在（256MB 机型的内存兜底）
if ! grep -qx 'CONFIG_PACKAGE_kmod-zram=y' "${FINAL_CONFIG}"; then
  echo "ERROR: kmod-zram 没有被选上，zram-swap 无法工作"
  exit 1
fi
echo ">>> ZRAM 已确认"

# SmartDNS 组件：用户明确不要，PassWall 最新版 feed 默认却是开的
if grep -qx 'CONFIG_PACKAGE_luci-app-passwall_INCLUDE_SmartDNS=y' "${FINAL_CONFIG}"; then
  echo "ERROR: PassWall 的 SmartDNS 组件被选上了（要求关闭）"
  exit 1
fi
echo ">>> PassWall SmartDNS 组件确认关闭"

# PassWall 启用时，sing-box 内核必须真的在（PassWall 的唯一内核）。
# Xray 已按用户 2026-12-08 决定全部不带，xray-core 与 INCLUDE_Xray
# 改到下方黑名单里反向校验，防被依赖偷偷带回。
if grep -qx 'CONFIG_PACKAGE_luci-app-passwall=y' "${FINAL_CONFIG}"; then
  if ! grep -qx 'CONFIG_PACKAGE_sing-box=y' "${FINAL_CONFIG}"; then
    echo "ERROR: PassWall 已启用，但 sing-box 没有被选上"
    exit 1
  fi
  echo ">>> PassWall + sing-box 已确认（Xray 不带）"
fi

# dnsmasq-full：OpenClash / PassWall 的 DNS 基础。
# 单独点名校验一次——这个符号就是当年被 NX30 Pro 设备配置
# 一行「is not set」静默关掉、导致过故障的那个。
if ! grep -qx 'CONFIG_PACKAGE_dnsmasq-full=y' "${FINAL_CONFIG}"; then
  echo "ERROR: dnsmasq-full 没有被选上（检查设备配置里是否有它的禁用行）"
  exit 1
fi
echo ">>> dnsmasq-full 已确认"

# ---- 4c. 黑名单：这些包不许出现在固件里 ----
# 2026-12-08 用户点名启用 luci-app-wol 与独立 SmartDNS，已移出黑名单；
# PassWall 的 INCLUDE_SmartDNS 组件仍在 4b 单独校验关闭，与独立包无关。
UNWANTED="
CONFIG_PACKAGE_luci-app-ssr-plus
CONFIG_PACKAGE_luci-app-vlmcsd
CONFIG_PACKAGE_luci-app-filetransfer
CONFIG_PACKAGE_luci-app-nlbwmon
CONFIG_PACKAGE_vsftpd
CONFIG_PACKAGE_luci-app-accesscontrol
CONFIG_PACKAGE_luci-theme-design
CONFIG_PACKAGE_xray-core
CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Xray
"
FOUND_UNWANTED=""
for sym in ${UNWANTED}; do
  if grep -qx "${sym}=y" "${FINAL_CONFIG}"; then
    FOUND_UNWANTED="${FOUND_UNWANTED} ${sym}"
  fi
done
if [ -n "${FOUND_UNWANTED}" ]; then
  echo "ERROR: 以下不想要的软件包被选上了（多半是 LEDE 树默认项漏网）："
  for s in ${FOUND_UNWANTED}; do echo "  - ${s}"; done
  exit 1
fi
echo ">>> 黑名单软件包确认均未出现"

#=================================================
# [5/5] 完成
#=================================================

echo "==== [5/5] part2 完成 ===="
grep -E '^CONFIG_TARGET.*DEVICE.*=y' "${FINAL_CONFIG}" || true
grep -E 'CONFIG_PACKAGE_(luci-app-passwall|luci-app-openclash|luci-theme-argon|luci-app-package-manager|airconnect|zram-swap)=y' "${FINAL_CONFIG}" || true

echo "==============================================="
echo "       part2.sh 执行完毕"
echo "==============================================="
