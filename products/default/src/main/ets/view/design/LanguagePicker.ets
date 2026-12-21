import { i18n } from '@kit.LocalizationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';

const LOG: Logger = new Logger('LanguagePicker');

/** 支持的应用语言项（空/default 表示跟随系统）。 */
class LanguageOption {
  code: string = 'default';
  label: ResourceStr = '';

  constructor(code: string, label: ResourceStr) {
    this.code = code;
    this.label = label;
  }
}

/**
 * 应用语言选择器：调用 Localization Kit 的 setAppPreferredLanguage 即时切换界面语言，
 * 独立子组件避免 SettingsSheet 膨胀。
 */
@ComponentV2
export struct LanguagePicker {
  private static readonly OPTIONS: LanguageOption[] = [
    new LanguageOption('default', $r('app.string.settings_language_system')),
    new LanguageOption('zh-Hans', $r('app.string.settings_language_zh_hans')),
    new LanguageOption('zh-Hant', $r('app.string.settings_language_zh_hant')),
    new LanguageOption('en-Latn-US', $r('app.string.settings_language_en'))
  ];
  @Local current: string = 'default';
  @Local switched: boolean = false;

  aboutToAppear(): void {
    try {
      const lang: string = i18n.System.getAppPreferredLanguage();
      this.current = this.normalizeCode(lang);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`getAppPreferredLanguage failed, code=${err.code}`);
      this.current = 'default';
    }
  }

  private normalizeCode(raw: string): string {
    if (raw.length === 0 || raw === 'default') {
      return 'default';
    }
    const lower: string = raw.toLowerCase();
    if (lower.startsWith('zh-hant') || lower.startsWith('zh-tw') || lower.startsWith('zh-hk') ||
      lower.startsWith('zh-mo')) {
      return 'zh-Hant';
    }
    if (lower.startsWith('zh')) {
      return 'zh-Hans';
    }
    if (lower.startsWith('en')) {
      return 'en-Latn-US';
    }
    return 'default';
  }

  private applyLanguage(code: string): void {
    if (this.current === code) {
      return;
    }
    try {
      i18n.System.setAppPreferredLanguage(code);
      this.current = code;
      this.switched = true;
      LOG.info(`app preferred language set to ${code}`);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.error(`setAppPreferredLanguage(${code}) failed, code=${err.code}, message=${err.message}`);
    }
  }

  build() {
    Column({ space: 8 }) {
      Text($r('app.string.settings_language_label'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
        .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(LanguagePicker.OPTIONS, (opt: LanguageOption) => {
          Text(opt.label)
            .fontSize(12)
            .fontWeight(this.current === opt.code ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.current === opt.code
              ? $r('app.color.design_on_accent') : $r('app.color.design_text_primary'))
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .borderRadius(12)
            .backgroundColor(this.current === opt.code
              ? $r('app.color.design_accent') : $r('app.color.design_elevated'))
            .margin({ right: 6, bottom: 6 })
            .onClick(() => {
              this.applyLanguage(opt.code);
            })
        }, (opt: LanguageOption): string => `lang_${opt.code}_${this.current === opt.code}`)
      }
      .width('100%')

      if (this.switched) {
        Text($r('app.string.settings_language_restart_hint'))
          .fontSize(11)
          .fontColor($r('app.color.design_text_secondary'))
          .width('100%')
      }
    }
    .width('100%')
  }
}
