# 本分支不带任何补丁（有意留空）

主线（LEDE master / 内核 6.18）的 patches/ 里有 001/002 两个补丁，修的是
open-app-filter 内核模块调用的两个函数：

- 001：`del_timer_sync()` → `timer_delete_sync()`
- 002：`from_timer()` → `timer_container_of()`

这两个新名字是内核 6.13/6.15 才引入的，旧名字在 6.15 被删除，所以 6.18 上必须打。

本分支内核是 **6.12.93**：`del_timer_sync` 和 `from_timer` 在 6.12 里就是原生
API，新名字在 6.12 的头文件里根本不存在——把 001/002 抄过来，轻则补丁打不上，
重则编不过。6.12 + 2026-06 的 packages feed 版 open-app-filter 正是博主原版的
组合，已被原版固件证明可编可跑，所以这里留空。

part1.sh 也不会往 open-app-filter 里放任何补丁。
如果以后这条线换到 6.15+ 内核，再把主线 patches/ 的两个补丁抄回来。
