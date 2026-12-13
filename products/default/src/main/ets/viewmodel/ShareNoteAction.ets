import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';
import { VaultViewModel } from './VaultViewModel';
import { ShareCardController, ShareCardHost } from '../view/design/NoteShareCard';

const LOG: Logger = new Logger('ShareNoteAction');

/** 笔记分享为图片：读取笔记原文并交给离屏卡片组件渲染。 */
export class ShareNoteAction {
  /** 使用全局注册的分享卡片（由常驻挂载的 NoteShareCard 提供）。 */
  public static runWithHost(vm: VaultViewModel, path: string): void {
    const controller: ShareCardController | null = ShareCardHost.controller;
    if (controller !== null) {
      ShareNoteAction.run(vm, path, controller);
    }
  }

  public static run(vm: VaultViewModel, path: string, controller: ShareCardController): void {
    const root: string = vm.currentVault.rootPath;
    if (root.length === 0) {
      return;
    }
    try {
      const content: string = fileIo.readTextSync(`${root}/${path}`);
      const parts: string[] = path.split('/');
      const name: string = parts.length > 0 ? parts[parts.length - 1] : path;
      const title: string = name.replace(/\.md$/i, '');
      controller.share(title, content);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.error(`read note for share failed, code=${err.code}`);
    }
  }
}
