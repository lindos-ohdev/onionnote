import { ShareExtensionAbility as BaseShareExtensionAbility, UIExtensionContentSession, Want }
  from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';
import { ExternalTextReadResult, VaultManager } from '@ohos/vault';
import { ShareDraftItem, ShareNoteHelper } from './ShareNoteHelper';

const LOG: Logger = new Logger('OnionNoteShare');
const MAX_SHARE_ITEMS: number = 10;

/** 分享面板扩展：解析系统分享数据并拉起轻量分享详情页（遵守华为 share-sec-panel / share-sec-panel-back 规范）。 */
export default class ShareExtensionAbility extends BaseShareExtensionAbility {
  private activeStorage: LocalStorage | null = null;

  onCreate(): void {
    LOG.info('share extension created');
  }

  onSessionCreate(want: Want, session: UIExtensionContentSession): void {
    systemShare.getSharedData(want).then((data: systemShare.SharedData): void => {
      const items: ShareDraftItem[] = this.extractDraftItems(data.getRecords(), want);
      if (items.length === 0) {
        LOG.warn('share payload has no readable text records');
        this.terminateWithCode(session, systemShare.ShareAbilityResultCode.ERROR);
        return;
      }
      const storage: LocalStorage = new LocalStorage();
      storage.setOrCreate('shareSession', session);
      storage.setOrCreate('shareItems', items);
      this.activeStorage = storage;
      session.loadContent('pages/ShareDetailPage', storage);
    }).catch((error: BusinessError): void => {
      LOG.error(`getSharedData failed, code=${error.code}, message=${error.message}`);
      const fallbackItems: ShareDraftItem[] = this.extractFallbackItems(want);
      if (fallbackItems.length === 0) {
        this.terminateWithCode(session, systemShare.ShareAbilityResultCode.ERROR);
        return;
      }
      const storage: LocalStorage = new LocalStorage();
      storage.setOrCreate('shareSession', session);
      storage.setOrCreate('shareItems', fallbackItems);
      this.activeStorage = storage;
      session.loadContent('pages/ShareDetailPage', storage);
    });
  }

  onSessionDestroy(_session: UIExtensionContentSession): void {
    if (this.activeStorage !== null) {
      this.activeStorage.clear();
      this.activeStorage = null;
    }
  }

  onDestroy(): void {
    if (this.activeStorage !== null) {
      this.activeStorage.clear();
      this.activeStorage = null;
    }
  }

  private terminateWithCode(session: UIExtensionContentSession,
    code: systemShare.ShareAbilityResultCode): void {
    session.terminateSelfWithResult({
      resultCode: code
    }).catch((err: BusinessError): void => {
      LOG.error(`terminateSelfWithResult failed, code=${err.code}, message=${err.message}`);
    });
  }

  /** 将系统 SharedRecord 列表解析为待保存草案列表（支持多文件与纯文本分享）。 */
  private extractDraftItems(records: Array<systemShare.SharedRecord>, want: Want): ShareDraftItem[] {
    const items: ShareDraftItem[] = [];
    for (const record of records) {
      if (items.length >= MAX_SHARE_ITEMS) {
        break;
      }
      const recordContent: string = record.content ?? '';
      const recordTitle: string = record.title ?? '';
      const recordUri: string = record.uri ?? '';
      const recordUtd: string = record.utd ?? '';
      if (recordUri.length > 0) {
        const detailed: ExternalTextReadResult | null = VaultManager.readUriTextDetailed(recordUri);
        if (detailed !== null && detailed.text.length > 0) {
          const item: ShareDraftItem = new ShareDraftItem();
          item.fileName = VaultManager.extractUriFileName(recordUri);
          const rawBase: string = recordTitle.trim().length > 0 ? recordTitle : item.fileName;
          item.title = ShareNoteHelper.sanitizeNoteBaseName(rawBase, '分享内容');
          item.content = detailed.text;
          item.byteSize = detailed.byteSize;
          item.isTruncated = detailed.truncated;
          item.isFromFile = true;
          item.utd = recordUtd;
          items.push(item);
          continue;
        }
      }
      if (recordContent.length > 0) {
        const item: ShareDraftItem = new ShareDraftItem();
        const fallbackTitle: string = recordTitle.trim().length > 0 ? recordTitle : '分享内容';
        item.fileName = fallbackTitle;
        item.title = ShareNoteHelper.sanitizeNoteBaseName(fallbackTitle, '分享内容');
        item.content = recordContent;
        item.byteSize = recordContent.length;
        item.isTruncated = false;
        item.isFromFile = false;
        item.utd = recordUtd;
        items.push(item);
      }
    }
    if (items.length === 0) {
      return this.extractFallbackItems(want);
    }
    return items;
  }

  /** 兜底：兼容旧版分享方直接通过 want parameters 传递文本与标题。 */
  private extractFallbackItems(want: Want): ShareDraftItem[] {
    const text: string = this.extractParamText(want, ['ohos.share.keyContent', 'keyContent', 'content', 'text']);
    if (text.length === 0) {
      return [];
    }
    const title: string = this.extractParamText(want, ['ohos.share.keyTitle', 'keyTitle', 'title', 'subject']);
    const item: ShareDraftItem = new ShareDraftItem();
    item.fileName = title.length > 0 ? title : '分享内容';
    item.title = ShareNoteHelper.sanitizeNoteBaseName(item.fileName, '分享内容');
    item.content = text;
    item.byteSize = text.length;
    item.isTruncated = false;
    item.isFromFile = false;
    item.utd = 'general.plain-text';
    return [item];
  }

  private extractParamText(want: Want, keys: string[]): string {
    const parameters = want.parameters;
    if (parameters === undefined) {
      return '';
    }
    for (const key of keys) {
      const value: Object = parameters[key];
      if (value === undefined) {
        continue;
      }
      const text: string = String(value);
      if (text.length > 0) {
        return text;
      }
    }
    return '';
  }
}
