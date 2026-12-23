import { DesignDialogHandle, DesignDialogKind, DialogHostParams } from './DialogHost';
import { VaultViewModel } from '../../viewmodel/VaultViewModel';

/**
 * 打开「批量移动到目录」对话框（复用系统 openCustomDialog 的 MOVE 场景）。
 * 从 DesignIndex 抽出以避免污染 god-file，搜索页与笔记列表共用。
 */
export function openBatchMoveDialog(ui: UIContext, vm: VaultViewModel,
  handle: DesignDialogHandle, paths: string[], onDone: () => void,
  onOpenChange: (open: boolean) => void): void {
  if (paths.length === 0) {
    return;
  }
  const params: DialogHostParams = new DialogHostParams();
  params.kind = DesignDialogKind.MOVE;
  params.targetPaths = paths.slice();
  params.vm = vm;
  params.onNoteMutated = (): void => {
    onDone();
  };
  onOpenChange(true);
  handle.open(ui, params, (): void => {
    onOpenChange(false);
  });
}
