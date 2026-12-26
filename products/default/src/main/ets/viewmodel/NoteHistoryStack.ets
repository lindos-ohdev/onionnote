/**
 * 会话级笔记访问历史栈（类似浏览器后退/前进，仅保存路径，零多文档编辑缓冲开销）。
 * 纯逻辑实现，便于单测验证边界条件与增删改联动。
 */
export class NoteHistoryStack {
  public static readonly MAX_SIZE: number = 50;
  private entries: string[] = [];
  private cursor: number = -1;

  public push(path: string): void {
    const trimmed: string = path.trim();
    if (trimmed.length === 0) {
      return;
    }
    if (this.cursor >= 0 && this.entries[this.cursor] === trimmed) {
      return;
    }
    if (this.cursor < this.entries.length - 1) {
      this.entries = this.entries.slice(0, this.cursor + 1);
    }
    this.entries.push(trimmed);
    if (this.entries.length > NoteHistoryStack.MAX_SIZE) {
      this.entries = this.entries.slice(this.entries.length - NoteHistoryStack.MAX_SIZE);
    }
    this.cursor = this.entries.length - 1;
  }

  public canGoBack(): boolean {
    return this.cursor > 0;
  }

  public canGoForward(): boolean {
    return this.cursor >= 0 && this.cursor < this.entries.length - 1;
  }

  public goBack(): string {
    if (!this.canGoBack()) {
      return '';
    }
    this.cursor--;
    return this.entries[this.cursor];
  }

  public goForward(): string {
    if (!this.canGoForward()) {
      return '';
    }
    this.cursor++;
    return this.entries[this.cursor];
  }

  public current(): string {
    return this.cursor >= 0 && this.cursor < this.entries.length ? this.entries[this.cursor] : '';
  }

  public renamePath(oldPath: string, newPath: string): void {
    if (oldPath.length === 0 || newPath.length === 0 || oldPath === newPath) {
      return;
    }
    const next: string[] = [];
    let nextCursor: number = -1;
    for (let i: number = 0; i < this.entries.length; i++) {
      const mapped: string = this.entries[i] === oldPath ? newPath : this.entries[i];
      if (next.length > 0 && next[next.length - 1] === mapped) {
        if (i === this.cursor) {
          nextCursor = next.length - 1;
        }
        continue;
      }
      next.push(mapped);
      if (i === this.cursor) {
        nextCursor = next.length - 1;
      }
    }
    this.entries = next;
    this.cursor = next.length === 0 ? -1 : Math.min(Math.max(nextCursor, 0), next.length - 1);
  }

  public removeMatching(matches: (path: string) => boolean): void {
    if (this.entries.length === 0) {
      return;
    }
    const next: string[] = [];
    let nextCursor: number = -1;
    for (let i: number = 0; i < this.entries.length; i++) {
      const item: string = this.entries[i];
      if (matches(item)) {
        continue;
      }
      if (next.length > 0 && next[next.length - 1] === item) {
        if (i <= this.cursor) {
          nextCursor = next.length - 1;
        }
        continue;
      }
      next.push(item);
      if (i <= this.cursor) {
        nextCursor = next.length - 1;
      }
    }
    this.entries = next;
    if (next.length === 0) {
      this.cursor = -1;
    } else if (nextCursor < 0) {
      this.cursor = 0;
    } else {
      this.cursor = Math.min(nextCursor, next.length - 1);
    }
  }

  public clear(): void {
    this.entries = [];
    this.cursor = -1;
  }

  public size(): number {
    return this.entries.length;
  }
}
