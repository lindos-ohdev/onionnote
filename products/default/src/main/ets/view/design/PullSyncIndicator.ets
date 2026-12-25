/**
 * 笔记/收藏列表下拉刷新触发 WebDAV 同步时的三态胶囊提示：
 * - Drag：↓ 下拉同步（+ 上次同步相对时间）
 * - OverDrag：↑ 松开立即同步（强调色高亮）
 * - Refresh：LoadingProgress + 正在同步…
 * - Done：✓ 已同步（完成后停留 2 秒再柔和淡出隐藏）
 *
 * 由外层 Stack 定位在顶栏（笔记/收藏）正下方，绝不使用负偏移挤进标题栏。
 */
@ComponentV2
export struct PullSyncIndicator {
  @Param topPadVp: number = 0;
  @Param status: RefreshStatus = RefreshStatus.Inactive;
  @Param lastSyncAt: number = 0;
  @Param configured: boolean = true;
  /** 完成后 2 秒停留态变化通知外层平滑下移列表，避免胶囊遮挡排序栏。 */
  @Event onDwellChange: (active: boolean) => void = (_active: boolean): void => {};

  @Local displayStatus: RefreshStatus = RefreshStatus.Inactive;
  private hideTimer: number = -1;
  private dwellEmitted: boolean = false;

  aboutToAppear(): void {
    this.displayStatus = this.status;
  }

  aboutToDisappear(): void {
    this.clearHideTimer();
    this.emitDwell(false);
  }

  private emitDwell(active: boolean): void {
    if (this.dwellEmitted === active) {
      return;
    }
    this.dwellEmitted = active;
    this.onDwellChange(active);
  }

  @Monitor('status')
  onStatusChange(): void {
    if (this.status === RefreshStatus.Drag || this.status === RefreshStatus.OverDrag ||
      this.status === RefreshStatus.Refresh) {
      this.clearHideTimer();
      this.displayStatus = this.status;
      this.emitDwell(false);
      return;
    }
    // 无论系统是否继续派发 Inactive，一进入 Done（或 Refresh→Inactive）立即启动 2 秒倒计时隐藏
    if (this.status === RefreshStatus.Done ||
      (this.status === RefreshStatus.Inactive &&
        (this.displayStatus === RefreshStatus.Refresh || this.displayStatus === RefreshStatus.Done))) {
      this.displayStatus = RefreshStatus.Done;
      this.emitDwell(true);
      if (this.hideTimer < 0) {
        this.hideTimer = setTimeout((): void => {
          this.hideTimer = -1;
          this.displayStatus = RefreshStatus.Inactive;
          this.emitDwell(false);
        }, 2000);
      }
      return;
    }
    // 未触发同步直接松手（Drag → Inactive）时立即隐藏
    this.clearHideTimer();
    this.displayStatus = RefreshStatus.Inactive;
    this.emitDwell(false);
  }

  private clearHideTimer(): void {
    if (this.hideTimer >= 0) {
      clearTimeout(this.hideTimer);
      this.hideTimer = -1;
    }
  }

  private isActive(): boolean {
    return this.displayStatus !== RefreshStatus.Inactive;
  }

  private labelRes(): Resource {
    if (!this.configured) {
      return $r('app.string.sync_pull_unconfigured');
    }
    if (this.displayStatus === RefreshStatus.OverDrag) {
      return $r('app.string.sync_pull_release');
    }
    if (this.displayStatus === RefreshStatus.Refresh) {
      return $r('app.string.sync_pull_refreshing');
    }
    if (this.displayStatus === RefreshStatus.Done) {
      return $r('app.string.sync_pull_done');
    }
    return $r('app.string.sync_pull_drag');
  }

  private arrowText(): string {
    if (!this.configured) {
      return '○';
    }
    if (this.displayStatus === RefreshStatus.OverDrag) {
      return '↑';
    }
    if (this.displayStatus === RefreshStatus.Done) {
      return '✓';
    }
    return '↓';
  }

  private formatLastSync(): string {
    if (!this.configured || this.lastSyncAt <= 0 || this.displayStatus === RefreshStatus.Refresh) {
      return '';
    }
    const diffSec: number = Math.max(0, Math.floor((Date.now() - this.lastSyncAt) / 1000));
    const mgr = this.resolveStringMgr();
    if (mgr === null) {
      return '';
    }
    if (diffSec < 60) {
      return mgr($r('app.string.sync_pull_last_just'));
    }
    const mins: number = Math.floor(diffSec / 60);
    if (mins < 60) {
      return mgr($r('app.string.sync_pull_last_min'), `${mins}`);
    }
    const hours: number = Math.floor(mins / 60);
    if (hours < 24) {
      return mgr($r('app.string.sync_pull_last_hour'), `${hours}`);
    }
    const days: number = Math.floor(hours / 24);
    return mgr($r('app.string.sync_pull_last_day'), `${days}`);
  }

  private resolveStringMgr(): ((res: Resource, arg?: string) => string) | null {
    try {
      const hostCtx = this.getUIContext().getHostContext();
      if (hostCtx === undefined || hostCtx === null) {
        return null;
      }
      const rm = hostCtx.resourceManager;
      return (res: Resource, arg?: string): string => {
        try {
          if (arg !== undefined) {
            return rm.getStringSync(res.id, arg);
          }
          return rm.getStringSync(res.id);
        } catch (_e) {
          return '';
        }
      };
    } catch (_err) {
      return null;
    }
  }

  private a11yLabel(): string {
    const mgr = this.resolveStringMgr();
    return mgr !== null ? mgr(this.labelRes()) : '';
  }

  build() {
    Row() {
      Row({ space: 6 }) {
        if (this.displayStatus === RefreshStatus.Refresh) {
          LoadingProgress()
            .width(15)
            .height(15)
            .color($r('app.color.design_accent'))
        } else {
          Text(this.arrowText())
            .fontSize(12.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.displayStatus === RefreshStatus.OverDrag || this.displayStatus === RefreshStatus.Done
              ? $r('app.color.design_accent')
              : $r('app.color.design_text_secondary'))
        }
        Text(this.labelRes())
          .fontSize(12)
          .fontWeight(this.displayStatus === RefreshStatus.OverDrag || this.displayStatus === RefreshStatus.Done
            ? FontWeight.Medium
            : FontWeight.Normal)
          .fontColor(this.displayStatus === RefreshStatus.OverDrag
            ? $r('app.color.design_accent')
            : $r('app.color.design_text_primary'))
        if (this.formatLastSync().length > 0) {
          Text(`· ${this.formatLastSync()}`)
            .fontSize(11)
            .fontColor($r('app.color.design_text_secondary'))
            .maxLines(1)
        }
      }
      .height(30)
      .padding({ left: 12, right: 12 })
      .borderRadius(15)
      .backgroundColor($r('app.color.design_surface_solid'))
      .border({ width: 0.5, color: $r('app.color.design_stroke') })
      .shadow({ radius: 10, color: $r('app.color.design_shadow'), offsetY: 3 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .margin({ top: this.topPadVp + 6 })
    .opacity(this.isActive() ? 1 : 0)
    .scale({ x: this.isActive() ? 1 : 0.92, y: this.isActive() ? 1 : 0.92 })
    .animation({ duration: 160, curve: Curve.EaseOut })
    .hitTestBehavior(HitTestMode.Transparent)
    .visibility(this.isActive() ? Visibility.Visible : Visibility.Hidden)
    .accessibilityText(this.a11yLabel())
  }
}
