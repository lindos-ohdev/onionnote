/** 预置模板条目（相对模板目录的文件名 + Markdown 内容）。 */
export class TemplatePreset {
  fileName: string = '';
  content: string = '';
}

/**
 * 模板引擎：把仓库模板套用到新笔记 / 日记 / 光标插入。
 *
 * 支持占位符（对齐 Obsidian Core Templates）：
 * - {{title}}            笔记标题
 * - {{date}}             当前日期（默认 YYYY-MM-DD，可随仓库配置）
 * - {{date:FORMAT}}      自定义日期格式（支持 YYYY/YY/MM/M/DD/D/HH/mm/ss/ww/ddd/dddd）
 * - {{time}}             当前时间（默认 HH:mm，可随仓库配置）
 * - {{time:FORMAT}}      自定义时间格式
 * - {{week}}             ISO 周键（YYYY-Www）
 * - {{cursor}}           光标占位符（渲染后移除，首个位置记录在结果中）
 */
export class TemplateRenderResult {
  /** 渲染后的正文。 */
  content: string = '';
  /** 光标应放置的位置（正文偏移量）。 */
  cursorOffset: number = 0;
}

/**
 * 模板渲染器与预置模板库。
 */
export class TemplateEngine {
  /** 默认模板目录名（仓库根目录下的 Templates）。 */
  public static readonly TEMPLATES_DIR: string = 'Templates';
  /** 默认日期格式。 */
  public static readonly DEFAULT_DATE_FORMAT: string = 'YYYY-MM-DD';
  /** 默认时间格式。 */
  public static readonly DEFAULT_TIME_FORMAT: string = 'HH:mm';
  /** 光标占位符标记（渲染后移除，位置记录在结果中）。 */
  private static readonly CURSOR_TOKEN: string = '{{cursor}}';
  private static readonly WEEKDAYS_SHORT: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
  private static readonly WEEKDAYS_FULL: string[] =
    ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];

  /**
   * 渲染模板。
   *
   * @param template 模板正文
   * @param title 笔记标题
   * @param now 当前时间
   * @param dateFormat 默认日期格式
   * @param timeFormat 默认时间格式
   * @returns 渲染结果（含光标位置）
   */
  public static render(template: string, title: string, now: Date,
    dateFormat: string = TemplateEngine.DEFAULT_DATE_FORMAT,
    timeFormat: string = TemplateEngine.DEFAULT_TIME_FORMAT): TemplateRenderResult {
    const result: TemplateRenderResult = new TemplateRenderResult();
    const resolvedDateFmt: string = dateFormat.trim().length > 0 ? dateFormat.trim() :
      TemplateEngine.DEFAULT_DATE_FORMAT;
    const resolvedTimeFmt: string = timeFormat.trim().length > 0 ? timeFormat.trim() :
      TemplateEngine.DEFAULT_TIME_FORMAT;
    let content: string = template;
    content = TemplateEngine.replaceAll(content, '{{date}}', TemplateEngine.formatDate(now, resolvedDateFmt));
    content = TemplateEngine.replaceAll(content, '{{time}}', TemplateEngine.formatDate(now, resolvedTimeFmt));
    content = TemplateEngine.replaceAll(content, '{{week}}', TemplateEngine.weekKey(now));
    // 自定义日期与时间格式：{{date:FORMAT}} / {{time:FORMAT}}
    content = content.replace(/\{\{date:([^}]+)\}\}/g,
      (_match: string, format: string): string => {
        return TemplateEngine.formatDate(now, format);
      });
    content = content.replace(/\{\{time:([^}]+)\}\}/g,
      (_match: string, format: string): string => {
        return TemplateEngine.formatDate(now, format);
      });
    // 标题最后替换：标题本身可能含有 {{time}} 等占位符文本，不应被展开。
    content = TemplateEngine.replaceAll(content, '{{title}}', title);
    // 光标占位符：全部移除并记录首处位置。
    const cursorIndex: number = content.indexOf(TemplateEngine.CURSOR_TOKEN);
    if (cursorIndex >= 0) {
      content = TemplateEngine.replaceAll(content, TemplateEngine.CURSOR_TOKEN, '');
      result.cursorOffset = cursorIndex;
    } else {
      result.cursorOffset = content.length;
    }
    result.content = content;
    return result;
  }

  /**
   * 按格式渲染日期时间：
   * 支持 YYYY / YY / MM / M / DD / D / HH / mm / ss / ww / dddd / ddd。
   * 单字符 M / D 仅在两侧均非英文字母时替换，避免破坏英文词与中文模板文本。
   */
  public static formatDate(now: Date, pattern: string): string {
    const fullYear: string = now.getFullYear().toString();
    const shortYear: string = fullYear.length >= 2 ? fullYear.substring(fullYear.length - 2) : fullYear;
    const monthNum: string = (now.getMonth() + 1).toString();
    const monthPad: string = TemplateEngine.pad(now.getMonth() + 1, 2);
    const dayNum: string = now.getDate().toString();
    const dayPad: string = TemplateEngine.pad(now.getDate(), 2);
    const hourPad: string = TemplateEngine.pad(now.getHours(), 2);
    const minutePad: string = TemplateEngine.pad(now.getMinutes(), 2);
    const secondPad: string = TemplateEngine.pad(now.getSeconds(), 2);
    const weekPad: string = TemplateEngine.pad(TemplateEngine.isoWeek(now), 2);
    const dayIdx: number = now.getDay();
    const weekdayShort: string = TemplateEngine.WEEKDAYS_SHORT[dayIdx] ?? '';
    const weekdayFull: string = TemplateEngine.WEEKDAYS_FULL[dayIdx] ?? '';

    let out: string = '';
    let i: number = 0;
    const len: number = pattern.length;
    while (i < len) {
      if (pattern.startsWith('YYYY', i)) {
        out += fullYear;
        i += 4;
      } else if (pattern.startsWith('dddd', i)) {
        out += weekdayFull;
        i += 4;
      } else if (pattern.startsWith('ddd', i)) {
        out += weekdayShort;
        i += 3;
      } else if (pattern.startsWith('YY', i)) {
        out += shortYear;
        i += 2;
      } else if (pattern.startsWith('MM', i)) {
        out += monthPad;
        i += 2;
      } else if (pattern.startsWith('DD', i)) {
        out += dayPad;
        i += 2;
      } else if (pattern.startsWith('HH', i)) {
        out += hourPad;
        i += 2;
      } else if (pattern.startsWith('mm', i)) {
        out += minutePad;
        i += 2;
      } else if (pattern.startsWith('ss', i)) {
        out += secondPad;
        i += 2;
      } else if (pattern.startsWith('ww', i)) {
        out += weekPad;
        i += 2;
      } else if ((pattern.charAt(i) === 'M' || pattern.charAt(i) === 'D') &&
        !TemplateEngine.isAsciiLetter(i > 0 ? pattern.charAt(i - 1) : '') &&
        !TemplateEngine.isAsciiLetter(i + 1 < len ? pattern.charAt(i + 1) : '')) {
        out += pattern.charAt(i) === 'M' ? monthNum : dayNum;
        i += 1;
      } else {
        out += pattern.charAt(i);
        i += 1;
      }
    }
    return out;
  }

  private static isAsciiLetter(ch: string): boolean {
    if (ch.length === 0) {
      return false;
    }
    const code: number = ch.charCodeAt(0);
    return (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
  }

  /** 生成新建空白模板的起步骨架。 */
  public static defaultTemplateSkeleton(name: string): string {
    const safeTag: string = name.trim().replace(/\s+/g, '-');
    return [
      '---',
      safeTag.length > 0 ? `tags: [${safeTag}]` : 'tags: [模板]',
      'created: {{date}} {{time}}',
      '---',
      '',
      '# {{title}}',
      '',
      '{{cursor}}'
    ].join('\n');
  }

  /** 预置常用模板清单（文件名不含目录前缀）。 */
  public static presetTemplates(): TemplatePreset[] {
    const daily: TemplatePreset = new TemplatePreset();
    daily.fileName = '日记.md';
    daily.content = [
      '---',
      'tags: [日记]',
      '---',
      '',
      '# {{title}}',
      '',
      '## 今日待办',
      '',
      '- [ ] {{cursor}}',
      '',
      '## 记录',
      '',
      '## 收获与想法',
      ''
    ].join('\n');

    const weekly: TemplatePreset = new TemplatePreset();
    weekly.fileName = '周报.md';
    weekly.content = [
      '---',
      'tags: [周报]',
      '---',
      '',
      '# {{title}} 周报',
      '',
      '## 本周完成',
      '',
      '- ',
      '',
      '## 下周计划',
      '',
      '- ',
      '',
      '## 问题与风险',
      '',
      '- {{cursor}}'
    ].join('\n');

    const meeting: TemplatePreset = new TemplatePreset();
    meeting.fileName = '会议纪要.md';
    meeting.content = [
      '---',
      'tags: [会议纪要]',
      '---',
      '',
      '# {{title}}',
      '',
      '- 日期：{{date}} {{time}}',
      '',
      '## 参会人',
      '',
      '- ',
      '',
      '## 议题',
      '',
      '1. ',
      '',
      '## 讨论与结论',
      '',
      '- ',
      '',
      '## 待办事项',
      '',
      '- [ ] {{cursor}} #task'
    ].join('\n');

    const reading: TemplatePreset = new TemplatePreset();
    reading.fileName = '读书笔记.md';
    reading.content = [
      '---',
      'tags: [读书笔记]',
      '---',
      '',
      '# 《{{cursor}}》读书笔记',
      '',
      '- 阅读日期：{{date}}',
      '',
      '## 一句话总结',
      '',
      '## 关键要点',
      '',
      '- ',
      '',
      '## 摘录与想法',
      '',
      '> ',
      '',
      '## 后续行动',
      '',
      '- [ ] '
    ].join('\n');

    const project: TemplatePreset = new TemplatePreset();
    project.fileName = '项目计划.md';
    project.content = [
      '---',
      'tags: [项目]',
      '---',
      '',
      '# {{title}}',
      '',
      '- 创建日期：{{date}}',
      '',
      '## 目标',
      '',
      '## 里程碑',
      '',
      '| 阶段 | 内容 | 截止日期 | 状态 |',
      '| --- | --- | --- | --- |',
      '| M1 |  |  | 进行中 |',
      '',
      '## 任务分解',
      '',
      '- [ ] {{cursor}}',
      '',
      '## 风险与应对',
      '',
      '- '
    ].join('\n');

    const todo: TemplatePreset = new TemplatePreset();
    todo.fileName = '待办清单.md';
    todo.content = [
      '---',
      'tags: [待办]',
      '---',
      '',
      '# 待办清单（{{date}}）',
      '',
      '## 今日必做',
      '',
      '- [ ] {{cursor}} #task',
      '',
      '## 一般待办',
      '',
      '- [ ]  #task',
      '',
      '## 备注',
      ''
    ].join('\n');

    return [daily, weekly, meeting, reading, project, todo];
  }

  /** ISO 周键：YYYY-Www（Obsidian 周期笔记的周报文件名）。 */
  public static weekKey(now: Date): string {
    const year: number = TemplateEngine.isoWeekYear(now);
    const week: number = TemplateEngine.isoWeek(now);
    return `${year}-W${TemplateEngine.pad(week, 2)}`;
  }

  /**
   * ISO 8601 周所属年份。
   *
   * 跨年周（如 2024-12-30 属于 2025-W01）按 ISO 周年计算，
   * 与 Obsidian 的周报命名保持一致。
   */
  public static isoWeekYear(now: Date): number {
    const date: Date = new Date(now.getTime());
    const weekday: number = (date.getDay() + 6) % 7;
    date.setDate(date.getDate() - weekday + 3);
    return date.getFullYear();
  }

  /** ISO 8601 周序号。 */
  public static isoWeek(now: Date): number {
    const date: Date = new Date(now.getTime());
    const weekday: number = (date.getDay() + 6) % 7;
    date.setDate(date.getDate() - weekday + 3);
    const firstThursday: Date = new Date(date.getFullYear(), 0, 4);
    const firstWeekday: number = (firstThursday.getDay() + 6) % 7;
    firstThursday.setDate(firstThursday.getDate() - firstWeekday + 3);
    const weeks: number = 1 + Math.round(
      (date.getTime() - firstThursday.getTime()) / (7 * 24 * 60 * 60 * 1000));
    return weeks;
  }

  /** 补零到指定宽度。 */
  private static pad(value: number, width: number): string {
    let text: string = value.toString();
    while (text.length < width) {
      text = `0${text}`;
    }
    return text;
  }

  /** 字符串全量替换。 */
  private static replaceAll(text: string, search: string, replacement: string): string {
    return text.split(search).join(replacement);
  }
}
