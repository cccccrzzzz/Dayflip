# 翻页时钟

macOS 全屏桌面时钟。用 Swift、AppKit 和 Core Animation 实现，无第三方依赖。数字由矢量轮廓绘制，支持 12 和 24 小时制。

双击 `dist/翻页时钟.app` 进入全屏。右键可打开显示菜单，时间格式和大小会保存在应用自己的偏好设置中。应用沿用系统的休眠和锁屏策略，不安装屏保或登录项。

| 操作 | 快捷键 |
| --- | --- |
| 进入或退出全屏 | 双击时钟或按 `F` |
| 回到窗口 | `Esc` |
| 切换 12 和 24 小时制 | `H` |
| 放大、缩小 | `=`、`-` |
| 恢复默认大小 | `0` |
| 退出 | `⌘Q` |

## 本地构建

目标为 macOS 13 及以上。使用包含 Swift 6 的 Xcode，在项目目录运行以下命令。

```sh
swift test
./Scripts/build.sh
```

脚本生成当前 Mac 架构的 Release 应用和图标，并完成本地临时签名。构建产物保存在 `dist/`，不提交到 Git。开发时可运行 `swift run FlipClock --windowed` 从窗口模式启动。

## 渲染和校时

- `ClockReading.swift` 负责本地时间、跨日和跳时判断。每次刷新只安排下一个整分钟的定时器，唤醒、系统校时和时区变化会触发重新同步。
- `DialDigits.swift` 定义十个数字的轮廓和字距。图标也使用同一套数字。`CardArtwork.swift` 将每块牌绘制为一张 8 位灰度图。
- `ClockView.swift` 计算布局并将中缝对齐到物理像素。`FlipCard.swift` 只在数字变化时创建临时半片图层，翻动完成即释放。开启系统“减弱动态效果”后直接换字。

以下命令可用程序本身的渲染代码输出固定时间的预览图，便于对照字形和留白。

```sh
FLIPCLOCK_PREVIEWS="$PWD/dist/samples" swift test --filter DisplayTests.testClockRendersBothFormats
```
