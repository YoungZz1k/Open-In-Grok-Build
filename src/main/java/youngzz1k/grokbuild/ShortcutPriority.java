package youngzz1k.grokbuild;

import com.intellij.openapi.actionSystem.ActionManager;
import com.intellij.openapi.actionSystem.ActionPromoter;
import com.intellij.openapi.actionSystem.AnAction;
import com.intellij.openapi.actionSystem.CommonDataKeys;
import com.intellij.openapi.actionSystem.DataContext;
import org.jetbrains.annotations.NotNull;

import java.util.List;

/** 仅在两个动作争用编辑器快捷键时排除旧动作，不修改用户键位或禁用旧插件。 */
public final class ShortcutPriority implements ActionPromoter {
    @Override
    public List<AnAction> suppress(@NotNull List<? extends AnAction> actions, @NotNull DataContext context) {
        if (actions.size() < 2 || actions.stream().noneMatch(OpenFileAction.class::isInstance)
                || CommonDataKeys.EDITOR.getData(context) == null || CommonDataKeys.PROJECT.getData(context) == null) {
            return null;
        }
        for (AnAction action : actions) {
            if ("OpenFileInCursor".equals(ActionManager.getInstance().getId(action))) {
                return List.of(action);
            }
        }
        return null;
    }
}
