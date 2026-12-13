import { font } from '@kit.ArkUI';
import { Logger } from '@ohos/common';

const LOG: Logger = new Logger('SystemFontPicker');

/**
 * 系统字体选择条：枚举设备已安装字体族（无需用户导入文件），
 * 点选后由 VaultViewModel.useSystemFont 持久化并即时应用到编辑/阅读两侧。
 */
@ComponentV2
export struct SystemFontPicker {
  @Param current: string = '';
  @Event onPick: (family: string) => void = (_family: string): void => {};
  @Local fonts: string[] = [];

  aboutToAppear(): void {
    const list: string[] = this.getUIContext().getFont().getSystemFontList();
    LOG.info(`system font count=${list.length}`);
    const usable: string[] = [];
    for (const name of list) {
      if (name.length > 0) {
        usable.push(name);
      }
    }
    if (usable.length === 0) {
      // 部分设备/模拟器 getSystemFontList 返回空，用常见族名探测是否可用。
      const candidates: string[] = ['HarmonyOS Sans', 'HarmonyOS Sans SC', 'Noto Sans CJK SC',
        'Noto Serif CJK SC', 'HarmonyOS Sans Condensed'];
      for (const name of candidates) {
        try {
          font.getFontByName(name);
          usable.push(name);
        } catch (error) {
        }
      }
    }
    this.fonts = usable.slice(0, 24);
  }

  build() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.fonts, (name: string) => {
          Text(name)
            .fontSize(12)
            .fontFamily(name)
            .fontColor(this.current === name
              ? $r('app.color.design_on_accent') : $r('app.color.design_text_primary'))
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(12)
            .backgroundColor(this.current === name
              ? $r('app.color.design_accent') : $r('app.color.design_elevated'))
            .onClick(() => {
              this.onPick(name);
            })
        }, (name: string): string => `sysfont_${name}_${this.current === name}`)
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }
}
