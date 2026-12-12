import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { Logger } from '@ohos/common';

const LOG: Logger = new Logger('TypographyFont');

/** 自定义字体导入结果。 */
export class CustomFontImportResult {
  public ok: boolean = false;
  public displayName: string = '';
  public sandboxFile: string = '';
  public familyAlias: string = '';
}

/**
 * 自定义字体沙箱导入与 ArkUI 注册助手：
 * - 系统 DocumentViewPicker 选择 `.ttf/.otf/.ttc` 字体后拷贝至应用沙箱 `filesDir/fonts/`
 *   （规避 Picker URI 应用重启后临时授权失效问题）；
 * - 每次导入分配独立家族别名，防止重复覆盖同名别名时框架复用旧字形缓存；
 * - 注册走 `UIContext.getFont().registerFont`，使 Text / Span / RichEditor / TextArea 统一可用。
 */
export class TypographyFontHelper {
  public static readonly DEFAULT_FONT_FAMILY: string = 'HarmonyOS Sans';
  private static readonly FONTS_DIR: string = 'custom_fonts';

  /** 拉起系统文件选择器并把字体文件导入应用沙箱。 */
  public static async pickAndCopyFont(context: common.Context,
    previousFile: string = ''): Promise<CustomFontImportResult> {
    const empty: CustomFontImportResult = new CustomFontImportResult();
    try {
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.ttf', '.otf', '.ttc'];
      const uris: string[] = await documentPicker.select(options);
      if (uris.length === 0) {
        return empty;
      }
      return TypographyFontHelper.copyFontUriToSandbox(context, uris[0], previousFile);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.error(`pick custom font failed: code=${err.code}`);
      return empty;
    }
  }

  /** 将系统文件 URI 复制至应用沙箱并校验扩展名。 */
  public static copyFontUriToSandbox(context: common.Context, uri: string,
    previousFile: string = ''): CustomFontImportResult {
    const empty: CustomFontImportResult = new CustomFontImportResult();
    const displayName: string = TypographyFontHelper.extractDisplayName(uri);
    const dotIdx: number = displayName.lastIndexOf('.');
    const ext: string = dotIdx >= 0 ? displayName.substring(dotIdx).toLowerCase() : '';
    if (ext !== '.ttf' && ext !== '.otf' && ext !== '.ttc') {
      return empty;
    }
    const dir: string = `${context.filesDir}/${TypographyFontHelper.FONTS_DIR}`;
    try {
      if (!fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir, true);
      }
      const stamp: number = Date.now();
      const targetFile: string = `font_${stamp}${ext}`;
      const targetAbs: string = `${dir}/${targetFile}`;
      TypographyFontHelper.copyUriContent(uri, targetAbs);
      if (previousFile.length > 0 && previousFile !== targetFile) {
        TypographyFontHelper.removeSandboxFont(context, previousFile);
      }
      const res: CustomFontImportResult = new CustomFontImportResult();
      res.ok = true;
      res.displayName = displayName;
      res.sandboxFile = targetFile;
      res.familyAlias = `OnionCustom_${stamp}`;
      return res;
    } catch (error) {
      LOG.error('copy font file to sandbox failed');
      return empty;
    }
  }

  /** 向 ArkUI 注册沙箱内的自定义字体，返回可直接传给 fontFamily 的别名；失败返回默认字体。 */
  public static registerSandboxFont(context: common.Context | null, uiContext: UIContext | null,
    sandboxFile: string, familyAlias: string): string {
    if (context === null || uiContext === null || sandboxFile.length === 0 || familyAlias.length === 0) {
      return TypographyFontHelper.DEFAULT_FONT_FAMILY;
    }
    const absPath: string = `${context.filesDir}/${TypographyFontHelper.FONTS_DIR}/${sandboxFile}`;
    try {
      if (!fileIo.accessSync(absPath)) {
        return TypographyFontHelper.DEFAULT_FONT_FAMILY;
      }
      uiContext.getFont().registerFont({
        familyName: familyAlias,
        familySrc: `file://${absPath}`
      });
      return familyAlias;
    } catch (error) {
      LOG.warn(`register custom font failed: ${sandboxFile}`);
      return TypographyFontHelper.DEFAULT_FONT_FAMILY;
    }
  }

  /** 删除沙箱中旧的自定义字体文件。 */
  public static removeSandboxFont(context: common.Context | null, sandboxFile: string): void {
    if (context === null || sandboxFile.length === 0) {
      return;
    }
    // 防路径逃逸：只允许单段文件名。
    if (sandboxFile.includes('/') || sandboxFile.includes('\\') || sandboxFile.includes('..')) {
      return;
    }
    const absPath: string = `${context.filesDir}/${TypographyFontHelper.FONTS_DIR}/${sandboxFile}`;
    try {
      if (fileIo.accessSync(absPath)) {
        fileIo.unlinkSync(absPath);
      }
    } catch (_err) {
    }
  }

  private static extractDisplayName(uri: string): string {
    const clean: string = uri.split('?')[0];
    const slash: number = clean.lastIndexOf('/');
    const raw: string = slash >= 0 ? clean.substring(slash + 1) : clean;
    try {
      return decodeURIComponent(raw);
    } catch (_err) {
      return raw;
    }
  }

  private static copyUriContent(uri: string, destAbs: string): void {
    const src = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const dest = fileIo.openSync(destAbs,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        const chunk: ArrayBuffer = new ArrayBuffer(65536);
        let bytesRead: number = fileIo.readSync(src.fd, chunk);
        while (bytesRead > 0) {
          fileIo.writeSync(dest.fd, chunk, { length: bytesRead });
          bytesRead = fileIo.readSync(src.fd, chunk);
        }
        fileIo.fsyncSync(dest.fd);
      } finally {
        fileIo.closeSync(dest);
      }
    } finally {
      fileIo.closeSync(src);
    }
  }
}
