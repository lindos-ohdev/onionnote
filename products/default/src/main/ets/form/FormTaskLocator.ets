import { MdBlock, MdBlockType, MdListItem } from '@ohos/domain';

/**
 * 桌面卡片点击待办跳转到笔记具体位置的纯逻辑定位辅助。
 */
export class FormTaskLocator {
  /** 通过既有 `onScrollToHeading` 通道传递待办定位目标的保留前缀。 */
  public static readonly PREFIX: string = '\u0000task:';

  public static encode(taskText: string): string {
    const clean: string = taskText.trim();
    return clean.length > 0 ? `${FormTaskLocator.PREFIX}${clean}` : '';
  }

  /**
   * 在已解析的 Markdown 块列表中查找包含目标待办文本的块序号（优先匹配列表块，其次任意块）。
   * 未找到返回 -1。
   */
  public static findBlockIndex(blocks: MdBlock[], rawTarget: string): number {
    const target: string = rawTarget.trim().toLowerCase();
    if (target.length === 0) {
      return -1;
    }
    // 第一轮：优先精确匹配任务列表块中的条目文本
    for (let i: number = 0; i < blocks.length; i++) {
      const block: MdBlock = blocks[i];
      if (block.type !== MdBlockType.LIST) {
        continue;
      }
      if (FormTaskLocator.listContains(block.items, target)) {
        return i;
      }
      if (block.rawContent.toLowerCase().indexOf(target) >= 0) {
        return i;
      }
    }
    // 第二轮：兜底匹配任意块原始内容
    for (let i: number = 0; i < blocks.length; i++) {
      if (blocks[i].rawContent.toLowerCase().indexOf(target) >= 0) {
        return i;
      }
    }
    return -1;
  }

  private static listContains(items: MdListItem[], targetLower: string): boolean {
    for (const item of items) {
      const text: string = item.rawLine.trim().toLowerCase();
      if (text.indexOf(targetLower) >= 0) {
        return true;
      }
      if (item.children.length > 0 && FormTaskLocator.listContains(item.children, targetLower)) {
        return true;
      }
    }
    return false;
  }
}
