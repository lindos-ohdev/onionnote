import { common } from '@kit.AbilityKit';
import { UIContext } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { Logger } from '@ohos/common';

const LOG: Logger = new Logger('TypographyFont');

/** 自定义字体导入状态。 */
export enum FontImportStatus {
  SUCCESS = 'success',
  CANCELLED = 'cancelled',
  BUSY = 'busy',
  INVALID_FORMAT = 'invalid_format',
  TOO_LARGE = 'too_large',
  FAILED = 'failed'
}

/** 自定义字体导入结果。 */
export class CustomFontImportResult {
  public ok: boolean = false;
  public status: FontImportStatus = FontImportStatus.FAILED;
  public displayName: string = '';
  public sandboxFile: string = '';
  public familyAlias: string = '';
}

/**
 * 自定义字体沙箱导入与 ArkUI 注册助手：
 * - 系统 DocumentViewPicker 选择 `.ttf/.otf/.ttc` 字体后校验魔数与体积，
 *   通过 `fileIo.copyFile` 写入 `.tmp` 临时文件并 `fsync` + `rename` 原子落盘；
 * - 每次导入分配独立家族别名，防止重复覆盖同名别名时框架复用旧字形缓存；
 * - 注册走 `UIContext.getFont().registerFont`，使 Text / Span / RichEditor / TextArea 统一可用。
 */
export class TypographyFontHelper {
  public static readonly DEFAULT_FONT_FAMILY: string = 'HarmonyOS Sans';
  public static readonly MIN_FONT_BYTES: number = 12;
  public static readonly MAX_FONT_BYTES: number = 80 * 1024 * 1024;
  private static readonly FONTS_DIR: string = 'custom_fonts';
  private static readonly ERR_EEXIST: number = 13900015;

  private importing: boolean = false;
  private importGen: number = 0;

  /** 切换到系统字体或销毁上下文时，递增代际以忽略尚未完成的选择或复制。 */
  public cancelImport(): void {
    this.importGen++;
  }

  /** 提取文件小写扩展名（含点号）；无扩展名返回空串。 */
  public static extensionOf(name: string): string {
    const dotIdx: number = name.lastIndexOf('.');
    return dotIdx >= 0 ? name.substring(dotIdx).toLowerCase() : '';
  }

  /** 判断文件名扩展名是否为受支持的字体格式（.ttf / .otf / .ttc）。 */
  public static isSupportedFontExtension(name: string): boolean {
    const ext: string = TypographyFontHelper.extensionOf(name);
    return ext === '.ttf' || ext === '.otf' || ext === '.ttc';
  }

  /** 判断字体文件字节数是否处于合理范围（12 B ~ 80 MB）。 */
  public static isValidFontSize(bytes: number): boolean {
    return Number.isFinite(bytes) &&
      bytes >= TypographyFontHelper.MIN_FONT_BYTES &&
      bytes <= TypographyFontHelper.MAX_FONT_BYTES;
  }

  /**
   * 校验 sfnt / TTC 字体文件头魔数：
   * - TrueType: `00 01 00 00`
   * - OpenType CFF: `OTTO` (`4F 54 54 4F`)
   * - Apple TrueType: `true` (`74 72 75 65`)
   * - Type 1 sfnt: `typ1` (`74 79 70 31`)
   * - TrueType Collection: `ttcf` (`74 74 63 66`)
   */
  public static isValidFontHeader(header: Uint8Array): boolean {
    if (header.length < 4) {
      return false;
    }
    const b0: number = header[0];
    const b1: number = header[1];
    const b2: number = header[2];
    const b3: number = header[3];
    if (b0 === 0x00 && b1 === 0x01 && b2 === 0x00 && b3 === 0x00) {
      return true;
    }
    if (b0 === 0x4F && b1 === 0x54 && b2 === 0x54 && b3 === 0x4F) {
      return true;
    }
    if (b0 === 0x74 && b1 === 0x72 && b2 === 0x75 && b3 === 0x65) {
      return true;
    }
    if (b0 === 0x74 && b1 === 0x79 && b2 === 0x70 && b3 === 0x31) {
      return true;
    }
    if (b0 === 0x74 && b1 === 0x74 && b2 === 0x63 && b3 === 0x66) {
      return true;
    }
    return false;
  }

  /** 仅允许单段沙箱文件名，防止路径逃逸。 */
  public static isSafeSandboxFileName(name: string): boolean {
    return name.length > 0 && !name.includes('/') && !name.includes('\\') && !name.includes('..');
  }

  /** 拉起系统文件选择器并把字体文件导入应用沙箱。 */
  public async pickAndCopyFont(context: common.Context): Promise<CustomFontImportResult> {
    if (this.importing) {
      return TypographyFontHelper.makeStatus(FontImportStatus.BUSY);
    }
    this.importing = true;
    const myGen: number = ++this.importGen;
    try {
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.ttf', '.otf', '.ttc'];
      const uris: string[] = await documentPicker.select(options);
      if (myGen !== this.importGen || uris.length === 0) {
        return TypographyFontHelper.makeStatus(FontImportStatus.CANCELLED);
      }
      const result: CustomFontImportResult = await TypographyFontHelper.copyFontUriToSandbox(
        context, uris[0], (): boolean => myGen !== this.importGen);
      if (myGen !== this.importGen) {
        TypographyFontHelper.removeSandboxFont(context, result.sandboxFile);
        return TypographyFontHelper.makeStatus(FontImportStatus.CANCELLED);
      }
      return result;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.error(`pick custom font failed: code=${err.code}, message=${err.message}`);
      return TypographyFontHelper.makeStatus(FontImportStatus.FAILED);
    } finally {
      this.importing = false;
    }
  }

  /** 校验扩展名、体积与魔数后，通过原生 `copyFile` + `.tmp`/`fsync`/`rename` 原子导入沙箱。 */
  private static async copyFontUriToSandbox(context: common.Context, uri: string,
    isCancelled: () => boolean): Promise<CustomFontImportResult> {
    const displayName: string = TypographyFontHelper.extractDisplayName(uri);
    if (!TypographyFontHelper.isSupportedFontExtension(displayName)) {
      return TypographyFontHelper.makeStatus(FontImportStatus.INVALID_FORMAT);
    }
    const ext: string = TypographyFontHelper.extensionOf(displayName);
    const probeStatus: FontImportStatus = await TypographyFontHelper.probeFontUri(uri);
    if (probeStatus !== FontImportStatus.SUCCESS) {
      return TypographyFontHelper.makeStatus(probeStatus);
    }
    if (isCancelled()) {
      return TypographyFontHelper.makeStatus(FontImportStatus.CANCELLED);
    }
    const dir: string = `${context.filesDir}/${TypographyFontHelper.FONTS_DIR}`;
    const stamp: number = Date.now();
    const targetFile: string = `font_${stamp}${ext}`;
    const tmpFile: string = `${targetFile}.tmp`;
    const tmpAbs: string = `${dir}/${tmpFile}`;
    const targetAbs: string = `${dir}/${targetFile}`;
    try {
      await TypographyFontHelper.ensureFontsDir(dir);
      const copyStatus: FontImportStatus = await TypographyFontHelper.copyFileAtomic(uri, tmpAbs);
      if (copyStatus !== FontImportStatus.SUCCESS) {
        TypographyFontHelper.removeSandboxFont(context, tmpFile);
        return TypographyFontHelper.makeStatus(copyStatus);
      }
      if (isCancelled()) {
        TypographyFontHelper.removeSandboxFont(context, tmpFile);
        return TypographyFontHelper.makeStatus(FontImportStatus.CANCELLED);
      }
      await fileIo.rename(tmpAbs, targetAbs);
      const res: CustomFontImportResult = TypographyFontHelper.makeStatus(FontImportStatus.SUCCESS);
      res.ok = true;
      res.displayName = displayName;
      res.sandboxFile = targetFile;
      res.familyAlias = `OnionCustom_${stamp}`;
      return res;
    } catch (error) {
      TypographyFontHelper.removeSandboxFont(context, tmpFile);
      TypographyFontHelper.removeSandboxFont(context, targetFile);
      const err: BusinessError = error as BusinessError;
      LOG.error(`copy font file to sandbox failed: code=${err.code}, message=${err.message}`);
      return TypographyFontHelper.makeStatus(FontImportStatus.FAILED);
    }
  }

  /** 向 ArkUI 注册沙箱内的自定义字体，返回可直接传给 fontFamily 的别名；失败返回默认字体。 */
  public static registerSandboxFont(context: common.Context | null, uiContext: UIContext | null,
    sandboxFile: string, familyAlias: string): string {
    if (context === null || uiContext === null || familyAlias.length === 0 ||
      !TypographyFontHelper.isSafeSandboxFileName(sandboxFile)) {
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
      const err: BusinessError = error as BusinessError;
      LOG.warn(`register custom font failed: ${sandboxFile}, code=${err.code}, message=${err.message}`);
      return TypographyFontHelper.DEFAULT_FONT_FAMILY;
    }
  }

  /** 删除沙箱中旧的自定义字体文件或残留临时文件。 */
  public static removeSandboxFont(context: common.Context | null, sandboxFile: string): void {
    if (context === null || !TypographyFontHelper.isSafeSandboxFileName(sandboxFile)) {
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

  private static makeStatus(status: FontImportStatus): CustomFontImportResult {
    const res: CustomFontImportResult = new CustomFontImportResult();
    res.status = status;
    return res;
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

  private static async ensureFontsDir(dir: string): Promise<void> {
    if (await fileIo.access(dir)) {
      return;
    }
    try {
      await fileIo.mkdir(dir, true);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      if (err.code !== TypographyFontHelper.ERR_EEXIST) {
        throw new Error(`mkdir custom_fonts failed: code=${err.code}, message=${err.message}`);
      }
    }
  }

  /**
   * 独立打开 URI 预检体积与文件头魔数并关闭，避免 `read` 推进 fd 偏移后影响后续 `copyFile`。
   * 部分虚拟文件提供者可能将 `stat.size` 报为 0，故仅在 `stat.size > MAX_FONT_BYTES` 时提前拦截；
   * 真正 0 字节或不足 12 字节的文件会在读头及复制后 `stat` 复核处被拒。
   */
  private static async probeFontUri(uri: string): Promise<FontImportStatus> {
    let src: fileIo.File | null = null;
    try {
      src = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      const st: fileIo.Stat = await fileIo.stat(src.fd);
      if (st.size > TypographyFontHelper.MAX_FONT_BYTES) {
        return FontImportStatus.TOO_LARGE;
      }
      const headerBuf: ArrayBuffer = new ArrayBuffer(TypographyFontHelper.MIN_FONT_BYTES);
      const bytesRead: number = await fileIo.read(src.fd, headerBuf);
      if (bytesRead < TypographyFontHelper.MIN_FONT_BYTES) {
        return FontImportStatus.INVALID_FORMAT;
      }
      if (!TypographyFontHelper.isValidFontHeader(new Uint8Array(headerBuf, 0, bytesRead))) {
        return FontImportStatus.INVALID_FORMAT;
      }
      return FontImportStatus.SUCCESS;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.error(`probe custom font failed: code=${err.code}, message=${err.message}`);
      return FontImportStatus.FAILED;
    } finally {
      if (src !== null) {
        await TypographyFontHelper.safeCloseAsync(src);
      }
    }
  }

  /** 使用独立打开的源/目标 fd 执行原生 `copyFile`，并在 `fsync` 前复核真实落盘体积。 */
  private static async copyFileAtomic(uri: string, tmpAbs: string): Promise<FontImportStatus> {
    let src: fileIo.File | null = null;
    let dest: fileIo.File | null = null;
    try {
      src = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      dest = await fileIo.open(tmpAbs,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      await fileIo.copyFile(src.fd, dest.fd, 0);
      const copiedStat: fileIo.Stat = await fileIo.stat(dest.fd);
      if (copiedStat.size > TypographyFontHelper.MAX_FONT_BYTES) {
        return FontImportStatus.TOO_LARGE;
      }
      if (!TypographyFontHelper.isValidFontSize(copiedStat.size)) {
        return FontImportStatus.INVALID_FORMAT;
      }
      await fileIo.fsync(dest.fd);
      return FontImportStatus.SUCCESS;
    } finally {
      if (dest !== null) {
        await TypographyFontHelper.safeCloseAsync(dest);
      }
      if (src !== null) {
        await TypographyFontHelper.safeCloseAsync(src);
      }
    }
  }

  /** 关闭文件句柄时不抛出二次异常，避免掩盖主 I/O 错误码。 */
  private static async safeCloseAsync(file: fileIo.File): Promise<void> {
    try {
      await fileIo.close(file);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`close font fd failed: code=${err.code}, message=${err.message}`);
    }
  }
}
