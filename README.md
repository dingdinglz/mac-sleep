# 长明 · MacSleep

在 Mac 菜单栏切换普通与常亮模式。开启前，长明记下屏幕保护程序和两种供电方式的关屏时间。关闭时，三项时间各自恢复。支持 macOS 14 及以上，适用于 Apple Silicon 和 Intel。

<p align="center">
  <img width="345" src="Docs/normal.png" alt="普通模式，屏保、使用电池和接通电源分别为 10、5 和 15 分钟">
  <img width="345" src="Docs/awake.png" alt="常亮模式，三项均为永不，可查看普通模式备份">
</p>

## 使用

1. 双击 **长明.app**。在系统弹窗内授权一次，本次运行中可以反复切换。取消后仍能查看当前设置，稍后可点「授权本次运行」。
2. 点月亮图标打开面板，选「开启常亮模式」。图标变为太阳后，可点「查看备份」核对原来的时间。
3. 点「恢复普通模式」。长明会重新允许系统睡眠并恢复原来的各项时间。再次双击应用也能打开面板。
4. 退出前可选「恢复并退出」。选「直接退出」会保留当前系统设置，之后再打开仍可恢复。卸载前请先恢复普通模式；若开启了「登录时打开」，请先在右键菜单关闭它。

右键点击菜单栏图标，可选择「登录时打开」。此项默认不主动开启。按 ⌘R 重新读取设置，按 ⌘Q 退出。长明不占用程序坞。

**使用提醒**　常亮会持续耗电。离开电脑时请手动锁屏，合盖携带前请恢复普通模式。应用不更改锁屏密码要求。电源设置会影响整台 Mac，屏幕保护程序只改当前用户在这台 Mac 上的偏好。

## 已经手动开过常亮

<img align="right" width="228" src="Docs/review.png" alt="首次恢复时可分别选择三项时间">

如果首次打开时系统已禁用睡眠，长明无法知道你之前的完整设置。点「切换到普通模式…」，确认三项时间后再应用。你也可以取消，保留现状。

- 已有的非零时间会保留。对已设为「永不」的屏保，优先建议系统记录的上次延迟，否则建议 5 分钟。
- 已设为「永不」的关屏时间默认建议 5 分钟，可单独改成其他值或仍选「永不」。
- 这些时间只作建议。之后每次从普通切到常亮，都会重新保存实际值。

<br clear="right">

## 从源码构建

在 macOS 上安装带 Swift 6 的 Xcode，进入仓库目录执行以下命令。无需第三方依赖。

```bash
swift test
./Scripts/build.sh
./Scripts/verify.sh
open "outputs/长明.app"
```

构建产物为 `outputs/长明.app`、`outputs/MacSleep-1.0.1-macOS.zip` 和对应的 SHA-256 校验文件。可以将应用移到「应用程序」后再开启登录项。本地构建采用 ad-hoc 签名，未做 Developer ID 签名和 Apple 公证。从其他机器下载的构建可能触发 Gatekeeper，建议在自己的 Mac 上从源码构建。

仅查看当前值，且不申请管理员权限，可运行以下命令。

```bash
"outputs/长明.app/Contents/MacOS/MacSleep" --diagnose
```

## 切换与恢复

| 项目 | 开启常亮 | 恢复普通 |
| --- | --- | --- |
| 系统睡眠 | `pmset disablesleep 1` | `pmset disablesleep 0` |
| 屏幕保护程序 | 当前用户、当前主机的 `com.apple.screensaver` 的 `idleTime` 设为 0 | 恢复原秒数。若原来没有这个键，删除新增的键 |
| 电池供电时关屏 | `pmset -b displaysleep 0` | 恢复原分钟数。没有电池配置的 Mac 跳过此项 |
| 接通电源时关屏 | `pmset -c displaysleep 0` | 恢复原分钟数 |

长明只写入有变化的项。电源命令由启动时获授权的进程执行。计时设置参考 Apple 的 [pmset 手册](https://github.com/apple-oss-distributions/PowerManagement/blob/main/pmset/pmset.1) 和 [偏好同步接口](https://developer.apple.com/documentation/corefoundation/cfpreferencessynchronize(_:_:_:))。

**本地备份**保存在 `~/Library/Application Support/MacSleep/restore.json`。首次写入前会将备份刷入磁盘，恢复后读回确认一致，才会清除备份。开启时若某一步失败会尝试回滚。回滚或恢复不完整时，请保留备份，重新打开长明并点「从备份恢复普通模式」。若有其他程序同时更改这些设置，恢复时以保存的备份为准。

**授权范围**仅包含上述电源开关和关屏时间。系统弹窗可能显示 `osascript`，请核对「长明需要本次运行的电源管理权限」提示。应用不读取或保存密码，不修改 `sudoers`，不安装常驻特权服务。授权通道断开或退出应用后，下一次操作需要重新授权。

更多实现说明、调试入口和实际测试结果见 [验证记录](Docs/verification.md)。
