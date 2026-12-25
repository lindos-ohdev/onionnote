/** 笔记时间格式化结果（供 UI 层按 locale 解析「昨天」，其余直接展示定宽文本）。 */
export class NoteTimeLabel {
  isYesterday: boolean = false;
  text: string = '';

  constructor(isYesterday: boolean = false, text: string = '') {
    this.isYesterday = isYesterday;
    this.text = text;
  }
}

/**
 * 笔记列表展示时间单一事实源（方案 A：绝对时间 + 自然日，零常驻定时器）：
 * - 今天：HH:mm
 * - 昨天（严格自然日）：由 UI 层映射为本地化「昨天」
 * - 当年其余日期（含时钟轻微超前的未来日期）：MM-DD
 * - 跨年：YYYY-MM-DD
 */
export class NoteTimeFormatter {
  /** 统一获取卡片展示时间戳（毫秒）：优先真实文件 mtime（兼容秒/毫秒），无则回退 openedAt。 */
  public static effectiveNoteTimeMs(mtimeSec: number, openedAtMs: number): number {
    if (Number.isFinite(mtimeSec) && mtimeSec > 0) {
      return mtimeSec > 100000000000 ? mtimeSec : mtimeSec * 1000;
    }
    return Number.isFinite(openedAtMs) && openedAtMs > 0 ? openedAtMs : 0;
  }

  /** 当前本地自然日键（YYYY-MM-DD），仅在跨午夜/回前台/同步/保存时刷新即可。 */
  public static dayKeyOf(nowMs: number = Date.now()): string {
    const safeNow: number = Number.isFinite(nowMs) ? nowMs : Date.now();
    const now: Date = new Date(safeNow);
    return `${now.getFullYear()}-${NoteTimeFormatter.pad2(now.getMonth() + 1)}-${NoteTimeFormatter.pad2(now.getDate())}`;
  }

  /** 将时间戳格式化为方案 A 展示标签。 */
  public static format(tsMs: number, nowMs: number = Date.now()): NoteTimeLabel {
    if (!Number.isFinite(tsMs) || tsMs <= 0 || !Number.isFinite(nowMs)) {
      return new NoteTimeLabel(false, '');
    }
    const date: Date = new Date(tsMs);
    const now: Date = new Date(nowMs);
    if (Number.isNaN(date.getTime()) || Number.isNaN(now.getTime())) {
      return new NoteTimeLabel(false, '');
    }
    if (NoteTimeFormatter.isSameCalendarDay(date, now)) {
      return new NoteTimeLabel(false,
        `${NoteTimeFormatter.pad2(date.getHours())}:${NoteTimeFormatter.pad2(date.getMinutes())}`);
    }
    const yesterday: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
    if (NoteTimeFormatter.isSameCalendarDay(date, yesterday)) {
      return new NoteTimeLabel(true, '');
    }
    const mmdd: string =
      `${NoteTimeFormatter.pad2(date.getMonth() + 1)}-${NoteTimeFormatter.pad2(date.getDate())}`;
    if (date.getFullYear() === now.getFullYear()) {
      return new NoteTimeLabel(false, mmdd);
    }
    return new NoteTimeLabel(false, `${date.getFullYear()}-${mmdd}`);
  }

  private static isSameCalendarDay(a: Date, b: Date): boolean {
    return a.getFullYear() === b.getFullYear() &&
      a.getMonth() === b.getMonth() &&
      a.getDate() === b.getDate();
  }

  private static pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }
}
