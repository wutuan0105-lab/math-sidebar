# 数学侧边栏 MathSidebar

独立的数学侧边栏，可编辑数学公式，复制为图片，或复制 Unicode 数学字符作为文字。包含集合空心字母、几何符号、上下标和希腊字母。它无需 EdgeMark，亦不会读取 EdgeMark 的笔记。

## 下载安装

稳定版适用于 macOS。Windows 版正在开发与验证；预览构建请查看对应的 Actions 运行结果。

前往 [Releases 下载页面](https://github.com/wutuan0105-lab/math-sidebar/releases/latest)获取 DMG，打开后将应用拖入 Applications。

## 使用

启动后显示面板和菜单栏的 **ƒx** 图标。关闭面板不会退出程序；再次显示可点击菜单栏图标并选择“显示 / 隐藏数学侧边栏”，或将鼠标停在所选屏幕边缘。可在菜单栏选择左侧或右侧、触发灵敏度（0.2、0.5 或 1 秒），也可关闭边缘触发。拖动窗口标题栏可调整上下位置，拖动窗口边缘可调整大小，偏好会保存在本机。选择“退出数学侧边栏”可结束程序。

“公式图片”提供可视化编辑并复制 PNG；“文字符号”复制可编辑文字。可以搜索部分常用符号的名称、将常用符号加入收藏，并开启“点按即复制”来加快输入。粘贴到微信请按 ⌘V 并手动发送。普通文字中的上下标字符并不完整，复杂排版请使用图片。

## 从源码构建

需要 Apple 芯片 Mac、macOS 15.7 或更高版本和 Xcode 或其命令行工具。资源已随源码包提供，构建过程中不需要安装 npm 包。

```bash
./build.sh
open build/MathSidebar.app
```

脚本产生仅供本地使用的 ad-hoc 签名，不提供 Apple 开发者签名或公证。分发到其他 Mac 时可能被 Gatekeeper 拦截；公开发行前请自行配置开发者签名和公证。此版本仅针对 Apple 芯片构建，未在 Intel Mac 上测试。

## 开源许可

本项目自己编写的部分使用 MIT 许可，见 `LICENSE`。MathLive、KaTeX 和字体使用各自的许可，见 `THIRD-PARTY-NOTICES.md`。MIT 许可中的贡献者署名可在发布前按你的实际情况调整；请保留第三方版权和许可声明。

## Windows 预览版构建

Windows 版使用 Electron，尚处于预览阶段。需要 Windows 10/11 x64 和 Node.js 24。打开 PowerShell：

```powershell
cd Windows
npm ci
npm run package:win
```

生成的 `dist/MathSidebar-win32-x64` 是免安装目录，需保留其中全部文件并运行 `MathSidebar.exe`。鼠标单击系统托盘图标显示或隐藏面板；右击托盘图标可调整左右位置和触发灵敏度。复制后在微信使用 Ctrl+V。Windows 包未经代码签名，系统可能显示安全提示。

Windows 自动构建会进行搜索、收藏和剪贴板的启动冒烟测试，但仍需要在真实电脑上验证边缘触发、多显示器和微信粘贴。
