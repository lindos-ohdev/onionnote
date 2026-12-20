import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';

const LOG: Logger = new Logger('ShareAsImage');

/** 笔记分享为图片：编码 PNG 落盘并拉起系统分享面板。 */
export class ShareAsImage {
  /** 把 PixelMap 保存为 PNG 并调用系统分享。返回是否成功拉起分享。 */
  public static async share(context: common.UIAbilityContext, pixelMap: image.PixelMap,
    title: string): Promise<boolean> {
    try {
      const packer: image.ImagePacker = image.createImagePacker();
      const buffer: ArrayBuffer = await packer.packing(pixelMap, { format: 'image/jpeg', quality: 88 });
      packer.release();
      LOG.info(`share image bytes=${buffer.byteLength}`);
      const dir: string = `${context.cacheDir}/share`;
      if (!fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir, true);
      }
      const filePath: string = `${dir}/note_${Date.now()}.jpg`;
      const file = fileIo.openSync(filePath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, buffer);
      } finally {
        fileIo.closeSync(file);
      }
      const record: systemShare.SharedRecord = {
        utd: 'general.image',
        uri: fileUri.getUriFromPath(filePath),
        title: title.length > 0 ? title : 'note'
      };
      const data: systemShare.SharedData = new systemShare.SharedData(record);
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      await controller.show(context, {
        selectionMode: systemShare.SelectionMode.SINGLE
      });
      return true;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.error(`share note image failed, code=${err.code}, message=${err.message}`);
      return false;
    }
  }
}
