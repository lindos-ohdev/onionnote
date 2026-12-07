import { BusinessError } from '@kit.BasicServicesKit';
import { TaskMetadata } from '@ohos/markdown';
import { VaultPath } from '@ohos/vault';

/** 桌面卡片任务勾选交互事件载荷。 */
export class FormTaskToggleEvent {
  action: string = '';
  path: string = '';
  rawLine: string = '';
}

interface RawFormEvent {
  action?: string;
  path?: string;
  rawLine?: string;
}

/**
 * 桌面服务卡片纯逻辑辅助（无 AbilityKit 运行时依赖，可独立单测）。
 */
export class FormTaskHelper {
  /** 解析卡片交互消息；仅放行合法相对路径的 toggle_task 事件。 */
  public static parseFormEvent(message: string): FormTaskToggleEvent | null {
    const trimmed: string = message.trim();
    if (trimmed.length === 0) {
      return null;
    }
    let parsed: RawFormEvent | null = null;
    try {
      parsed = JSON.parse(trimmed) as RawFormEvent;
    } catch (error) {
      const _err: BusinessError = error as BusinessError;
      return null;
    }
    if (parsed === null || typeof parsed !== 'object') {
      return null;
    }
    const action: string = typeof parsed.action === 'string' ? parsed.action.trim() : '';
    const rawPath: string = typeof parsed.path === 'string' ? parsed.path.trim() : '';
    const rawLine: string = typeof parsed.rawLine === 'string' ? parsed.rawLine : '';
    if (action !== 'toggle_task' || rawPath.length === 0 || rawLine.length === 0) {
      return null;
    }
    // 消费边界强校验：在 normalize 之前拦截绝对路径与父目录逃逸。
    const unixPath: string = rawPath.replace(/\\/g, '/');
    if (unixPath.startsWith('/') || unixPath.indexOf('..') >= 0) {
      return null;
    }
    const safePath: string = VaultPath.normalize(unixPath);
    if (safePath.length === 0 || safePath.startsWith('.') || safePath.indexOf('..') >= 0) {
      return null;
    }
    const ev: FormTaskToggleEvent = new FormTaskToggleEvent();
    ev.action = action;
    ev.path = safePath;
    ev.rawLine = rawLine;
    return ev;
  }

  /** 将指定未勾选任务行切换为已完成；未匹配或已勾选时返回 null。 */
  public static applyFormTaskToggle(content: string, rawLine: string): string | null {
    if (content.length === 0 || rawLine.length === 0) {
      return null;
    }
    const cleanTarget: string = rawLine.endsWith('\r')
      ? rawLine.substring(0, rawLine.length - 1) : rawLine;
    if (!/^\s*[-*+]\s+\[ \]\s/.test(cleanTarget)) {
      return null;
    }
    const toggled: string = TaskMetadata.toggle(cleanTarget, true);
    if (toggled === cleanTarget) {
      return null;
    }
    const lines: string[] = content.split('\n');
    for (let i: number = 0; i < lines.length; i++) {
      const current: string = lines[i];
      const hasCr: boolean = current.endsWith('\r');
      const body: string = hasCr ? current.substring(0, current.length - 1) : current;
      if (body === cleanTarget) {
        lines[i] = hasCr ? `${toggled}\r` : toggled;
        return lines.join('\n');
      }
    }
    return null;
  }
}
