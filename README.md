# Open In Grok Build

在 IntelliJ IDEA 编辑器中按一次快捷键，切换到 Grok Build 的 Agents 窗口，在当前会话右侧的文件卡片里打开本地源码并跳到主光标所在的行和列。也可以右键选择 **Open In Grok Build**。

| 系统 | IDEA 快捷键 | Grok Build 文件搜索 | Grok Build 跳转行列 |
| --- | --- | --- | --- |
| macOS | Option + Shift + O | Command + P | Control + G |
| Windows | Alt + Shift + O | Ctrl + P | Alt + G |

## 安装与使用

1. 使用 IntelliJ IDEA 2025.3 或更新版本。获取或构建插件 ZIP，在 **Settings → Plugins → ⚙ → Install Plugin from Disk** 中选择整个 ZIP。
2. 打开新版 Grok Build 的 Agents 窗口，进入本地会话。macOS 在 **系统设置 → 隐私与安全性 → 辅助功能** 中允许 IntelliJ IDEA。Windows 需要系统自带的 Windows PowerShell 5.1 和 UI Automation，请让两个应用以相同权限级别运行。
3. 在 IDEA 中打开已保存的本地文件，移动光标后按快捷键。多光标时取主光标，选区取活动端。若有未保存的修改，插件会提示先保存。
4. 如需更改快捷键，在 **Settings → Keymap** 中搜索 **Open In Grok Build**。若同时安装了 Switch2Cursor，插件只在两个动作争用编辑器快捷键时排除旧动作 `OpenFileInCursor`。如键位仍冲突，可单独移除旧动作的绑定。

## 工作方式与边界

- 插件使用系统辅助功能，在 Grok Build 内按绝对路径搜索并核对结果，然后在文件卡片输入 `行:列`。路径与位置独立传递，不改写剪贴板，不发送聊天消息，也不向聊天框插入附件。
- 1.0.1 修复了工作区内文件已被选中却提示找不到文件的问题。搜索结果可以显示绝对目录、相对目录或根目录文件名。只有文件卡片的完整路径与 IDEA 一致时才会跳转行列。
- 保持 Grok Build 在前台直至跳转完成。找不到匹配路径、编辑器或行号框时，插件会停止并在 IDEA 提示。若预览 Markdown 等文件，请先切到源码视图。
- 目标是新版 Agents 窗口。经典 Cursor 编辑器、独立 Grok 聊天应用、远程工作区和未落盘的虚拟文件不在支持范围内。依赖中英文界面控件和上表的默认快捷键，客户端更新可能改变这些行为。
- macOS 已在 Grok Build 3.34.14 中文界面验证文件卡片和行列跳转。Windows 脚本通过语法检查，尚未实机验证。

## 构建

使用 JDK 21 和仓库内的 Gradle Wrapper。默认下载 IntelliJ IDEA 2025.3 平台依赖。

```sh
./gradlew buildPlugin verifyPluginStructure
```

也可以复用本机 IDEA。macOS 示例使用 IDE 自带的运行时。

```sh
JAVA_HOME="/Applications/IntelliJ IDEA.app/Contents/jbr/Contents/Home" \
  ./gradlew -PlocalIde="/Applications/IntelliJ IDEA.app/Contents" buildPlugin verifyPluginStructure
```

Windows 在 PowerShell 中执行 `./gradlew.bat buildPlugin verifyPluginStructure`。安装包输出到 `build/distributions/`。
