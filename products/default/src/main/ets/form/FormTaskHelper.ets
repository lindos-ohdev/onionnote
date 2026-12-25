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
  params?: RawFormEvent;
}

/**
 * 桌面服务卡片纯逻辑辅助（无 AbilityKit 运行时依赖，可独立单测）。
 */
export class FormTaskHelper {
  public static readonly DIM_1X2: string = '1*2';
  public static readonly DIM_2X2: string = '2*2';
  public static readonly DIM_2X4: string = '2*4';
  public static readonly DIM_4X4: string = '4*4';
  public static readonly SCOPE_TODAY: string = 'today';
  public static readonly SCOPE_ALL: string = 'all';

  /** 规范化卡片待办范围（today=今日待办，all=全库待办）。 */
  public static normalizeScope(raw: Object | undefined | null): string {
    return raw === FormTaskHelper.SCOPE_ALL ? FormTaskHelper.SCOPE_ALL : FormTaskHelper.SCOPE_TODAY;
  }

  /** 在今日待办与全库待办之间切换。 */
  public static toggleScope(current: string): string {
    return current === FormTaskHelper.SCOPE_ALL ? FormTaskHelper.SCOPE_TODAY : FormTaskHelper.SCOPE_ALL;
  }

  /** 从 HarmonyOS FormKit 回调消息提取真实业务载荷（优先 params，防止顶层重复键 `"action":"message"` 覆盖）。 */
  private static unwrapEvent(message: string): RawFormEvent | null {
    const trimmed: string = message.trim();
    if (trimmed.length === 0) {
      return null;
    }
    try {
      const parsed: RawFormEvent | null = JSON.parse(trimmed) as RawFormEvent;
      if (parsed === null || typeof parsed !== 'object') {
        return null;
      }
      if (parsed.params !== undefined && parsed.params !== null && typeof parsed.params === 'object') {
        return parsed.params;
      }
      return parsed;
    } catch (_err) {
      return null;
    }
  }

  /** 判断卡片事件是否为切换范围动作（toggle_scope）。 */
  public static isToggleScopeEvent(message: string): boolean {
    const payload: RawFormEvent | null = FormTaskHelper.unwrapEvent(message);
    return payload !== null && payload.action === 'toggle_scope';
  }

  /** 判断相对路径是否属于今日日记。 */
  public static isTodayDailyPath(path: string, todayKey: string): boolean {
    if (todayKey.length === 0) {
      return false;
    }
    const norm: string = path.replace(/\\/g, '/');
    return norm.indexOf(todayKey) >= 0;
  }

  /** 解析卡片交互消息；仅放行合法相对路径的 toggle_task 事件。 */
  public static parseFormEvent(message: string): FormTaskToggleEvent | null {
    const payload: RawFormEvent | null = FormTaskHelper.unwrapEvent(message);
    if (payload === null) {
      return null;
    }
    const action: string = typeof payload.action === 'string' ? payload.action.trim() : '';
    const rawPath: string = typeof payload.path === 'string' ? payload.path.trim() : '';
    const rawLine: string = typeof payload.rawLine === 'string' ? payload.rawLine : '';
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

  /** 双向切换指定任务行（`[ ]` ↔ `[x]`），供开启「显示已完成」的卡片直接取消勾选。 */
  public static applyFormTaskToggleAny(content: string, rawLine: string): string | null {
    if (content.length === 0 || rawLine.length === 0) {
      return null;
    }
    const cleanTarget: string = rawLine.endsWith('\r')
      ? rawLine.substring(0, rawLine.length - 1) : rawLine;
    const match: RegExpMatchArray | null = cleanTarget.match(/^\s*[-*+]\s+\[([ xX])\]\s/);
    if (match === null) {
      return null;
    }
    const nextDone: boolean = match[1] === ' ';
    const toggled: string = TaskMetadata.toggle(cleanTarget, nextDone);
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

  /** 规范化快捷待办标签（如 `task` → `#task`；空串表示不追加；包含空格取首段）。 */
  public static normalizeTaskTag(raw: string): string {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return '';
    }
    const token: string = trimmed.split(/\s+/)[0];
    if (token.length === 0 || token === '#') {
      return '';
    }
    return token.startsWith('#') ? token : `#${token}`;
  }

  /** 规范化待办插入标题路径（如 `待办事项/今日新增` → `['待办事项', '今日新增']`；空则默认 `['待办事项']`）。 */
  public static parseHeadingPath(raw: string): string[] {
    const parts: string[] = raw.split('/')
      .map((s: string): string => s.trim())
      .filter((s: string): boolean => s.length > 0);
    return parts.length > 0 ? parts : ['待办事项'];
  }

  private static findHeadingInRange(
    lines: string[],
    startIdx: number,
    endIdx: number,
    keyword: string,
    minLevel: number
  ): number {
    let inFence: boolean = false;
    for (let i: number = startIdx; i < endIdx; i++) {
      const cleaned: string = lines[i].replace(/^\uFEFF/, '');
      if (/^\s*```/.test(cleaned)) {
        inFence = !inFence;
        continue;
      }
      if (inFence) {
        continue;
      }
      const m: RegExpMatchArray | null = cleaned.match(/^\s*(#{1,6})\s*(.*)$/);
      if (m === null || m[1].length < minLevel) {
        continue;
      }
      if (m[2].trim().indexOf(keyword) >= 0) {
        return i;
      }
    }
    return -1;
  }

  private static headingLevelOf(line: string): number {
    const m: RegExpMatchArray | null = line.replace(/^\uFEFF/, '').match(/^\s*(#{1,6})\s*/);
    return m !== null ? m[1].length : 2;
  }

  private static findSectionEnd(lines: string[], headingIdx: number, headingLevel: number): number {
    let inFence: boolean = false;
    for (let i: number = headingIdx + 1; i < lines.length; i++) {
      if (/^\s*```/.test(lines[i])) {
        inFence = !inFence;
        continue;
      }
      if (inFence) {
        continue;
      }
      const m: RegExpMatchArray | null = lines[i].match(/^\s*(#{1,6})\s+/);
      if (m !== null && m[1].length <= headingLevel) {
        return i;
      }
    }
    return lines.length;
  }

  private static makeHashes(level: number): string {
    const clamped: number = Math.max(1, Math.min(6, level));
    let s: string = '';
    for (let i: number = 0; i < clamped; i++) {
      s += '#';
    }
    return s;
  }

  /**
   * 将快捷待办插入今日日记的指定标题路径下（默认 `待办事项`，支持多级如 `待办事项/今日新增`）。
   * 缺失任意层级标题时自动补建；insertTop=true 时插在标题紧下方，false 时追加到段末。
   */
  public static appendTaskToDailyNote(
    existingContent: string,
    taskText: string,
    todayKey: string,
    taskTag: string = '',
    headingPathRaw: string = '待办事项',
    insertTop: boolean = false
  ): string | null {
    const clean: string = taskText.replace(/\r?\n/g, ' ').trim();
    if (clean.length === 0) {
      return null;
    }
    const tag: string = FormTaskHelper.normalizeTaskTag(taskTag);
    const hasTag: boolean = tag.length > 0
      && new RegExp(`(^|\\s)${tag.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(\\s|$)`).test(clean);
    const finalText: string = tag.length > 0 && !hasTag ? `${tag} ${clean}` : clean;
    const line: string = `- [ ] ${finalText}`;
    const segments: string[] = FormTaskHelper.parseHeadingPath(headingPathRaw);

    if (existingContent.trim().length === 0) {
      const blocks: string[] = [`# ${todayKey}`];
      for (let i: number = 0; i < segments.length; i++) {
        blocks.push(`${FormTaskHelper.makeHashes(2 + i)} ${segments[i]}`);
      }
      blocks.push(line);
      return `${blocks.join('\n\n')}\n`;
    }

    const useCrlf: boolean = existingContent.indexOf('\r\n') >= 0;
    const eol: string = useCrlf ? '\r\n' : '\n';
    const lines: string[] = existingContent.replace(/\r\n/g, '\n').split('\n');

    let rangeStart: number = 0;
    let rangeEnd: number = lines.length;
    let parentHeadingIdx: number = -1;
    let parentLevel: number = 1;
    let matchedCount: number = 0;

    for (let s: number = 0; s < segments.length; s++) {
      const minLvl: number = s === 0 ? 1 : parentLevel + 1;
      const found: number = FormTaskHelper.findHeadingInRange(lines, rangeStart, rangeEnd, segments[s], minLvl);
      if (found < 0) {
        break;
      }
      parentHeadingIdx = found;
      parentLevel = FormTaskHelper.headingLevelOf(lines[found]);
      rangeStart = found + 1;
      rangeEnd = FormTaskHelper.findSectionEnd(lines, found, parentLevel);
      matchedCount++;
    }

    // 全部路径已命中：按 insertTop 决定插入到标题紧下方还是段末
    if (matchedCount === segments.length && parentHeadingIdx >= 0) {
      if (insertTop) {
        let insertAt: number = parentHeadingIdx + 1;
        while (insertAt < rangeEnd && lines[insertAt].trim().length === 0) {
          insertAt++;
        }
        lines.splice(insertAt, 0, line);
      } else {
        let insertAfter: number = parentHeadingIdx;
        for (let i: number = rangeEnd - 1; i > parentHeadingIdx; i--) {
          if (lines[i].trim().length > 0) {
            insertAfter = i;
            break;
          }
        }
        lines.splice(insertAfter + 1, 0, line);
      }
      return lines.join(eol);
    }

    // 部分命中：在已命中的父标题段内补建缺失的子标题并写入
    if (matchedCount > 0 && parentHeadingIdx >= 0) {
      const missing: string[] = [];
      let baseLevel: number = parentLevel + 1;
      for (let s: number = matchedCount; s < segments.length; s++) {
        missing.push(`${FormTaskHelper.makeHashes(baseLevel)} ${segments[s]}`);
        baseLevel++;
      }
      missing.push(line);
      let insertAfter: number = parentHeadingIdx;
      for (let i: number = rangeEnd - 1; i > parentHeadingIdx; i--) {
        if (lines[i].trim().length > 0) {
          insertAfter = i;
          break;
        }
      }
      const insertLines: string[] = insertAfter > parentHeadingIdx ? [''].concat(missing) : missing;
      lines.splice(insertAfter + 1, 0, ...insertLines);
      return lines.join(eol);
    }

    // 完全未命中：在文末按完整层级路径新建标题并写入
    const trimmedEnd: string = existingContent.replace(/\r\n/g, '\n').replace(/\s+$/, '');
    const body: string = trimmedEnd.split('\n').join(eol);
    const tailParts: string[] = [];
    for (let i: number = 0; i < segments.length; i++) {
      tailParts.push(`${FormTaskHelper.makeHashes(2 + i)} ${segments[i]}`);
    }
    tailParts.push(line);
    return `${body}${eol}${eol}${tailParts.join(`${eol}${eol}`)}${eol}`;
  }

  /** 将 HarmonyOS FormDimension 枚举值（1..4）或字符串规范化为尺寸编码。 */
  public static normalizeDimension(raw: Object | undefined | null): string {
    if (raw === 1 || raw === '1' || raw === '1*2') {
      return FormTaskHelper.DIM_1X2;
    }
    if (raw === 3 || raw === '3' || raw === '2*4') {
      return FormTaskHelper.DIM_2X4;
    }
    if (raw === 4 || raw === '4' || raw === '4*4') {
      return FormTaskHelper.DIM_4X4;
    }
    return FormTaskHelper.DIM_2X2;
  }

  /** 生成紧凑的待办来源标签（用于 4*4 大卡显示）。 */
  public static shortSourceLabel(path: string, todayKey: string): string {
    const norm: string = path.replace(/\\/g, '/');
    if (todayKey.length > 0 && norm.indexOf(todayKey) >= 0) {
      return '今日日记';
    }
    const base: string = VaultPath.basename(norm);
    const noExt: string = base.endsWith('.md') ? base.substring(0, base.length - 3) : base;
    if (noExt.length > 6) {
      return `${noExt.substring(0, 6)}…`;
    }
    return noExt;
  }

  /** 过滤模板目录与隐藏目录（如 `.history/`、`.trash/`、`.obsidian/`），避免快照或占位符任务出现在桌面卡片。 */
  public static isTemplatePath(path: string): boolean {
    const norm: string = path.replace(/\\/g, '/').toLowerCase();
    if (norm.startsWith('.') || norm.indexOf('/.') >= 0) {
      return true;
    }
    return norm.startsWith('templates/') || norm.indexOf('/templates/') >= 0
      || norm.startsWith('template/') || norm.indexOf('/template/') >= 0;
  }

  /** 返回中文短星期名（0=周日 .. 6=周六）。 */
  public static weekdayLabel(dayIndex: number): string {
    const labels: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    if (dayIndex < 0 || dayIndex >= labels.length) {
      return '';
    }
    return labels[dayIndex];
  }

  /** 从 Markdown 笔记正文提取干净的卡片摘要（剥离 frontmatter / 标题符号 / 多余空行）。 */
  public static formatDailySummary(raw: string, maxLen: number = 96): string {
    if (raw.length === 0) {
      return '';
    }
    let body: string = raw.replace(/\r\n/g, '\n');
    if (body.startsWith('---\n')) {
      const endIdx: number = body.indexOf('\n---\n', 4);
      if (endIdx >= 0) {
        body = body.substring(endIdx + 5);
      }
    }
    const lines: string[] = body.split('\n');
    const kept: string[] = [];
    for (const line of lines) {
      const trimmed: string = line.trim();
      if (trimmed.length === 0) {
        continue;
      }
      if (trimmed.startsWith('#')) {
        continue;
      }
      if (/^[-*+]\s+\[[ xX]\]\s*/.test(trimmed)) {
        continue;
      }
      kept.push(trimmed.replace(/^>\s?/, ''));
      if (kept.join(' ').length >= maxLen) {
        break;
      }
    }
    const joined: string = kept.join(' ').trim();
    if (joined.length > maxLen) {
      return `${joined.substring(0, maxLen)}…`;
    }
    return joined;
  }
}
