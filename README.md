# AX3000T-BleachWrt

复刻 [bleachwrt-mini](https://openwrt.mpdn.fun/lede-24.10/mtk/2026-11-27__05-19-46--xiaomi_mi-ax3000t.mini-daily/)（2026-11-27 构建）的小米 AX3000T 固件，GitHub Actions 云编译。

## 复刻了什么

- **源码钉住原版**：LEDE `bc7f99dd449ac05543d8bbbd42b21ddb33c70cae`（2026-11-26 的提交，和原固件 `r8359-bc7f99dd4` 同一版），内核 **6.18.65**
- **配置 1:1 提取**：`config/base.config` 的 349 个包是从原固件 `/usr/lib/opkg/status` 逆向提取的（完整清单见分析报告）
- **PassWall feed 钉住**：`bc622894605a7b4d88028cb172e9807c57e6cdca`（2026-11-23，luci-app-passwall 26.11.23）
- **Argon 主题钉住 v3.2.0**：和原固件里的 Argon 3.2.0-r20261124 同一版。注意它没有走 Feed——它的根 Makefile 末尾有一行 `# call BuildPackage` 注释，LEDE 的 `include/scan.mk` 生成 Feed 索引时会把它当成 BuildPackage 调用解析，导致 `feeds update` 失败；所以 part1.sh 直接把它克隆到源码的 `package/luci-theme-argon/` 目录下，编译时照常被选中。
- **OpenAppFilter 补丁**：LEDE 自带的 packages feed 里的 open-app-filter 内核模块调用了两个在内核 6.15 被改名、旧名字已删除的函数，而构建用的是内核 6.18，上游也没修：`del_timer_sync()` → `timer_delete_sync()`（补丁 001，构建 #2 失败点）、`from_timer()` → `timer_container_of()`（补丁 002，构建 #3 失败点）。part1.sh 会把仓库 `patches/` 下所有补丁放到这个包的 `patches/` 目录下，编译时按文件名顺序自动打上。
- **编译提速**：workflow 缓存了 `dl/` 下载目录和 `.ccache`，编译用满所有核心（`make -j$(nproc)`），`base.config` 里开了 `CONFIG_CCACHE=y`。
- **原版自定义脚本**：`files/etc/uci-defaults/zzz-bleach-*`（Argon 默认主题、菜单分类调整、frps 修复）

## 包含的插件

PassWall（sing-box 1.14.4）、TurboAcc（Flow Offload + FullCone）、mwan3、eqos、ZeroTier、ddns/ddnsto、arpbind、OpenAppFilter、微信推送、自动重启、ttyd、UPnP、多拨；DNS 是 dnsmasq-full + SmartDNS；主题 Argon。

**没有**：AdGuardHome、OpenClash、Docker、Python、NAS 套件、SQM、USB 存储——和原固件一样。

## 开机内存大的原因

和原固件一样：PassWall、SmartDNS、ZeroTier、AppFilter、eqos 等**全部默认关闭**，开机只跑基础系统 + LuCI + mwan3；转发走 MT7981 硬件 PPE/HNAT + Flow Offload。256 MB 内存开机剩 200 MB 以上，需要时在 LuCI 里手动开启。

## 编译方法

Actions → Build BleachWrt AX3000T → Run workflow。约 2–4 小时，编完自动发 Release，产物在 Release 页面下载（sysupgrade tar + `.seed` 配置）。

也可以改提交号再编：workflow_dispatch 里 `lede_commit` / `passwall_commit` 两个输入，不填就用默认钉住的版本。

## 刷完的默认状态

| 项目 | 值 |
|---|---|
| LAN 地址 | 192.168.1.1（原固件默认） |
| root 密码 | `password` |
| WiFi | 默认关闭，在 LuCI 里开启 |
| PassWall / SmartDNS / ZeroTier 等 | 默认关闭，手动开启 |
| 主题 | Argon，中文界面 |

想用自己的习惯（LAN 192.168.6.1、WiFi 开机就有），改 `files/etc/uci-defaults/99-custom-settings` 里注释掉的那几行就行。

## 目录结构

```
.github/workflows/Build-BleachWrt-AX3000T.yml   # 构建工作流（单设备）
config/base.config                               # 通用配置（349 个包）
config/devices/xiaomi_mi-router-ax3000t.config   # 设备配置（mediatek/filogic）
scripts/part1.sh                                 # 依赖 + 拉源码 + Feeds
scripts/part2.sh                                 # 合并配置 + files 覆盖 + defconfig
files/etc/uci-defaults/                          # 首次开机脚本
```
