<div align="center">
  <img src="Docs/icon.png" width="128" height="128" alt="长明应用图标">
  <h1>长明 · MacSleep</h1>
  <p>在菜单栏一键让 Mac 持续运行，合上盖子也不睡眠，关闭后恢复原来的各项时间。</p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14%2B-blue?style=flat-square" alt="macOS 14 及以上">
    <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6">
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green?style=flat-square" alt="MIT 许可证"></a>
  </p>
  <p><a href="README.md">English</a> | <b>简体中文</b></p>
</div>

<p align="center">
  <img width="345" src="Docs/normal.png" alt="普通模式，屏保、使用电池和接通电源分别为 10、5 和 15 分钟">
  <img width="345" src="Docs/awake.png" alt="常亮模式，三项均为永不，可查看普通模式备份">
</p>

长明是一款原生 macOS 菜单栏应用，一次点击即可关闭系统睡眠、屏幕保护程序和自动关屏。合上盖子后 Mac 仍会继续工作，coding agent 和其他耗时任务不会中断。开启前会先备份原来的时间，切回普通模式时逐项恢复。

## 使用场景

- **运行 coding agent**：让 Claude Code、Codex 等本地 agent 处理耗时任务，合上盖子，回来直接看结果。
- **长时间任务**：编译、测试、下载、模型训练和数据处理不会因睡眠而中断。
- **远程访问**：Mac 合盖放在桌上，仍可通过 SSH 或屏幕共享连接。
- **屏幕常亮**：开盖时持续显示看板、日志或演示内容。

## 功能

- **合盖继续运行**：无需外接显示器、键盘或电源。
- **一键切换**普通模式与常亮模式。
- **三项时间分别处理**：屏幕保护程序、电池供电时关屏、接通电源时关屏，各自备份、各自恢复。
- **备份经过校验**：更改设置前先保存备份，恢复后读回确认一致才会清除。
- **每次运行只需授权一次**：不保存密码，不安装常驻特权服务。
- **支持简体中文和英语**，切换语言无需重启。
- **原生实现**：使用 SwiftUI 和 AppKit，无第三方依赖。

## 安装

需要 macOS 14 或更高版本，可构建同时支持 Apple Silicon 和 Intel 的通用应用。目前还没有预构建的安装包，请安装带 Swift 6 的 Xcode 后从源码构建：

```bash
git clone https://github.com/dingdinglz/mac-sleep.git
cd mac-sleep
./Scripts/build.sh
open outputs
```

将 `长明.app` 移到「应用程序」文件夹后打开即可。

构建产物采用本地签名，未经 Apple 公证。从其他 Mac 下载的副本可能会被 Gatekeeper 拦截。

### 卸载

先恢复普通模式。如果开启过「登录时打开」，请将它关闭，然后退出长明并把应用移到废纸篓。

## 使用

1. 打开长明，在 macOS 弹窗中完成管理员授权。取消后仍可查看当前设置，稍后再授权。
2. 点击菜单栏的月亮图标，选择「开启常亮模式」，图标会变为太阳。
3. 点击「恢复普通模式」，重新允许系统睡眠并恢复原来的时间。

右键点击图标可以设置「登录时打开」和「语言」。在面板中按 ⌘R 刷新，按 ⌘Q 退出。

常亮时退出，可以选择「恢复并退出」，也可以选择「直接退出」继续保持常亮。备份会保留到下次打开。

> [!WARNING]
> 开启常亮后，合盖不会再让 Mac 睡眠，它会继续耗电和发热。请将 Mac 放在坚硬、通风的平面上，长时间运行时建议接通电源。放进包里之前，务必先恢复普通模式。离开电脑时请手动锁屏。

## 工作原理

| 项目 | 开启常亮 | 恢复普通 |
| --- | --- | --- |
| 系统睡眠 | `pmset disablesleep 1` | `pmset disablesleep 0` |
| 屏幕保护程序 | 将当前用户在这台 Mac 上的 `com.apple.screensaver` 的 `idleTime` 设为 0 | 恢复原来的时间。如果原来没有这个键，则将其删除 |
| 电池供电时关屏 | `pmset -b displaysleep 0` | 恢复原来的时间。没有电池的 Mac 跳过此项 |
| 接通电源时关屏 | `pmset -c displaysleep 0` | 恢复原来的时间 |

**备份**　更改设置前，长明会将原来的值保存到 `~/Library/Application Support/MacSleep/restore.json` 并校验。如果开启常亮时中途失败，长明会尝试撤销更改。如果恢复不完整，备份会继续保留，重新打开长明并选择「从备份恢复普通模式」即可。

**管理员权限**　更改电源设置需要管理员权限。授权弹窗由 macOS 显示，其中可能出现 `osascript` 字样，长明不会接触到你的密码。获得授权的进程只接受上表中的睡眠开关和关屏时间，并在应用退出时结束。长明不修改 `sudoers`，也不安装后台服务。

设计细节、测试结果和尚未覆盖的场景见[验证记录](Docs/verification.md)。

## 常见问题

### 和 `caffeinate` 有什么区别？

`caffeinate` 在进程运行期间请求 macOS 保持唤醒，但 MacBook 合盖后通常仍会睡眠。长明会禁用系统睡眠，合盖时同样有效。它更改的是电源设置本身，在你恢复之前一直有效，即使选择「直接退出」也不受影响。

### coding agent 运行时可以合盖吗？

可以。选择「开启常亮模式」，确认图标变为太阳后再合盖。只要 Mac 有电，agent 就会继续运行。使用在线模型的 agent 还需要网络保持连接。任务完成后，记得恢复普通模式。

### 为什么「系统设置」里还是原来的时间？

如果切换模式时「系统设置」已经打开，它可能仍显示旧值。按 ⌘Q 退出后重新打开，再查看「锁定屏幕」。长明面板上的刷新按钮读取的始终是当前值。

### 为什么恢复普通模式后显示器仍然不关？

可能有视频播放或演示应用正在阻止关屏。运行 `pmset -g`，查看 `displaysleep` 一行的提示。

### 安装长明之前就已经禁用了睡眠怎么办？

<img align="right" width="228" src="Docs/review.png" alt="首次恢复时可分别选择三项时间">

长明没有你之前的设置记录，因此首次恢复时需要你确认一次。点击「切换到普通模式…」，调整各项时间后选择「应用并切换」。

没有设为「永不」的时间会保持原值，其余各项默认建议 5 分钟。屏幕保护程序会优先采用系统记录的上次时间。此后每次开启常亮，长明都会重新备份实际设置。

<br clear="right">

## 开发

```bash
swift test                    # 运行单元测试
swift run MacSleep --demo     # 体验完整界面，不更改系统设置
./Scripts/build.sh            # 在 outputs/ 中生成通用应用和 ZIP
./Scripts/verify.sh           # 检查打包结果
```

运行 `"outputs/长明.app/Contents/MacOS/MacSleep" --diagnose` 可以查看当前设置，无需管理员权限。

## 参与贡献

欢迎反馈问题和提交 Pull Request。[提交 issue](https://github.com/dingdinglz/mac-sleep/issues) 时，请附上 macOS 版本、Mac 型号和 `--diagnose` 的输出。提交 Pull Request 前，请运行 `swift test` 和以下格式检查：

```bash
xcrun swift-format lint -r --strict Sources Tests Scripts Package.swift
```

## 许可证

长明基于 [MIT 许可证](LICENSE)开源。
