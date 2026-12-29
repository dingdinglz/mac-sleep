# 验证记录

2026 年 12 月 29 日，在 Apple Silicon Mac、macOS 26.6.1、Swift 6.3.3 上验证。

## 真机电源设置

设备在测试前已手动设为常亮，长明还没有普通模式备份。经使用者同意，从单独的硬件测试程序调用应用的 `SleepController`、`MacSystem` 和 `AdminSession`，使用隔离的备份目录。测试在系统授权后写入真实电源配置，再通过 `pmset` 和当前用户、当前主机的 `CFPreferences` 读回。

| 步骤 | SleepDisabled | 屏保（秒） | 电池关屏（分） | 接电关屏（分） |
| --- | ---: | ---: | ---: | ---: |
| 测试前 | 1 | 0 | 0 | 0 |
| 确认普通模式时间 | 0 | 300 | 7 | 15 |
| 开启常亮 | 1 | 0 | 0 | 0 |
| 从备份恢复 | 0 | 300 | 7 | 15 |
| 还原测试前状态 | 1 | 0 | 0 | 0 |

整个往返使用同一条授权连接，执行 16 次写入。结束后，独立执行的 `pmset -g custom` 与测试前输出完全一致，`pmset -g` 的 `SleepDisabled` 为 1，`defaults -currentHost read com.apple.screensaver idleTime` 为 0。正式备份目录没有测试记录。

这项测试验证了系统数值和备份恢复。未实际合盖、耗尽电池或等待整晚。后续加入的跨进程互斥保护和备份读回检查使用临时目录和隔离测试验证，未再次请求真机授权。

## 自动化和界面测试

| 检查 | 验证内容 |
| --- | --- |
| `swift test`、`swift test -c release` | 两种配置下各 25 项测试。覆盖命令解析、备份文件完整性、重复点击、写入失败、回退和重新打开后的恢复 |
| `Scripts/check-ui.sh` | 在真实 macOS 桌面上打开独立调试应用，使用内存设置。验证菜单栏按钮收放、LaunchServices 再次打开同一进程、首次选值、查看备份、切换、恢复并退出的逻辑和面板尺寸 |
| `swift run MacSleep --render` | 从实际界面组件生成明暗两套预览，共 14 张，保存在 `outputs/Previews`。首次恢复页使用 AppKit 渲染原生菜单 |
| `Scripts/verify.sh` | 检查 ZIP 校验和、应用元数据、通用架构、代码签名、解压前后的程序和图标，并对解压后的程序运行只读诊断 |
| `xcrun swift-format lint -r --strict Sources Tests Scripts Package.swift` | Swift 源文件格式检查 |

通用包已分别运行 arm64 原生和 x86_64 Rosetta 只读诊断，两份输出一致。未在实体 Intel Mac 上测试。应用采用本地签名，未做 Apple 公证。

调试时可运行 `swift run MacSleep --demo` 手动体验完整流程。演示模式只使用内存数据，不弹出管理员对话框。正式打包时会排除演示、界面检查和预览生成代码。应用不会默认注册登录项，测试也没有更改用户的登录项设置。

## 授权与恢复设计

- 管理员提示由系统的 [AppleScript 标准命令](https://developer.apple.com/library/archive/documentation/AppleScript/Conceptual/AppleScriptLangGuide/reference/ASLR_cmds.html) 提供。启动一个仅在本次运行中使用的 `zsh` 进程，以固定命令调用 `/usr/bin/pmset`。它从一条本机 Unix 套接字连接接收休眠开关或十进制分钟数，不提供任意命令执行接口。
- 套接字放在随机命名的 0700 目录。应用检查对端的有效用户为 root，建立连接后移除监听文件。应用退出或连接关闭时，工作进程因读到 EOF 而退出。连接丢失后，应用须由用户重新授权。
- 屏保时间通过当前用户、当前主机的 `com.apple.screensaver` 偏好读写。未设置和显式的 0 分别表示“继承原设置”和“永不”，恢复时分别处理。应用不读写密码相关偏好。
- 进程内使用 Swift actor 串行执行切换。进程间用独占文件锁保护整个切换过程。备份文件以 0600 权限保存，并经过同步、原子发布和读回确认。无效的备份会阻止写入，避免被新数据覆盖。
- 电源值优先来自 `pmset -g` 和 `pmset -g custom`。如某个配置未列出，只读查询系统电源偏好补全。发现电池却取不到对应时间时停止操作。

## 复测入口

下列长连接测试已通过 310 秒空闲验证。它运行真实的本地进程和通信协议，用记录器代替电源命令，全程不申请管理员权限。

```bash
MACSLEEP_CHECK_LONG_SESSION=1 swift test --filter privateSocketSessionUsesFixedCommandsAndExitsOnEOF
```

**真机写入测试会更改本机电源设置。** 默认测试、构建和验证脚本均不会调用它。只有在明确打算复测上表中的整套过程时，才运行 `Scripts/live-check.sh --confirm-round-trip`。测试要求本机有电池、四项初值与上表一致、没有正式备份。测试会在 `.build/LiveCheck-*/before.json` 中写入初始值，完成后验证并清理临时目录。请勿在真机测试期间同时运行其他电源管理操作。
