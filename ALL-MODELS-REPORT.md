# Lede-lite 全机型扩展报告（2026-12-06）

把试点树从 1 台（h3c_magic-nx30-pro）扩展到 Mt7981-Lede main 的全部 25 台，
方式与 main 一致：设备配置全量复制、老树缺的设备支持按 main 自己的机制
移植进 part1.sh。**只做了本地准备，没有动 GitHub、没有触发构建。**
另外修复了试点 run #7 暴露的 PassWall 同名包碰撞 bug（见第 3 节）。

## 0. 结论汇总

| 状态 | 数量 | 机型 |
|------|------|------|
| 可直接构建（老树自带设备支持） | 16 | abt_asr3000、cmcc_rax3000m-emmc、cmcc_rax3000m-nand、cmcc_xr30-emmc、cmcc_xr30-nand、cudy_tr3000-mod、h3c_magic-nx30-pro、jcg_q30-pro、netcore_n60、netcore_n60-pro、nokia_ea0326gmp、qihoo_360t7、ruijie_rg-x60-pro、xiaomi_mi-router-ax3000t、xiaomi_mi-router-wr30u、xiaomi_redmi-router-ax6000 |
| 已移植、待构建验证 | 5 | cmcc_rax3000me-nand、ruijie_rg-x30e、ruijie_rg-x30e-pro、ruijie_rg-x60-107m、ruijie_ew-6000gx-pro |
| 已移植、但构建被已知缺失件阻断 | 1 | tenda_be12-pro（缺 `Build/tenda-mkdualimageheader`，见表内注） |
| 受阻（无可移植机制） | 3 | fiberhome_hg5382a、nokia_xg-040g-md-ubi、nokia_xg-040g-mf-ubi |

## 1. 逐机型表

「配置来源」：除 h3c 外全部与 main 的 `config/devices/` 逐字节一致（脚本比对过）。
「老树支持」指 LEDE `19ee13283` 是否自带该设备的镜像定义 + DTS，
依据 INVENTORY.md（2026-12-05 对钉住提交的逐文件核查）。

| 机型 | 配置来源 | 老树支持 | 移植注入（part1.sh / patches/） | UBI 扩容 | 状态 |
|------|----------|----------|-------------------------------|----------|------|
| abt_asr3000 | main 复制 | 有 | 无 | — | 可直接构建 |
| cmcc_rax3000m-emmc | main 复制 | 有 | 无 | — | 可直接构建 |
| cmcc_rax3000m-nand | main 复制 | 有 | 无 | — | 可直接构建 |
| cmcc_rax3000me-nand | main 复制 | **无**（定义/DTS/overlay 都没有） | 追加 main 的 FIT+UBI 镜像定义全文到 filogic.mk（main 原本是正则替换既有定义，老树无定义可替换，故改为追加，定义文本与 main 的替换文本逐字节一致）；注入 `mt7981b-cmcc-rax3000me.dts` + `mt7981b-cmcc-rax3000me-nousb.dtso`（取自本地新版 master 树，与上游文件一致；DTS include 的 `mt7981b-cmcc-rax3000m.dts` 老树里有） | 定义内含 IMAGE_SIZE 116736k / KERNEL_IN_UBI，即该机型的 UBI 布局 | 已移植、待构建验证。另注意：产物是 `sysupgrade.itb`，工作流收集步只匹配 `*sysupgrade*.bin`，构建此机型前需先改收集步（见第 6 节） |
| cmcc_xr30-emmc | main 复制 | 有 | 无 | — | 可直接构建 |
| cmcc_xr30-nand | main 复制 | 有 | 无 | — | 可直接构建 |
| cudy_tr3000-mod | main 复制 | 有 | 无 | — | 可直接构建，但有 USB 张力标记（第 4 节第 4 条）：配置选的 USB 包若被 base 的 USB 裁剪顶掉，part2 4a 会在首建时报错 |
| fiberhome_hg5382a | main 复制 | **无**（airoha an7581 只有 EVB） | 无可移植内容：main 本身也没有这台的 DTS/镜像/board 文件，它在 main 上靠的是钉住提交之后的上游新增支持 | — | **受阻**：设备支持既不在老树、也不在 main 仓库里，无机制可移植。part2 新增的 4a2 目标符号校验会让它在构建时明确报错，而不是静默打出默认固件 |
| h3c_magic-nx30-pro | **lite 试点版**（用户给的精简修复版，非 main 现行 12 行版） | 有 | 无 | part1 [4/8] case 已有（112M） | 可直接构建（试点机型；run #7 的失败是 PassWall 碰撞，与设备支持无关，已修） |
| jcg_q30-pro | main 复制 | 有 | 无 | — | 可直接构建 |
| netcore_n60 | main 复制 | 有 | 无 | — | 可直接构建 |
| netcore_n60-pro | main 复制 | 有 | 无 | — | 可直接构建 |
| nokia_ea0326gmp | main 复制 | 有 | 无 | part1 [4/8] case 已有（0x980000/0x7680000） | 可直接构建，但有 xray-core 异常标记（第 4 节第 2 条） |
| nokia_xg-040g-md-ubi | main 复制 | **无**（同 fiberhome） | 无可移植内容（同上） | —（其 UBI 布局在不存在的上游 DTS 里） | **受阻**（同 fiberhome） |
| nokia_xg-040g-mf-ubi | main 复制 | **无**（同上） | 无可移植内容（同上） | — | **受阻**（同上）。另：该机硬件应为 AN7583，但 main 的配置选的是 `airoha/an7581` 子目标——按要求原样沿用 main，已在此标记 |
| qihoo_360t7 | main 复制 | 有 | 无 | — | 可直接构建 |
| ruijie_ew-6000gx-pro | main 复制 | 无 | 复制 DTS+DTSI+X60 base DTSI+107m UBI DTSI；追加镜像定义（带 ALT0 RG-X60 New 元数据）；按锚点改 02_network / 11_fix_wifi_mac。整块与 main 逐字节一致（仅 patches 路径变量替换） | 共享 `mt7986a-ruijie-ubi-107m.dtsi`（0x680000/0x6b00000），随 DTS 注入 | 已移植、待构建验证 |
| ruijie_rg-x30e | main 复制 | 无 | 复制 DTS+DTSI+X30 base DTSI；追加镜像定义；按锚点改 02_network / 11_fix_wifi_mac（与 main 逐字节一致） | DTS 内含 UBI `partition@880000` 0x6F80000，IMAGE_SIZE 114688k | 已移植、待构建验证 |
| ruijie_rg-x30e-pro | main 复制 | 无 | 同 X30E 模式（与 main 逐字节一致） | 同 X30E | 已移植、待构建验证 |
| ruijie_rg-x60-107m | main 复制 | 无 | 复制 DTS+X60 DTSI+base DTSI+107m UBI DTSI；追加镜像定义；按锚点改 02_network / 11_fix_wifi_mac（与 main 逐字节一致） | 共享 107m UBI DTSI | 已移植、待构建验证 |
| ruijie_rg-x60-pro | main 复制 | 有 | 无 | part1 [4/8] case 已有（63M→107M） | 可直接构建 |
| tenda_be12-pro | main 复制 | 无设备（mt7987 平台本身在老树里有，BPI-R4 Lite） | main 的块原样移植：复制 DTS、追加镜像定义。块内保留 main 的硬校验：filogic.mk 缺 `Build/tenda-mkdualimageheader` 就报错退出 | DTS 内含 UBI 0xd80000/0x5a00000 | **已移植、但构建被阻断**：`tenda-mkdualimageheader` 在钉住的老树里没有（本地新版 master 快照里也没有），part1 会在构建此机型时明确报错，需先回移植这个镜像 helper；另外 DEVICE_PACKAGES 里的 `kmod-mt7992-firmware`、`kmod-phy-mediatek-2p5g`、`mt7987-2p5g-phy-firmware` 在老树里是否齐备未核实（若缺，part2 4a 会报错）；开源 mt76 对 MT7992 的成熟度是构建与运行层面的未定项（按用户口径：不算移植阻断，算待验证） |
| xiaomi_mi-router-ax3000t | main 复制 | 有 | 无 | — | 可直接构建（复刻线已验证） |
| xiaomi_mi-router-wr30u | main 复制 | 有 | 无 | — | 可直接构建 |
| xiaomi_redmi-router-ax6000 | main 复制 | 有 | 无 | — | 可直接构建 |

UBI 覆盖核对（任务 3）：main 里带 UBI 重定义的机型共 8 台——
x60-pro / nx30-pro / ea0326gmp 走 part1 内联 perl（lite 试点时已搬入，本次复核在位）；
x30e / x30e-pro / x60-107m / ew-6000gx-pro 的 UBI 布局在随 DTS 注入的 DTSI 里（本次已覆盖）；
rax3000me 的 UBI 布局在追加的镜像定义里（KERNEL_IN_UBI + 116736k，本次已覆盖）；
be12-pro 的 UBI 布局在其 DTS 里（已随 DTS 复制）。无遗漏。

## 2. part1.sh 的结构变化

- 新增 `PATCHES_DIR` 变量（默认 `${GITHUB_WORKSPACE}/patches`，工作流里即仓库根的 patches/）。
- 在 [4/8] 的 UBI case 之前插入「设备支持注入」段（移植自 main part1）：
  CMCC 块（带 Lede-lite 适配，见表内注）、锐捷四台块、Tenda 块。
  除 CMCC 块与路径变量外，与 main 逐字节一致（脚本比对验证，见第 5 节）。
- 新增 `patches/` 目录（14 个文件）：main 的 12 个 Ruijie/Tenda DTS/DTSI
  （与 main 逐字节一致）+ CMCC 的 DTS/dtso（取自本地新版 master 树）。
- [6/8] 新增 PassWall 去重 + 同名包碰撞兜底扫描（第 3 节）；
  [8/8] 新增 sing-box / xray-core 来源校验。

## 3. PassWall 碰撞 bug 修复与同名包审计（run #7）

**Bug**：run #7 在 part1 [8/8] 失败（6m50s）：「luci-app-passwall 不在
package/feeds/passwall 下」。根因：LEDE 的 luci feed（openwrt-24.10）自带
一份 luci-app-passwall，`feeds install -a` 按 feeds.conf 顺序先装 luci 版，
官方 passwall feed 的同名包被跳过。与 OpenClash 的碰撞同型，试点时只处理了
OpenClash，漏了 PassWall。

**修复**（part1 [6/8]，紧跟 install -a，与 OpenClash 处理完全同构）：
撤掉 `package/feeds/luci/luci-app-passwall`，执行
`./scripts/feeds install -f -p passwall luci-app-passwall`，
再校验 `package/feeds/passwall/luci-app-passwall` 存在并打印版本。
[8/8] 原有的位置校验保留。

**同类碰撞审计**（本线要求从自定义 feed 取、且可能被 LEDE 自带 feeds
按同名顶替的包）：

| 包 | 应取来源 | 顶替风险 | 证据 | 处理 |
|----|----------|----------|------|------|
| luci-app-passwall | passwall feed（试点核对 26.12.1-r1） | luci feed 自带一份 | run #7 构建日志实证 | 已修：强制从 passwall feed 安装 + [8/8] 校验 |
| luci-app-openclash | openclash feed（0.48.002） | luci feed 自带 0.46.137 | 试点准备时核对 | 试点时已处理，本次保留 |
| sing-box | passwall_packages（1.14.7） | packages feed 排在其前面，同名即被顶替 | 试点时在 passwall_packages 里核对到版本；本地无 feed 克隆可复核 packages feed 是否同名，故按「有则处理」做确定性处理 | 新增兜底扫描强制改源 + [8/8] 新增来源校验（不是从 passwall_packages 装的直接报错） |
| xray-core | passwall_packages（26.11.9，需 Go 1.27+） | 同上 | 同上 | 同上 |
| passwall_packages 其余包（chinadns-ng、dns2socks、microsocks、tcping、geoview、v2ray-plugin、shadowsocks-rust、shadowsocksr-libev、simple-obfs、hysteria、tuic-client 等） | passwall_packages | packages/luci 等 feed 若有同名即被顶替 | 结构性风险（feeds.conf 顺序决定先到先得） | 新增兜底扫描：凡自定义 feed（passwall / passwall_packages / openclash）里有、却被 LEDE 自带 feed 先装上的包，一律强制改从自定义 feed 安装，装不上就报错终止 |
| airconnect / luci-app-airconnect | 本地注入 package/（kenzok8/small-package） | 无（各 feed 均无此包，试点已核对） | 试点核对 | 不变 |

兜底扫描的实现要点：只处理「确实已被别的 feed 装上」的包，其余不动；
扫描范围限三个自定义 feed 的顶层带 Makefile 的目录。

## 4. 配置异常扫描（任务 1）

对全部 25 份设备配置（24 份复制件 + lite 保留的 h3c 版）做了扫描，
**未擅自修改任何复制来的配置**，异常只记录在这里：

1. **dnsmasq**：25 份配置里**没有任何一份**出现 dnsmasq / dnsmasq-full 的
   禁用行。项目历史里记录的那行 `# CONFIG_PACKAGE_dnsmasq-full is not set`
   （main 的 h3c 配置第 43 行）在这份本地 main 克隆里不存在——克隆里的
   h3c 配置只有 12 行；lite 保留的精简版里也没有。结论与先前发现一致：
   NX30 Pro 是唯一出现过 dnsmasq 禁用行的机型，其余 24 台从未有过。
   另外 part2 4b 对每台机型都硬校验 `dnsmasq-full=y`，防线仍在。
2. **nokia_ea0326gmp 的 xray-core 冲突（真异常）**：该配置有
   `# CONFIG_PACKAGE_xray-core is not set`，但没有像 main 的 h3c 配置那样
   同时关掉 `luci-app-passwall_INCLUDE_Xray`。在 main 上这不冲突，因为
   main 的 base.config 全局关 Xray 组件；lite 的 base.config 按用户决定
   写死 `INCLUDE_Xray=y`，该组件会 select xray-core，于是 part2 4a 会把
   xray-core 判为「设备关了却被选上」而报错。**一行补法**（二选一，
   需用户拍板，本次未改）：给该配置补
   `# CONFIG_PACKAGE_luci-app-passwall_INCLUDE_Xray is not set`
   （与 main 的 h3c 配置同款），或删掉 xray-core 的禁用行。
3. **curl / ca-bundle 的观察项**（h3c 精简版与 nokia_ea0326gmp 都关了这两个）：
   若 LEDE 默认包集合把它们重新选上，part2 4a 同样会判「关了却被选上」。
   本地无法跑 defconfig 验证；若首建时在此报错，正确处理是删掉设备配置里
   这两行（纯裁剪行），而不是放宽 4a。
4. **USB 张力**（cudy_tr3000-mod、nokia_xg-040g-md/mf-ubi）：base.config 有
   `# CONFIG_USB_SUPPORT is not set` 及一批 kmod-usb 禁用行；这三台的设备
   配置又选了一批 USB 包（=y 在后，4a 的意图计算以设备行为准）。若 kconfig
   因缺 USB_SUPPORT 把这些包丢掉，4a 会以 MISSING 报错（cudy 首建即见分晓；
   nokia 两台会先被 4a2 的目标校验拦下）。若发生， remedy 是给设备配置补
   `CONFIG_USB_SUPPORT=y`。本次未改。
5. cudy_tr3000-mod 配置里目标三行重复出现了两遍（main 原样），无害，未动。
6. nokia 两台 UBI 配置头部注释提到 main part2 的「USB_DEVICES 列表」机制，
   但 main 现行 part2.sh 里并没有这个机制（已通读核对）——注释是旧的；
   在 lite 里这些 USB 行就是设备配置的一部分，被 part2 动态校验统一覆盖，
   行为等价。
7. nokia_xg-040g-mf-ubi 的子目标问题（选 an7581、硬件应为 AN7583）：
   按要求原样沿用 main，已在表内标记。

## 5. 验证做了什么、没做什么

已做：
- `bash -n` 对 part1.sh / part2.sh 均通过。
- 移植的五个块（X30E / X30E Pro / X60-107M / EW / Tenda）与 main 原文件
  做了脚本化逐字节比对：除 `${GITHUB_WORKSPACE}/patches` → `${PATCHES_DIR}`
  外完全一致。CMCC 块的差异仅限预定的适配（追加式 python + DTS 注入 + 注释）。
- CMCC 的追加 python 已真实执行验证：对一份不含该设备的 filogic.mk
  （本地新版 master 副本）运行两次——第一次正确追加完整定义、校验 grep
  全部通过，第二次正确识别已存在并跳过（幂等）。
- 24 份复制配置、12 份 main patches 文件、2 份 CMCC DTS 文件均做了
  逐字节一致性比对。
- part2 动态校验的通用性：通读 main 的 part2.sh 确认它没有任何设备专属
  必需符号逻辑（只有 h3c 的 Mihomo 分支，lite 早已具备同款处理），故 lite
  part2 的「按拼接顺序动态计算」对 25 台天然通用，无需逐台扩展；
  唯一新增的是 4a2 目标符号存活校验（见下）。

没做（及原因）：
- 锐捷四台的 02_network / 11_fix_wifi_mac 锚点变换**未能对钉住老树做
  机械干跑**：本地 lede 检出只有 .git、无工作区，且该仓库处于安全冻结
  状态（不能跑 git / 检出）。另一份本地 master 快照（ruijie-istore-ref）
  的锚点结构已经漂移（02_network 里是 `ruijie,rg-x60-pro*` 通配、
  11_fix_wifi_mac 里根本没有 x60-pro 条目），拿它验证没有意义。
  老树锚点存在的依据是 INVENTORY.md 2026-12-05 对钉住提交的直接读取
  （02_network 与 11_fix_wifi_mac 里都有与 main 代码预期逐字一致的
  `ruijie,rg-x60-pro)` 块）；且移植代码保留了 main 的「锚点计数必须 =1」
  断言，万一漂移会在 part1 当场报错，不会静默错配。
- 没有跑任何真实构建 / defconfig（本地准备阶段一贯如此，符号层面的
  兜底在 CI 首跑由 part2 硬校验承担）。

## 6. part2.sh 与工作流

part2.sh 本次只加了 **4a2 目标符号存活校验**：设备配置里每个
`CONFIG_TARGET_*=y`（板/子目标/设备）在 defconfig 后必须仍是 =y，
缺一个就报错并提示检查 part1 注入。这是 Airoha 三台（以及任何注入
失效的情况）需要的——原有 4a 只看软件包符号，发现不了设备本身不存在。
对其余 22 台是无害的防线。

工作流（任务 7）：device 是自由文本输入，天然覆盖全部 25 台
（填 `config/devices/` 下的名字即可）；本次只把 25 个机型名补进了
输入描述里。注：main 自己的工作流用的是 21 台的 choice 列表
（不含 fiberhome、nokia 两台 UBI、ew-6000gx-pro），lite 按全机型口径
保留自由文本 + 描述列全名。
**遗留一项**（本次未改，超出 part1/part2 范围）：工作流「收集产物」步
只匹配 `*sysupgrade*.bin`，cmcc_rax3000me-nand 的产物是
`sysupgrade.itb`，构建该机型前需把收集规则放宽（含 .itb）。

## 7. 上传清单（相对试点已上传的 lede-lite 分支内容）

**替换（3 个）：**
```
scripts/part1.sh
scripts/part2.sh
.github/workflows/Build-BleachWrt-AX3000T.yml
```

**新增（39 个）：**
```
ALL-MODELS-REPORT.md
config/devices/abt_asr3000.config
config/devices/cmcc_rax3000m-emmc.config
config/devices/cmcc_rax3000m-nand.config
config/devices/cmcc_rax3000me-nand.config
config/devices/cmcc_xr30-emmc.config
config/devices/cmcc_xr30-nand.config
config/devices/cudy_tr3000-mod.config
config/devices/fiberhome_hg5382a.config
config/devices/jcg_q30-pro.config
config/devices/netcore_n60-pro.config
config/devices/netcore_n60.config
config/devices/nokia_ea0326gmp.config
config/devices/nokia_xg-040g-md-ubi.config
config/devices/nokia_xg-040g-mf-ubi.config
config/devices/qihoo_360t7.config
config/devices/ruijie_ew-6000gx-pro.config
config/devices/ruijie_rg-x30e-pro.config
config/devices/ruijie_rg-x30e.config
config/devices/ruijie_rg-x60-107m.config
config/devices/ruijie_rg-x60-pro.config
config/devices/tenda_be12-pro.config
config/devices/xiaomi_mi-router-ax3000t.config
config/devices/xiaomi_mi-router-wr30u.config
config/devices/xiaomi_redmi-router-ax6000.config
patches/mt7981b-cmcc-rax3000me-nousb.dtso
patches/mt7981b-cmcc-rax3000me.dts
patches/mt7981b-ruijie-rg-x30-base.dtsi
patches/mt7981b-ruijie-rg-x30e-pro.dts
patches/mt7981b-ruijie-rg-x30e-pro.dtsi
patches/mt7981b-ruijie-rg-x30e.dts
patches/mt7981b-ruijie-rg-x30e.dtsi
patches/mt7986a-ruijie-ew-6000gx-pro-107m.dts
patches/mt7986a-ruijie-ew-6000gx-pro.dtsi
patches/mt7986a-ruijie-rg-x60-107m.dts
patches/mt7986a-ruijie-rg-x60-base.dtsi
patches/mt7986a-ruijie-rg-x60.dtsi
patches/mt7986a-ruijie-ubi-107m.dtsi
patches/mt7987a-tenda-be12-pro.dts
```

**不变（已在分支上）**：config/base.config、config/devices/h3c_magic-nx30-pro.config、
files/ 全部、README.md、PREP-REPORT.md。

**建议的验证顺序**：先重跑试点机型 h3c_magic-nx30-pro（验证 PassWall
碰撞修复），再跑 ruijie_rg-x30e（验证移植注入全链路），然后其余机型
逐台放行；tenda_be12-pro 与 Airoha 三台先不要触发（原因见表内注，
触发也会被 part1/part2 明确拦下，不会出坏包）。
