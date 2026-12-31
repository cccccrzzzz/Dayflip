<p align="center">
  <img src="Docs/Screenshots/icon.png" width="96" height="96" alt="Dayflip 应用图标">
</p>

<h1 align="center">Dayflip</h1>

<p align="center">
  <strong>简体中文</strong> · <a href="README.en.md" lang="en">English</a>
</p>

<p align="center">
  <strong>菜单栏里的一张日历，屏幕空闲时的一座翻页钟。</strong><br>
  macOS 13+ · Apple Silicon · Swift / AppKit · <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <a href="https://github.com/cccccrzzzz/Dayflip/releases/latest">下载最新版</a> ·
  <a href="#安装">Homebrew 安装</a> ·
  <a href="#十三款表盘">十三款表盘</a> ·
  <a href="#快捷键">快捷键</a>
</p>

<p align="center">
  <a href="Docs/Screenshots/classic.png"><img src="Docs/Screenshots/classic.png" alt="Classic 经典翻牌，09:41，深色双牌和宽笔画数字" width="560"></a><br>
  <strong>Classic · 经典翻牌</strong>　每过一分钟，数字沿中缝翻下。
</p>

## 安装

发布包适用于运行 **macOS 13 或更高版本的 Apple Silicon Mac**。应用菜单目前使用简体中文。用 [Homebrew](https://brew.sh/zh-cn/) 安装后即可打开。

```sh
brew install --cask cccccrzzzz/tap/dayflip
open -a Dayflip
```

也可以从 [GitHub Releases](https://github.com/cccccrzzzz/Dayflip/releases/latest) 下载带有 `macOS-arm64` 的 ZIP，解压后把 `Dayflip.app` 拖进「应用程序」。

> [!NOTE]
> 发布包使用本地临时签名（ad hoc），尚未通过 Apple 公证。首次打开若 macOS 提示无法验证开发者，请先核对下载来源和文件校验值。确认信任后，可按 [Apple 的说明](https://support.apple.com/zh-cn/102445) 前往「系统设置 → 隐私与安全性」，点按「仍要打开」。

## 第一次使用

打开后，先看菜单栏右侧。当天的日号就是 Dayflip 的入口。若图标被折叠，再次打开应用即可呼出菜单。Dayflip 不会自动添加登录项，重启 Mac 后需重新打开。

- **点一下日号**，选择「打开全屏时钟」。按 `←` 或 `→` 换表盘，按住空格看月日，松开回到时间。移动鼠标即可收起。
- **悬停在日号上**，查看当月日历。指向任意一天，右上角会显示对应的农历。按住 `⌥` 点按菜单栏日号，可复制当天的日期，例如 `2026-12-29`。
- **让 Mac 空闲 5 分钟**，所有屏幕会一起显示时钟。移动鼠标、点击、滚动或按键即可退出自动显示。在「空闲后显示」中可以调整等待时间或选择「从不」，也可以用「暂停自动显示 1 小时」临时关闭。

## 十三款表盘

默认表盘是上方的 [Classic · 经典翻牌](Docs/Screenshots/classic.png)。十三张截图都定在 **09:41**，方便比较字形。点图可放大。手动打开和空闲显示都会沿用上次选中的表盘。

<table>
  <tr>
    <td width="50%" align="center">
      <a href="Docs/Screenshots/ghost.png"><img src="Docs/Screenshots/ghost.png" alt="Ghost 无框悬字，纯黑背景上的白色数字"></a>
      <br><strong>Ghost · 无框悬字</strong><br>新旧数字交叉淡化
    </td>
    <td width="50%" align="center">
      <a href="Docs/Screenshots/mono.png"><img src="Docs/Screenshots/mono.png" alt="Mono 瑞士排版，白底细字与冒号"></a>
      <br><strong>Mono · 瑞士排版</strong><br>数字与分隔符一起轻移
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/departures.png"><img src="Docs/Screenshots/departures.png" alt="Departures 航站楼，四块独立的机械数字牌"></a>
      <br><strong>Departures · 航站楼</strong><br>只翻动有变化的数位
    </td>
    <td align="center">
      <a href="Docs/Screenshots/studio.png"><img src="Docs/Screenshots/studio.png" alt="Studio 机械桌钟，石墨色面板与金属转轴"></a>
      <br><strong>Studio · 机械桌钟</strong><br>翻页落定时轻轻回弹
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/matrix.png"><img src="Docs/Screenshots/matrix.png" alt="Matrix 琥珀点阵，暖色圆形灯点组成数字"></a>
      <br><strong>Matrix · 琥珀点阵</strong><br>一道微光从上往下扫出数字
    </td>
    <td align="center">
      <a href="Docs/Screenshots/pixel.png"><img src="Docs/Screenshots/pixel.png" alt="Pixel 像素街机，薄荷色方块字与阶梯形阴影"></a>
      <br><strong>Pixel · 像素街机</strong><br>方块散开，再聚成新数字
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/glass.png"><img src="Docs/Screenshots/glass.png" alt="透明数字折射蓝紫色背景"></a>
      <br><strong>Glass · 液态玻璃</strong><br>系统玻璃沿数字轮廓折射背景
    </td>
    <td align="center">
      <a href="Docs/Screenshots/braun.png"><img src="Docs/Screenshots/braun.png" alt="暖白圆表盘，黑色时分针与黄色秒针"></a>
      <br><strong>Braun · 工业指针</strong><br>黄秒针逐秒步进，按住空格看月日
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/terminal.png"><img src="Docs/Screenshots/terminal.png" alt="黑底绿色等宽数字和方块光标"></a>
      <br><strong>Terminal · 绿色终端</strong><br>逐字显现，光标闪烁
    </td>
    <td align="center">
      <a href="Docs/Screenshots/nixie.png"><img src="Docs/Screenshots/nixie.png" alt="四支橙红色辉光管和玻璃外壳"></a>
      <br><strong>Nixie · 辉光管</strong><br>只有变化的灯管重新点亮
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/word.png"><img src="Docs/Screenshots/word.png" alt="米色纸面上写着九点四十一分，下面是巳时朱印"></a>
      <br><strong>Word · 中文时刻</strong><br>中文报时配十二时辰朱印
    </td>
    <td align="center">
      <a href="Docs/Screenshots/metro.png"><img src="Docs/Screenshots/metro.png" alt="时代广场车站标牌风格，大号白字配彩色线路圆标"></a>
      <br><strong>NYC Metro · 纽约地铁</strong><br>纽约地铁标牌风格，显示 Mac 本地时间
    </td>
  </tr>
</table>

Glass 在 macOS 26 及以上使用系统 Liquid Glass，旧系统显示半透明矢量数字。开启「减少透明度」后，数字接近不透明。开启「减弱动态效果」后，Braun 隐藏秒针，Terminal 光标保持常亮。

## 快捷键

以下快捷键适用于**手动打开**的时钟。右键点击表盘也能打开显示菜单。空闲时自动出现的时钟会在按键时关闭。

| 操作 | 按键 |
| --- | --- |
| 切换表盘 | `←` / `→` |
| 暂时查看月日 | 全屏时按住空格 |
| 切换单窗口与多屏全屏 | `F` 或双击时钟 |
| 切换 12 / 24 小时制 | `H` |
| 放大、缩小、恢复默认大小 | `=` / `-` / `0` |
| 收起全屏时钟 | `Esc` 或移动鼠标 |
| 关闭时钟，保留菜单栏日号 | `⌘W` |
| 退出 Dayflip | `⌘Q` |

## 使用细节

- **时间与显示**　默认使用 24 小时制。「时钟大小」提供 15 档，拖动滑杆可在所有屏幕同步预览。夜间调暗默认在 22:00 至次日 07:00 生效，只调暗表盘，屏幕硬件亮度保持不变。
- **锁屏与休眠**　Dayflip 遵循系统设置。如果还没看到时钟就黑屏了，请把空闲等待时间调得比系统锁屏和熄屏时间短。播放视频等操作可能延后自动显示。
- **隐私**　空闲检测只查询距离上次输入的时间，月历按本地日期计算，无需读取按键内容或系统日程。只有按住 `⌥` 点按日号才会写入剪贴板。

## 从源码构建

使用带有 Swift 6 的 Xcode，在仓库根目录运行以下命令。生成的应用位于 `dist/Dayflip.app`。

```sh
swift test
./Scripts/build.sh
```

[开发笔记](Docs/Development.md) 介绍了多屏布局、翻页动画、校时与[截图生成方法](Docs/Development.md#更新表盘截图)。遇到问题欢迎[提交反馈](https://github.com/cccccrzzzz/Dayflip/issues)，请附上 macOS 版本、表盘名称和复现步骤。

## 许可证

Dayflip 采用 [MIT 许可证](LICENSE)。Copyright © 2026 RuiziChen.

---

[查看其他 Mac 小工具及安装说明](https://github.com/cccccrzzzz/homebrew-tap)
