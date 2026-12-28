import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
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

  private importing: boolean = false;
  private cancelled: boolean = false;

  /** 切换到系统字体时，忽略尚未完成的选择或复制。 */
  public cancelImport(): void {
    this.cancelled = true;
  }

  /** 拉起系统文件选择器并把字体文件导入应用沙箱。 */
  public async pickAndCopyFont(context: common.Context): Promise<CustomFontImportResult> {
    const empty: CustomFontImportResult = new CustomFontImportResult();
    if (this.importing) {
      return empty;
    }
    this.importing = true;
    this.cancelled = false;
    try {
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.ttf', '.otf', '.ttc'];
      const uris: string[] = await documentPicker.select(options);
      if (this.cancelled || uris.length === 0) {
        return empty;
      }
      const result: CustomFontImportResult = await TypographyFontHelper.copyFontUriToSandbox(context, uris[0]);
      if (this.cancelled) {
        TypographyFontHelper.removeSandboxFont(context, result.sandboxFile);
        return empty;
      }
      return result;
    } catch (error) {
      LOG.error('pick custom font failed');
      return empty;
    } finally {
      this.importing = false;
    }
  }

  /** 将系统文件 URI 复制至应用沙箱并校验扩展名。 */
  private static async copyFontUriToSandbox(context: common.Context, uri: string): Promise<CustomFontImportResult> {
    const empty: CustomFontImportResult = new CustomFontImportResult();
    const displayName: string = TypographyFontHelper.extractDisplayName(uri);
    const dotIdx: number = displayName.lastIndexOf('.');
    const ext: string = dotIdx >= 0 ? displayName.substring(dotIdx).toLowerCase() : '';
    if (ext !== '.ttf' && ext !== '.otf' && ext !== '.ttc') {
      return empty;
    }
    const dir: string = `${context.filesDir}/${TypographyFontHelper.FONTS_DIR}`;
    let targetFile: string = '';
    try {
      if (!(await fileIo.access(dir))) {
        await fileIo.mkdir(dir, true);
      }
      const stamp: number = Date.now();
      targetFile = `font_${stamp}${ext}`;
      const targetAbs: string = `${dir}/${targetFile}`;
      await TypographyFontHelper.copyUriContent(uri, targetAbs);
      const res: CustomFontImportResult = new CustomFontImportResult();
      res.ok = true;
      res.displayName = displayName;
      res.sandboxFile = targetFile;
      res.familyAlias = `OnionCustom_${stamp}`;
      return res;
    } catch (error) {
      TypographyFontHelper.removeSandboxFont(context, targetFile);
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

  private static async copyUriContent(uri: string, destAbs: string): Promise<void> {
    const src: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const dest: fileIo.File = await fileIo.open(destAbs,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        const chunk: ArrayBuffer = new ArrayBuffer(65536);
        let bytesRead: number = await fileIo.read(src.fd, chunk);
        while (bytesRead > 0) {
          const written: number = await fileIo.write(dest.fd, chunk, { length: bytesRead });
          if (written !== bytesRead) {
            throw new Error('Incomplete font write');
          }
          bytesRead = await fileIo.read(src.fd, chunk);
        }
        await fileIo.fsync(dest.fd);
      } finally {
        await fileIo.close(dest);
      }
    } finally {
      await fileIo.close(src);
    }
  }
}
