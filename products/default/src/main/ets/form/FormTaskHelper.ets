import { MdListItem } from '@ohos/domain';
import { TagRules, TaskMetadata } from '@ohos/markdown';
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
    if (!/^\s*(?:[-*+]|\d+[.)])\s+\[ \]\s/.test(cleanTarget)) {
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
    const match: RegExpMatchArray | null = cleanTarget.match(/^\s*(?:[-*+]|\d+[.)])\s+\[([ xX])\]\s/);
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
      if (/^\s*(```|~~~)/.test(cleaned)) {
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
      if (/^\s*(```|~~~)/.test(lines[i])) {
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

  /**
   * 规范化桌面服务卡片展示用待办正文（不改动源笔记与 rawLine/locateText）：
   * 1. 移除行首/行尾独立的 `#task` 及用户配置的快捷待办标签（大小写不敏感，复用 TagRules 边界避免误伤 `#task/work`/`#tasks`）；
   * 2. 清理 Markdown 行内噪音（注释、图片、链接、Wiki 链接、加粗/斜体/删除线/高亮/行内代码、简单 HTML 标签与实体）；
   * 3. 复用 TaskMetadata 剥离冗余元数据（🛫/⏳/✅/➕/🔁），仅保留高信号优先级图标与紧凑截止日期（MM-DD）；
   * 4. 归一化非常规空白与零宽字符；若剥离后完全为空（如 `- [ ] #task`），回退为规范化原文以防出现空白行。
   */
  public static formatDisplayText(
    rawText: string,
    configuredTag: string = '#task',
    currentYear: number = new Date().getFullYear()
  ): string {
    const fallback: string = FormTaskHelper.normalizeSpaces(rawText);
    if (fallback.length === 0) {
      return '';
    }
    const tagsToStrip: string[] = ['#task'];
    const normConfigured: string = FormTaskHelper.normalizeTaskTag(configuredTag);
    if (normConfigured.length > 0 && normConfigured.toLowerCase() !== '#task') {
      tagsToStrip.push(normConfigured);
    }

    let text: string = fallback;
    text = FormTaskHelper.stripHtmlComments(text);
    text = FormTaskHelper.unwrapMarkdownLinks(text);
    text = FormTaskHelper.unwrapWikiLinks(text);
    text = FormTaskHelper.stripHtmlTagsAndEntities(text);
    text = FormTaskHelper.stripEdgeTaskTags(text, tagsToStrip);
    text = FormTaskHelper.unwrapInlineFormatting(text);

    // 复用 TaskMetadata 单一事实源剥离 Obsidian-Tasks 元数据
    const meta: MdListItem = new MdListItem();
    text = TaskMetadata.apply(meta, text);
    // 二次剥离：处理 `**#task** 买牛奶` 或 `#task 买牛奶 📅 2026-12-30 #task`
    text = FormTaskHelper.stripEdgeTaskTags(text, tagsToStrip);
    text = FormTaskHelper.normalizeSpaces(text);

    if (text.length === 0) {
      return fallback;
    }

    let result: string = FormTaskHelper.normalizeSpaces(text);
    if (meta.priority.length > 0) {
      result = `${meta.priority} ${result}`;
    }
    if (meta.dueDate.length === 10) {
      const yearPrefix: string = `${currentYear}-`;
      const shortDue: string = meta.dueDate.startsWith(yearPrefix)
        ? meta.dueDate.substring(5)
        : meta.dueDate;
      // 使用不间断空格粘合 `·` 与截止日期，避免卡片换行时在行尾留下孤立的 `·`
      result = `${result} ·\u00A0${shortDue}`;
    }
    return result;
  }

  private static normalizeSpaces(raw: string): string {
    return raw.replace(/[\u00A0\u200B\uFEFF\u3000\t\r\n]+/g, ' ').replace(/\s+/g, ' ').trim();
  }

  private static stripHtmlComments(text: string): string {
    let out: string = text;
    let start: number = out.indexOf('<!--');
    while (start >= 0) {
      const end: number = out.indexOf('-->', start + 4);
      if (end < 0) {
        break;
      }
      out = out.substring(0, start) + ' ' + out.substring(end + 3);
      start = out.indexOf('<!--');
    }
    return out;
  }

  /** 线性扫描解包 Markdown 链接/图片，兼容 URL 内单层圆括号（如维基百科词条）。 */
  private static unwrapMarkdownLinks(text: string): string {
    let out: string = '';
    let i: number = 0;
    const len: number = text.length;
    while (i < len) {
      const isImage: boolean = text.charAt(i) === '!' && i + 1 < len && text.charAt(i + 1) === '[';
      const bracketStart: number = isImage ? i + 1 : i;
      if (text.charAt(bracketStart) !== '[') {
        out += text.charAt(i);
        i++;
        continue;
      }
      // 跳过任务框 `[ ]` / `[x]` 或未闭合括号
      const closeBracket: number = text.indexOf(']', bracketStart + 1);
      if (closeBracket < 0 || closeBracket + 1 >= len || text.charAt(closeBracket + 1) !== '(') {
        out += text.charAt(i);
        i++;
        continue;
      }
      const label: string = text.substring(bracketStart + 1, closeBracket).trim();
      const urlStart: number = closeBracket + 2;
      let cursor: number = urlStart;
      let depth: number = 1;
      while (cursor < len && depth > 0) {
        const ch: string = text.charAt(cursor);
        if (ch === '(') {
          depth++;
        } else if (ch === ')') {
          depth--;
        }
        cursor++;
      }
      if (depth !== 0) {
        out += text.charAt(i);
        i++;
        continue;
      }
      const url: string = text.substring(urlStart, cursor - 1).trim();
      if (isImage) {
        out += label.length > 0 ? label : '图片';
      } else {
        out += label.length > 0 ? label : url;
      }
      i = cursor;
    }
    return out;
  }

  /** 解包 Obsidian Wiki 链接：`[[目标|别名]]` → `别名`，`[[目标#标题]]` → `目标 · 标题`。 */
  private static unwrapWikiLinks(text: string): string {
    return text.replace(/!?\[\[([^\[\]]+)\]\]/g, (_match: string, inner: string): string => {
      const pipeIdx: number = inner.indexOf('|');
      if (pipeIdx >= 0) {
        const alias: string = inner.substring(pipeIdx + 1).trim();
        if (alias.length > 0) {
          return alias;
        }
      }
      const target: string = (pipeIdx >= 0 ? inner.substring(0, pipeIdx) : inner).trim();
      if (target.startsWith('#')) {
        return target.substring(1).trim();
      }
      const hashIdx: number = target.indexOf('#');
      if (hashIdx >= 0) {
        const left: string = target.substring(0, hashIdx).trim();
        const right: string = target.substring(hashIdx + 1).replace(/^#+/, '').trim();
        if (left.length > 0 && right.length > 0) {
          return `${left} · ${right}`;
        }
        return left.length > 0 ? left : right;
      }
      return target;
    });
  }

  private static stripHtmlTagsAndEntities(text: string): string {
    let out: string = text.replace(/<br\s*\/?>/gi, ' ');
    out = out.replace(/<\/?[a-zA-Z][a-zA-Z0-9-]*(?:\s+[^<>]*)?>/g, '');
    out = out.replace(/&nbsp;/gi, ' ')
      .replace(/&amp;/gi, '&')
      .replace(/&lt;/gi, '<')
      .replace(/&gt;/gi, '>')
      .replace(/&quot;/gi, '"');
    return out;
  }

  /**
   * 仅剥离行首与行尾的完整独立标签（如 `#task`），保留句中提及与 `#task/sub` / `#tasks` 等复合标签。
   */
  private static stripEdgeTaskTags(raw: string, tags: string[]): string {
    let text: string = FormTaskHelper.normalizeSpaces(raw);
    let changed: boolean = true;
    while (changed && text.length > 0) {
      changed = false;
      const lower: string = text.toLowerCase();
      for (const tag of tags) {
        const lowerTag: string = tag.toLowerCase();
        // 行首精确匹配：标签后必须为空白、标点或行尾，不得紧跟 TagRules.isTagChar（如 `/`、字母、数字、汉字）
        if (lower.startsWith(lowerTag)) {
          const nextCh: string = text.length > lowerTag.length ? text.charAt(lowerTag.length) : '';
          if (nextCh.length === 0 || !TagRules.isTagChar(nextCh)) {
            let rest: string = text.substring(lowerTag.length);
            rest = rest.replace(/^[\s:：\-—–,，、]+/, '');
            text = rest.trim();
            changed = true;
            break;
          }
        }
        // 行尾独立匹配：前驱必须为空白（防止误删 `修复#task`）
        if (lower.endsWith(lowerTag) && text.length > lowerTag.length) {
          const prevIdx: number = text.length - lowerTag.length - 1;
          const prevCh: string = text.charAt(prevIdx);
          if (prevCh === ' ' || prevCh === '\t' || prevCh === '\u3000') {
            text = text.substring(0, prevIdx).trim();
            changed = true;
            break;
          }
        }
      }
    }
    return text;
  }

  /** 解包常见行内 Markdown 强调/代码标记，尽量不误伤 `foo_bar_baz` 与 `a * b * c`。 */
  private static unwrapInlineFormatting(text: string): string {
    let out: string = text;
    // 行内代码（先解包双反引号，再单反引号）
    out = out.replace(/``([^`]+)``/g, '$1');
    out = out.replace(/`([^`]+)`/g, '$1');
    // 粗斜体、粗体、删除线、高亮
    out = out.replace(/\*\*\*([^\s*](?:[^*]*?[^\s*])?)\*\*\*/g, '$1');
    out = out.replace(/\*\*([^\s*](?:[^*]*?[^\s*])?)\*\*/g, '$1');
    out = out.replace(/~~([^\s~](?:[^~]*?[^\s~])?)~~/g, '$1');
    out = out.replace(/==([^\s=](?:[^=]*?[^\s=])?)==/g, '$1');
    out = out.replace(/(^|[\s(\[{（【])___([^\s_](?:[^_]*?[^\s_])?)___(?=$|[\s)\].,!?;:，。！？；：）】])/g, '$1$2');
    out = out.replace(/(^|[\s(\[{（【])__([^\s_](?:[^_]*?[^\s_])?)__(?=$|[\s)\].,!?;:，。！？；：）】])/g, '$1$2');
    // 单星号/单下划线斜体（严格边界防止误伤标识符与乘号）
    out = out.replace(/(^|[\s(\[{（【])\*([^\s*](?:[^*]*?[^\s*])?)\*(?=$|[\s)\].,!?;:，。！？；：）】])/g, '$1$2');
    out = out.replace(/(^|[\s(\[{（【])_([^\s_](?:[^_]*?[^\s_])?)_(?=$|[\s)\].,!?;:，。！？；：）】])/g, '$1$2');
    return out;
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
