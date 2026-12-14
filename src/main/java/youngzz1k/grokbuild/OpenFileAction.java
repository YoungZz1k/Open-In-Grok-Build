package youngzz1k.grokbuild;

import com.intellij.notification.NotificationGroupManager;
import com.intellij.notification.NotificationType;
import com.intellij.openapi.actionSystem.ActionUpdateThread;
import com.intellij.openapi.actionSystem.AnActionEvent;
import com.intellij.openapi.actionSystem.CommonDataKeys;
import com.intellij.openapi.application.ApplicationManager;
import com.intellij.openapi.editor.Editor;
import com.intellij.openapi.fileEditor.FileDocumentManager;
import com.intellij.openapi.project.DumbAwareAction;
import com.intellij.openapi.project.Project;
import com.intellij.openapi.vfs.VirtualFile;
import org.jetbrains.annotations.NotNull;

import java.io.IOException;
import java.nio.file.Path;
import java.util.concurrent.atomic.AtomicBoolean;

/** 在编辑器线程捕获光标快照，后台完成跨应用跳转。 */
public final class OpenFileAction extends DumbAwareAction {
    private final AtomicBoolean busy = new AtomicBoolean();

    @Override
    public @NotNull ActionUpdateThread getActionUpdateThread() {
        return ActionUpdateThread.BGT;
    }

    @Override
    public void update(@NotNull AnActionEvent event) {
        event.getPresentation().setEnabledAndVisible(
            event.getProject() != null && event.getData(CommonDataKeys.EDITOR) != null);
    }

    @Override
    public void actionPerformed(@NotNull AnActionEvent event) {
        Project project = event.getProject();
        Editor editor = event.getData(CommonDataKeys.EDITOR);
        if (project == null || editor == null || editor.isDisposed()) return;

        var document = editor.getDocument();
        var manager = FileDocumentManager.getInstance();
        VirtualFile file = manager.getFile(document);
        if (file == null || !file.isValid() || !file.isInLocalFileSystem() || file.isDirectory()) {
            warn(project, "请在本机磁盘上的源码文件中使用此快捷键。");
            return;
        }
        if (manager.isDocumentUnsaved(document)) {
            warn(project, "Grok Build 读取磁盘文件。请先保存当前文件，再重新跳转。");
            return;
        }

        Path path = file.toNioPath().toAbsolutePath();
        int offset = editor.getCaretModel().getPrimaryCaret().getOffset();
        int lineIndex = document.getLineNumber(offset);
        // 两端均使用 UTF-16 偏移。按字符算列号，避免制表符、折叠或软换行改变位置。
        int column = offset - document.getLineStartOffset(lineIndex) + 1;
        // 多个项目共用同一个 Grok Build 窗口。上一次跳转完成前，忽略新的跳转请求。
        if (!busy.compareAndSet(false, true)) return;
        ApplicationManager.getApplication().executeOnPooledThread(() -> {
            try {
                GrokSidebar.open(path, lineIndex + 1, column);
            } catch (IOException e) {
                warn(project, e.getMessage());
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            } finally {
                busy.set(false);
            }
        });
    }

    private static void warn(Project project, String message) {
        if (!project.isDisposed()) {
            NotificationGroupManager.getInstance().getNotificationGroup("Open In Grok Build")
                .createNotification("Open In Grok Build", message, NotificationType.WARNING)
                .notify(project);
        }
    }
}
