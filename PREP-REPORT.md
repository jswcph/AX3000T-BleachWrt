# Lede-lite 试点准备报告（2026-12-06）

本目录是「轻量树全机型线」试点的本地准备包，**只做了本地准备，没有动 GitHub、没有触发构建**。
试点机型：`h3c_magic-nx30-pro`（256MB）。内容已按可直接上传的状态整理，
上传清单在文末第 7 节。

---

## 1. 决策汇总（每条都写明依据）

| # | 问题 | 决定 | 依据 |
|---|------|------|------|
| 1 | 底子 | LEDE `19ee13283` 钉住 + luci feed 切 `openwrt-24.10` + 内核 6.12.93 | 复刻线已实测：MemTotal 239100 kB、可用约 107M，与 6 月原版一致 |
| 2 | 插件版本 | passwall / passwall_packages / openclash 三个 feed **拉最新、不钉版**；part1 在构建日志里打印三者实际 HEAD 留痕 | 用户决定（版本不对齐、拉最新） |
| 3 | Go 工具链 | 双路更新，见第 2 节 | Xray-core 26.11.9 的 go.mod 要求 Go 1.27（已抓原文核对），老树时代的 packages feed 只有 1.26.4 |
| 4 | PassWall 组件 | `INCLUDE_Xray=y` 写死；`INCLUDE_SmartDNS` 明确关；`xray-geodata` 不编入（运行时可在线更新） | 用户决定（Xray 要、SmartDNS 不要）；注意 main 的 base.config 里有 INCLUDE_Xray 的禁用行且位于 PassWall 段之后，拼接时后行覆盖前行——lite 已删去该禁用行并在 base.config 里注明 |
| 5 | luci-app-opkg 改名 | 选 `luci-app-package-manager` + `luci-i18n-package-manager-zh-cn` | 已核对 luci 24.10 分支该应用 Makefile：`PKG_PROVIDES:=luci-app-opkg`，po 里有 zh_Hans，符号可生成；选旧名会被 defconfig 静默丢弃 |
| 6 | Argon 重复来源 | 只用 luci feed 自带的 Argon（2.4.3-r20250722，已核对 Makefile），**不加** jerrykuku 的 `luci_theme_argon` feed | 两个同名包源并存必然重复定义；luci feed 版本与 6 月原版一致 |
| 7 | OpenClash 重复来源 | 用 vernesong 官方 feed（核对时 0.48.002），part1 在 `feeds install -a` 后撤掉 luci feed 自带的旧版（0.46.137）安装链接、强制从 openclash feed 重装，并校验来源 | luci 24.10 分支自带 luci-app-openclash 0.46.137，与官方 feed 同名冲突；用户在用的是 vernesong 线（0.47/0.48） |
| 8 | AirConnect 缺源 | 从 `kenzok8/small-package` @ `307b556e` 只复制 `airconnect` + `luci-app-airconnect` 两个目录进 `package/`（不整包引入该 feed），part1 有存在性校验 | 逐个查过：coolsnowwolf 的 luci(24.10)/packages、passwall、passwall_packages、openclash、kenzok8/openwrt-packages 里**都没有**；只有 small-package 有（sbwml 维护，airconnect 1.12.4-1 / luci-app-airconnect 1.0.3-1）。依赖已核对齐全：jansson 在 LEDE 本体 `package/libs/jansson`，libupnp/libflac/shine 在 packages feed。**附带结论：main 的 feed 组合里同样没有这个源，main 的 airconnect=y 极可能一直被静默丢弃**（main 没有硬校验，查不出来） |
| 9 | appfilter / oaf | 不加 appfilter feed、不做去重 | main 的插件集里没有 oaf，不需要；以后加回 oaf 必须同时恢复复刻线的 appfilter 去重逻辑（已在 part1 注释里写明） |
| 10 | kenzok8/openwrt-packages feed | 不加 | main 插件集没有 ddnsto；该 feed 重名包多，只增风险。ddnsto 以后需要时再单独注入（同 AirConnect 方式） |
| 11 | UBI 扩容补丁 | main 的整段 case 块原样搬入 part1（X60 Pro / NX30 Pro / Nokia EA0326GMP，按 DEVICE 生效） | 用户确认这些补丁在 main 上实测有效、原样保留；NX30 Pro 的 perl 已在老树 DTS 上模拟执行通过（ubi 变 `reg = <0x0580000 0x7000000>`，pdt_data/pdt_data_1/exp/plugin 四分区删净） |
| 12 | IMAGE_SIZE | **不改**（见第 5 节风险 1，只是标记） | 老树 filogic.mk 里 NX30 Pro 仍是 `IMAGE_SIZE := 65536k`，main 也没改它；按用户要求只 flag 不动 |
| 13 | 品牌 | base.config 顶部加品牌块：`CONFIG_IMAGEOPT=y`、`CONFIG_VERSIONOPT=y`、`CONFIG_VERSION_DIST="Lede-lite"`、`CONFIG_VERSION_NUMBER="24.10.5"`，带中文注释告诉用户改名改这里；`CONFIG_VERSION_REPO` 不写（保持默认，避免动软件源） | 用户决定（统一叫 Lede-lite + 留可编辑注释）。已核对老树 `package/base-files/image-config.in`：VERSION_DIST 默认 "LEDE"，且受 VERSIONOPT 门控 |
| 14 | 主机名/LAN/WiFi/主题 | main 的 `files/` 覆盖层原样搬入（99-custom-settings 主机名 `OpenWrt`、LAN 192.168.6.1、Argon 配色 98 脚本、背景图 bg.jpg 已校验 md5 一致、腾讯源 97 脚本、sysctl、Tenda 无线脚本） | 用户决定（沿用 main 的主题/背景/配色/WiFi/LAN/主机名惯例） |
| 15 | 插件默认全关 | 新增 `files/etc/uci-defaults/99zz-plugins-default-off`，见第 4 节 | 用户决定 |
| 16 | Mihomo 核心 | main 的编译+写回逻辑原样保留（非 H3C 机型才编，H3C 跳过且 part2 删除 files/etc/openclash） | 与 main 行为一致；宿主机 Go 已升 1.27.4（mihomo 的 go.mod 只要求 1.20，足够） |
| 17 | Ruijie/CMCC/Tenda 的 DTS 注入块 | **本试点不搬**（只搬了 UBI 扩容段） | 试点只有 NX30 Pro（老树本体自带设备定义，无需注入）；其余机型轮到时再按 main 的机制逐台搬入并验证锚点 |

## 2. Go 工具链更新方法（具体）

- **树内 Go（编译 Xray/sing-box 用）**：part1 在 `feeds update -a` 之后、`feeds install -a` 之前，把 `feeds/packages/lang/golang` 整目录替换为 coolsnowwolf/packages @ `57fb205855a52899b79b51cfb02ea7d5d8dc94b7` 的同目录（浅拉取该提交后复制），随后断言 `GO_VERSION_MAJOR_MINOR` 必须等于 `1.27`，不满足直接报错。选这个提交的依据：准备时实际抓取核对，其 `lang/golang/golang/Makefile` 为 Go **1.27.4**（`GO_VERSION_MAJOR_MINOR:=1.27`、patch 4）；且它就是 packages feed 当时的 HEAD，等于把浮动 feed 的 golang 钉死在其余部分继续浮动。Xray-core v26.11.9 的 go.mod 第一行依赖声明为 `go 1.27`（已抓原文核对），1.27.4 满足；sing-box 1.14.7 要求更低。
- **宿主机 Go（编译 Mihomo 用）**：沿用 main 的装法（官方 tarball 装到 /usr/local/go 并校验路径），版本从 main 的 1.25.1 升到当前稳定版 **1.27.4**（准备时查 go.dev 最新稳定版）。

## 3. 符号核对方法（base.config 每个 =y 的出处）

方法：把老树（LEDE 19ee13283）真实检出，在其上按 lite 的 feeds.conf 实际跑了一遍 `scripts/feeds update`（packages / luci;openwrt-24.10 / passwall / passwall_packages / openclash / kenzok8 六个 feed 全部真实克隆），再逐项 grep Makefile / po 目录核对；不是凭记忆写的。准备时各源的实际状态：

- LEDE 本体 `19ee13283`（2026-06-28）：feeds.conf.default 里 luci 生效行确为 `;openwrt-25.12`、24.10 是注释行——part1 的收敛逻辑就是为此写的。
- luci feed（openwrt-24.10 分支）：`luci-theme-argon` 2.4.3-r20250722 ✓；`luci-app-package-manager` 带 PROVIDES ✓、po 有 zh_Hans ✓；`luci-app-argon-config`/`luci-app-frpc`/`luci-app-ttyd` 均在且 po 有 zh_Hans ✓；自带 `luci-app-openclash` 0.46.137（冲突源，处理见决策 7）。
- packages feed（准备时 HEAD `57fb2058`，2026-12-05）：golang 1.27.4 ✓；`net/frp`（frpc）✓；libupnp/flac/shine ✓。
- LEDE 本体：`package/libs/jansson` ✓；`package/system/zram-swap` ✓；NX30 Pro DTS 与 filogic.mk 设备定义 ✓。
- passwall feed（HEAD `74103b6b`）：luci-app-passwall **26.12.1-r1**；INCLUDE_ 选项名逐个核对（`INCLUDE_Xray`、`INCLUDE_SmartDNS` 等与 base.config 写法一致）；LUCI_DEPENDS 与盘点一致（chinadns-ng/dns2socks/microsocks/tcping/lyaml 等）。
- passwall_packages feed（HEAD `f28b7754`）：sing-box 1.14.7、xray-core 26.11.9（go.mod 要求 Go 1.27）✓。
- openclash feed（HEAD `e553e82e`）：luci-app-openclash **0.48.002**，默认配置 `option enable '0'` ✓，po 有中文 ✓。
- small-package（HEAD `307b556e`）：airconnect 1.12.4-1、luci-app-airconnect 1.0.3-1 ✓。

未能在本地做的：完整编译（准备阶段不跑构建）。符号层面的漂移由 part2 的硬校验在 CI 首跑时兜底（校验不过会直接红，不会出包）。

## 4. 插件默认关闭机制（具体）

审计了 main 覆盖层：main 的 uci-defaults（97/98/99/100）只管软件源、Argon、主机名/LAN/WiFi/密码，**没有任何插件自启管理**；而若干插件的 init.d 默认是 enable 的（如 airconnect、frpc），OpenClash 的默认配置本身是 `enable '0'`（已核对官方源）。

lite 新增 `files/etc/uci-defaults/99zz-plugins-default-off`（首次开机执行一次）：
- UCI 层：`passwall.@global[0].enabled='0'`、`openclash.@openclash[0].enable='0'`、airconnect 的 enable 置 0（字段存在时）；
- 服务层：对 `passwall`、`passwall_server`、`openclash`、`frpc`、`airconnect`、`sing-box`、`xray`、`uugamebooster` 逐个 `[ -x ]` 判断后 `disable` + `stop`（sing-box/xray 只关其独立服务入口，作为 PassWall 组件时由 PassWall 自管，不受影响）；
- **有意保留**：ttyd（系统管理工具，用户日常用它管路由器；且试点机型的设备配置本身就不编入 ttyd）、zram-swap（系统内存功能，非插件）、haproxy（PassWall 按需自拉，关其自启无意义且可能干扰 PassWall 的负载均衡开关）。

## 5. 剩余风险

1. **IMAGE_SIZE 标记（按要求只 flag 不改）**：老树 `target/linux/mediatek/image/filogic.mk` 里 NX30 Pro 的 `IMAGE_SIZE := 65536k`，而 UBI 补丁把 ubi 扩到 112MiB——main 同样没改这一行且实测可用，lite 保持与 main 一致、原样保留。若将来 sysupgrade 校验因镜像超 64MiB 报错，先查这一行。
2. **sysctl 大缓冲**：main 的 `files/etc/sysctl.conf` 把 tcp/core 缓冲上限设到 32MiB，对 256MB 机型偏大；按「覆盖层原样搬入」保留，内存实测若吃紧这是第一个可调点。
3. **浮动 feed 漂移**：passwall/passwall_packages/openclash 与 packages、luci 分支都是浮动的，以后构建可能因上游改名/升版失败；缓解：part1 打印 HEAD 留痕、part2 硬校验拦住静默丢包、golang 已钉死。真漂移时按日志里打印的 HEAD 回溯。
4. **golang 覆盖的脆弱点**：覆盖靠「替换 feeds/packages/lang/golang 子目录」实现，若上游将来改目录结构，part1 会在版本断言处报错停下（有意为之，不会带病出包）。
5. **OpenClash 去重依赖 feeds install 的 `-f -p` 语义**：标准用法；part1 末尾有来源校验，装错源会报错。
6. **Mihomo 路径未在本线实测**：代码与 main 逐字一致，但试点机型（H3C）跳过它；第一个非 H3C 机型构建时才真正验证。
7. **其他机型未搬**：Ruijie 四台的 DTS 注入、CMCC 的 FIT+UBI 改写、Tenda 的双镜像头校验都还在 main 的 part1 里，本试点没搬（决策 17）；轮到时逐台搬+验，不要整段盲抄（CMCC 的改写在老树上不适用，盘点已确认）。
8. **97-tencent-opkg-feeds 与版本源**：该脚本会把已知官方源地址改写为腾讯镜像；品牌块没设 VERSION_REPO（保持树默认），两者关系与 main 现状一致，未做额外处理。

## 6. 与复刻线（bleach-2410）的逐文件差异

| 文件 | 差异 |
|------|------|
| `scripts/part1.sh` | 基础仍是复刻线的「钉 LEDE 提交 + luci 收敛到 24.10 + Argon 校验」骨架；新增：宿主机 Go 升 1.27.4、main 的 UBI 扩容 case 段、树内 Go 覆盖、AirConnect 注入、OpenClash 去重、三 feed HEAD 打印；去掉：appfilter feed 与去重、kenzok8 feed（ddnsto 不在 main 插件集）、PassWall 钉版逻辑（改拉最新） |
| `scripts/part2.sh` | 复刻线的固定清单校验 → 改为「按 base+设备配置拼接顺序动态计算应有符号 + 设备关掉的必须没选上」+ 固定校验（内核 6.12 / 品牌名 / kmod-zram / SmartDNS 关 / PassWall 在时 Xray+sing-box 必在 / dnsmasq-full 点名校验）+ 黑名单；新增 main 的 clash_meta 写回逻辑 |
| `config/base.config` | 复刻线是博主插件集；lite 换成 main 的插件集（package-manager 改名、PassWall 组件写死、品牌块、zram 等，见决策表） |
| `config/devices/` | 复刻线是 `xiaomi_mi-router-ax3000t.config`；lite 试点是 `h3c_magic-nx30-pro.config`（用户给的修复版，无 dnsmasq-full 禁用行；且是精简变体：PassWall/OpenClash/ttyd 等整组关掉） |
| `files/` | 复刻线是博主风格 zzz 脚本；lite 是 main 覆盖层原样 + 新增 `99zz-plugins-default-off` |
| `.github/workflows/` | 文件名按老规矩用 `Build-BleachWrt-AX3000T.yml`（分支上能 dispatch）；设备改为 workflow_dispatch 输入（默认 h3c_magic-nx30-pro）；产物/Release 名带 Lede-lite；Release 正文按要求极简（设备、版本、产物名三行）；缓存改为 dl+.ccache 合并一组 restore/save，且 restore 放在 part1 之后（part1 会 rm -rf 源码目录，放前面会被删） |
| `README.md` | 按要求极简（见文件本身） |
| `patches/` | lite 没有（UBI 补丁是 part1 内联 perl，不需要 patches 目录） |

## 7. 上传清单（分支 `lede-lite`，从 bleach-2410 建）

**新增/覆盖上传（共 14 个文件）：**

```
.github/workflows/Build-BleachWrt-AX3000T.yml
README.md
PREP-REPORT.md
scripts/part1.sh
scripts/part2.sh
config/base.config
config/devices/h3c_magic-nx30-pro.config
files/etc/sysctl.conf
files/etc/uci-defaults/97-tencent-opkg-feeds
files/etc/uci-defaults/98-argon-default.sh
files/etc/uci-defaults/99-custom-settings
files/etc/uci-defaults/100-tenda-be12-pro-wireless
files/etc/uci-defaults/99zz-plugins-default-off
files/www/luci-static/argon/background/bg.jpg
```

**建分支后要删掉的复刻线残留（bleach-2410 自带、lite 不用的）：**

```
.github/workflows/Build-BleachWrt-2410-AX3000T.yml   （复刻线工作流，避免在 lite 分支误触发）
config/devices/xiaomi_mi-router-ax3000t.config       （复刻机型配置）
files/etc/uci-defaults/zzz-bleach-default-settings   （博主风默认脚本，与 main 覆盖层冲突）
files/etc/uci-defaults/zzz-bleach-fix-frps
patches/README.md                                    （lite 无 patches 目录，整个 patches/ 可删）
```

**触发方式**：Actions → Build Lede-lite → Run workflow（分支选 lede-lite，device 保持默认 `h3c_magic-nx30-pro`）。
预计时长与复刻线相近（约 3.5 小时）。出包后刷 NX30 Pro，对照 `/proc/meminfo` 的 MemTotal/MemAvailable 与 main 版比（预期 MemTotal 239100 kB、可用约 105–110M）。
