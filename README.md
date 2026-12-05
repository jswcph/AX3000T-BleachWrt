# AX3000T-BleachWrt — 24.10 线

复刻博主正式版 bleachwrt mini 20260629 的小米 AX3000T 固件，GitHub Actions 云编译。

**这是第二条线**，和 LEDE 线（主线，LEDE `bc7f99dd4` / 内核 6.18）并行、不互相动：
复刻目标是 2026 年 6 月 29 日那版——实机记录见 `~/workspace/fw-analysis/bleachwrt-original-live-20261203.md`，
开机可用内存约 107–110M（LEDE 线约 80M）。准备过程的逐项核对证据见 `PREP-REPORT.md`。

## 复刻了什么

- **源码钉住原版时间点**：LEDE `19ee132838ed55d1fbf32fdc59437b2df7def708`（2026-06-28 提交），和原固件 `r7848-94808ff04` 同一时间点；版本默认 24.10.5，成品版本号会显示 `r7848-19ee13283`（只差博主的本地提交号，正常）
- **内核 6.12.93**：该 LEDE 提交的 mediatek 默认内核（KERNEL_PATCHVER=6.12；24.10 官方是 6.6，博主用的是 LEDE 树的 6.12）
- **luci feed 切到 openwrt-24.10 分支**：原版 LuCI 就是这个分支（part1.sh 里改写 feeds.conf）
- **Argon 用 luci feed 自带的 2.4.3-r20250722**：就是 openwrt-24.10 分支 themes/luci-theme-argon 的版本，和原版逐字一致，不再单独克隆主题仓库
- **配置按 6 月实机记录对齐**：`config/base.config` 以 #6 已修好的连字符版为底，正好 16 个 LuCI 应用和原版清单一致（arpbind、autoreboot、ddns、ddnsto、eqos、firewall、mwan3、oaf、package-manager、passwall、syncdial、ttyd、turboacc、upnp、wechatpush、zerotier），sing-box、chinadns-ng、haproxy、dnsmasq-full 都在；**无 luci-app-smartdns、无 smartdns 本体、无 luci-theme-design**（6 月版都没有）
- **PassWall feeds 钉住 2026-06-29**：luci-app-passwall **26.6.2-r1**、sing-box **1.13.14-1**、chinadns-ng **2025.08.09-1**，逐个与原版核对过
- **OpenAppFilter**：appfilter feed 钉住 2026-04-20 提交（luci-app-oaf **6.1.4-r1**，和原版一致；不钉现在已漂到 7.0）；照旧删掉 appfilter feed 与 packages feed 重复的 oaf / open-app-filter 定义，只留 luci-app-oaf
- **ddnsto 从 kenzok8 聚合源补**：luci / LEDE 本体 / packages feed 里都没有 ddnsto，钉住该源 2026-06-29 的提交（luci-app-ddnsto **4.2.2-r1**，和原版一致）；这个源排在 feeds 最后，只补缺、不覆盖 luci feed 的同名包
- **不打 open-app-filter 补丁**：主线的 001/002 补丁修的是内核 6.15 改名的函数，这条线内核 6.12，旧函数名就是原生 API（见 `patches/README.md`）
- **防 #5 重蹈覆辙**：part2.sh 在 defconfig 后硬校验——内核 6.12 + 24 项关键包必须选上、原版没有的包必须未选，缺一个就直接报错停掉，不再静默出没插件的固件

## 包含的插件

PassWall（sing-box）、TurboAcc、mwan3、eqos、ZeroTier、ddns/ddnsto、arpbind、OpenAppFilter、微信推送、自动重启、ttyd、UPnP、多拨；DNS 是 dnsmasq-full + chinadns-ng（**没有 SmartDNS**，6 月版 PassWall 已不带它）；主题 Argon 2.4.3。

**没有**：AdGuardHome、OpenClash、Docker、Python、NAS 套件、SQM、USB 存储——和原固件一样。

## 编译方法

上传到 GitHub 仓库的新分支后：Actions → Build BleachWrt 24.10 AX3000T → Run workflow。约 2–4 小时，编完自动发 Release，产物在 Release 页面下载（sysupgrade tar + `.seed` 配置）。

也可以改提交号再编：workflow_dispatch 里 `lede_commit` / `passwall_commit` 两个输入，不填就用默认钉住的版本；其余 feed 的钉子在 `scripts/part1.sh` 开头。

## 刷完的默认状态

| 项目 | 值 |
|---|---|
| LAN 地址 | 192.168.1.1（原固件默认） |
| root 密码 | `password` |
| 主机名 | `bleachwrt` |
| 时区 / NTP | CST-8 / Asia/Shanghai；ntp1.aliyun.com、ntp.tencent.com、ntp.ntsc.ac.cn、time.apple.com（enable_server 1） |
| WiFi | 默认开启（原版实机 hostapd 在跑） |
| PassWall 等插件 | 默认关闭，手动开启（和原版一样，这也是开机内存大的原因） |

想用自己的习惯（LAN 192.168.6.1、自己的 SSID），改 `files/etc/uci-defaults/99-custom-settings` 里注释掉的那几行就行。

## 目录结构

```
.github/workflows/Build-BleachWrt-2410-AX3000T.yml   # 构建工作流（单设备）
config/base.config                                  # 通用配置（349 个 =y + 9 条 deselect）
config/devices/xiaomi_mi-router-ax3000t.config      # 设备配置（mediatek/filogic）
scripts/part1.sh                                    # 依赖 + 拉源码 + Feeds（含 luci 切分支）
scripts/part2.sh                                    # 合并配置 + files 覆盖 + defconfig + 硬校验
files/etc/uci-defaults/                             # 首次开机脚本
patches/                                            # 本线不用补丁（README 里有说明）
PREP-REPORT.md                                      # 准备过程的核对证据与风险清单
```
