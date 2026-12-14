package youngzz1k.grokbuild;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Base64;
import java.util.Locale;
import java.util.concurrent.TimeUnit;

/** 文件路径和行号作为独立参数传递，不拼接到脚本代码中。 */
final class GrokSidebar {
    private GrokSidebar() {}

    static void open(Path file, int line, int column) throws IOException, InterruptedException {
        if (!Files.isRegularFile(file) || !Files.isReadable(file)) {
            throw new IOException("当前文件无法读取，请确认文件已保存到本机。");
        }
        String os = System.getProperty("os.name", "").toLowerCase(Locale.ROOT);
        boolean mac = os.startsWith("mac");
        String position = line + ":" + column;
        ProcessBuilder builder;
        if (mac) {
            builder = new ProcessBuilder("/usr/bin/osascript", "-l", "JavaScript", "-",
                file.toString(), position);
        } else if (os.startsWith("windows")) {
            String shell = Path.of(System.getenv("SystemRoot"), "System32", "WindowsPowerShell",
                "v1.0", "powershell.exe").toString();
            // 对脚本进行编码，避免 Windows 命令行在传递时破坏非 ASCII 界面文本和引号。
            String script = Base64.getEncoder().encodeToString(
                script("windows.ps1").getBytes(StandardCharsets.UTF_16LE));
            builder = new ProcessBuilder(shell, "-NoProfile", "-NonInteractive", "-STA",
                "-EncodedCommand", script);
            builder.environment().put("IDEA_GROK_FILE", file.toString());
            builder.environment().put("IDEA_GROK_POSITION", position);
        } else {
            throw new IOException("当前版本支持 macOS 和 Windows。");
        }

        Process process = builder.redirectErrorStream(true).start();
        try {
            try (var input = process.getOutputStream()) {
                if (mac) input.write(script("macos.js").getBytes(StandardCharsets.UTF_8));
            }
            if (!process.waitFor(40, TimeUnit.SECONDS)) {
                throw new IOException("Grok Build 跳转超时，请检查桌面端和辅助功能权限。");
            }
            String result = new String(process.getInputStream().readNBytes(2048), StandardCharsets.UTF_8).trim();
            if (process.exitValue() != 0 || !result.equals("OK")) {
                throw new IOException(switch (result) {
                    case "ACCESS" -> "请在系统设置 → 隐私与安全性 → 辅助功能中允许 IntelliJ IDEA 操作 Grok Build。";
                    case "APP" -> "找不到 Grok Build，请先安装并打开新版 Agents 窗口。";
                    case "ACTIVATE" -> "Grok Build 未切到前台，请确认窗口可以正常激活。";
                    case "WINDOW" -> "未识别到 Grok Build 的 Agents 窗口，请先切换到本地会话。";
                    case "FOCUS" -> "窗口焦点已改变，本次跳转已停止。";
                    case "SEARCH" -> "未识别文件搜索框，请检查默认快捷键 " + (mac ? "⌘P" : "Ctrl+P") + "。";
                    case "FILE" -> "未能核对搜索框里的选中项，已停止跳转。请检查搜索结果中的文件名和目录。";
                    case "EDITOR" -> "未确认目标文件卡片，请检查完整路径并切到源码编辑视图。";
                    case "LINE" -> "未确认行列跳转，请在文件卡片按 " + (mac ? "Control+G" : "Alt+G")
                        + " 并输入 " + position + "。";
                    default -> "无法控制 Grok Build，请检查系统自动化权限和桌面端版本。";
                });
            }
        } finally {
            if (process.isAlive()) process.destroyForcibly();
        }
    }

    private static String script(String name) throws IOException {
        try (var stream = GrokSidebar.class.getResourceAsStream("/desktop/" + name)) {
            if (stream == null) throw new IOException("插件资源缺失，请重新安装。");
            return new String(stream.readAllBytes(), StandardCharsets.UTF_8);
        }
    }
}
