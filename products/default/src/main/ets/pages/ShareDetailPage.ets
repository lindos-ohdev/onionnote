import { common, UIExtensionContentSession } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { MdDocument, NoteRow, VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { MarkdownParser } from '@ohos/markdown';
import { ExtensionBridge, IndexPipeline, NoteDao, VaultManager } from '@ohos/vault';
import { ShareDraftItem, ShareNoteHelper } from '../share/ShareNoteHelper';

const LOG: Logger = new Logger('OnionNoteShareUI');

/** 系统分享详情页（嵌入 ShareExtensionAbility 宿主窗口，遵循 share-sec-panel / share-sec-panel-back 规范）。 */
@Entry
@Component
struct ShareDetailPage {
  private storage: LocalStorage | undefined = undefined;
  private session: UIExtensionContentSession | undefined = undefined;
  private manager: VaultManager | null = null;
  private disposed: boolean = false;
  private closeTimer: number = -1;

  @State loading: boolean = true;
  @State saving: boolean = false;
  @State savedMessage: string = '';
  @State errorResource: Resource | null = null;
  @State items: ShareDraftItem[] = [];
  @State singleTitleInput: string = '';
  @State vaults: VaultInfo[] = [];
  @State selectedVaultId: number = -1;
  @State folders: string[] = [];
  @State selectedFolder: string = '';
  @State showCustomFolder: boolean = false;
  @State customFolderInput: string = '';
  @State existingFiles: string[] = [];
  @State defaultFolderHint: string = '';

  aboutToAppear(): void {
    this.storage = this.getUIContext().getSharedLocalStorage();
    if (this.storage !== undefined) {
      this.session = this.storage.get<UIExtensionContentSession>('shareSession');
      const loadedItems: ShareDraftItem[] | undefined = this.storage.get<ShareDraftItem[]>('shareItems');
      if (loadedItems !== undefined && loadedItems.length > 0) {
        this.items = loadedItems;
        this.singleTitleInput = loadedItems[0].title;
      }
    }
    this.bootstrap();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    if (this.closeTimer !== -1) {
      clearTimeout(this.closeTimer);
      this.closeTimer = -1;
    }
  }

  private getHostContext(): common.Context | undefined {
    return this.getUIContext().getHostContext();
  }

  private async bootstrap(): Promise<void> {
    if (this.items.length === 0) {
      this.loading = false;
      this.errorResource = $r('app.string.share_detail_empty_error');
      return;
    }
    const context: common.Context | undefined = this.getHostContext();
    if (context === undefined) {
      this.loading = false;
      this.errorResource = $r('app.string.share_detail_save_failed');
      return;
    }
    try {
      this.manager = await VaultManager.create(context);
      const list: VaultInfo[] = await this.manager.listVaults();
      if (this.disposed) {
        return;
      }
      this.vaults = list;
      const active: VaultInfo | null = await ExtensionBridge.resolveActiveVault(context, list);
      if (active === null) {
        this.loading = false;
        this.errorResource = $r('app.string.share_detail_no_vault');
        return;
      }
      await this.selectVault(active, true);
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`bootstrap share detail failed: code=${err.code}, message=${err.message}`);
      this.errorResource = $r('app.string.share_detail_save_failed');
    } finally {
      if (!this.disposed) {
        this.loading = false;
      }
    }
  }

  private async selectVault(vault: VaultInfo, applyDefaultFolder: boolean): Promise<void> {
    const context: common.Context | undefined = this.getHostContext();
    const manager: VaultManager | null = this.manager;
    if (context === undefined || manager === null) {
      return;
    }
    this.selectedVaultId = vault.id;
    this.errorResource = null;
    const indexedPaths: string[] = await NoteDao.listPathsByVault(context, vault.id);
    const directFolders: string[] = manager.listDirectFolders(vault, '');
    const defaultDir: string = await ExtensionBridge.resolveVaultNewNoteFolder(context, vault.id);
    if (this.disposed || this.selectedVaultId !== vault.id) {
      return;
    }
    this.defaultFolderHint = defaultDir;
    const mergedFolders: string[] = ShareNoteHelper.extractFoldersFromPaths(indexedPaths);
    for (const dir of directFolders) {
      if (!mergedFolders.includes(dir)) {
        mergedFolders.push(dir);
      }
    }
    if (defaultDir.length > 0 && !mergedFolders.includes(defaultDir)) {
      mergedFolders.push(defaultDir);
    }
    mergedFolders.sort();
    this.folders = mergedFolders;
    if (applyDefaultFolder) {
      this.selectedFolder = defaultDir;
      this.showCustomFolder = false;
      this.customFolderInput = '';
    } else if (this.selectedFolder.length > 0 && !mergedFolders.includes(this.selectedFolder)) {
      this.selectedFolder = '';
    }
    this.refreshExistingFiles(vault, indexedPaths);
  }

  private getSelectedVault(): VaultInfo | null {
    for (const vault of this.vaults) {
      if (vault.id === this.selectedVaultId) {
        return vault;
      }
    }
    return null;
  }

  private refreshExistingFiles(vault: VaultInfo, indexedPaths: string[] | null = null): void {
    const manager: VaultManager | null = this.manager;
    if (manager === null) {
      return;
    }
    const targetFolder: string = this.effectiveFolder();
    const diskPaths: string[] = manager.listDirectFilePaths(vault, targetFolder);
    const combined: string[] = indexedPaths !== null ? indexedPaths.slice() : this.existingFiles.slice();
    for (const p of diskPaths) {
      if (!combined.includes(p)) {
        combined.push(p);
      }
    }
    this.existingFiles = combined;
  }

  private effectiveFolder(): string {
    if (this.showCustomFolder) {
      return ShareNoteHelper.sanitizeRelativeFolder(this.customFolderInput);
    }
    return ShareNoteHelper.sanitizeRelativeFolder(this.selectedFolder);
  }

  private isCustomFolderInvalid(): boolean {
    if (!this.showCustomFolder) {
      return false;
    }
    const raw: string = this.customFolderInput.trim();
    return raw.length > 0 && ShareNoteHelper.sanitizeRelativeFolder(raw).length === 0;
  }

  private previewTargetPath(): string {
    if (this.items.length === 0) {
      return '';
    }
    const folder: string = this.effectiveFolder();
    const rawTitle: string = this.items.length === 1 ? this.singleTitleInput : this.items[0].title;
    const baseName: string = ShareNoteHelper.sanitizeNoteBaseName(rawTitle, '分享内容');
    return folder.length > 0 ? `${folder}/${baseName}.md` : `${baseName}.md`;
  }

  private willCollideSingle(): boolean {
    if (this.items.length !== 1) {
      return false;
    }
    const primary: string = this.previewTargetPath();
    return primary.length > 0 && ShareNoteHelper.isPathOccupied(primary, this.existingFiles);
  }

  private terminate(resultCode: systemShare.ShareAbilityResultCode): void {
    if (this.storage !== undefined) {
      this.storage.clear();
      this.storage = undefined;
    }
    if (this.session !== undefined) {
      this.session.terminateSelfWithResult({
        resultCode: resultCode
      }).catch((err: BusinessError): void => {
        LOG.error(`terminate share session failed: code=${err.code}, message=${err.message}`);
      });
    }
  }

  private handleCancel(): void {
    if (this.saving) {
      return;
    }
    const code: systemShare.ShareAbilityResultCode =
      (this.vaults.length === 0 || this.items.length === 0)
        ? systemShare.ShareAbilityResultCode.ERROR
        : systemShare.ShareAbilityResultCode.BACK;
    this.terminate(code);
  }

  private async handleSave(): Promise<void> {
    if (this.saving || this.loading || this.savedMessage.length > 0) {
      return;
    }
    if (this.isCustomFolderInvalid()) {
      this.errorResource = $r('app.string.share_detail_folder_invalid');
      return;
    }
    const vault: VaultInfo | null = this.getSelectedVault();
    const context: common.Context | undefined = this.getHostContext();
    const manager: VaultManager | null = this.manager;
    if (vault === null || context === undefined || manager === null) {
      this.errorResource = $r('app.string.share_detail_no_vault');
      return;
    }
    this.saving = true;
    this.errorResource = null;
    try {
      const targetFolder: string = this.effectiveFolder();
      const occupied: string[] = (await NoteDao.listPathsByVault(context, vault.id)).slice();
      const diskPaths: string[] = manager.listDirectFilePaths(vault, targetFolder);
      for (const p of diskPaths) {
        if (!occupied.includes(p)) {
          occupied.push(p);
        }
      }
      const savedPaths: string[] = [];
      const now: Date = new Date();
      for (let i: number = 0; i < this.items.length; i++) {
        const item: ShareDraftItem = this.items[i];
        const chosenTitle: string = (this.items.length === 1 && this.singleTitleInput.trim().length > 0)
          ? this.singleTitleInput.trim()
          : item.title;
        const path: string = ShareNoteHelper.buildUniqueNotePath(
          chosenTitle, targetFolder, occupied, now, '分享内容');
        occupied.push(path);
        const content: string = ShareNoteHelper.composeNoteContent(chosenTitle, item.content, '分享内容');
        await manager.writeNote(vault, path, content);
        const refreshedRow: NoteRow | null = await manager.refreshNote(vault, path);
        if (refreshedRow !== null) {
          const doc: MdDocument = MarkdownParser.parse(content);
          await IndexPipeline.indexNote(context, refreshedRow, doc);
        }
        savedPaths.push(path);
      }
      if (savedPaths.length === 0) {
        this.errorResource = $r('app.string.share_detail_save_failed');
        this.saving = false;
        return;
      }
      await ExtensionBridge.markShareSaved(context, vault.id, savedPaths[savedPaths.length - 1]);
      LOG.info(`share detail saved: vaultId=${vault.id}, count=${savedPaths.length}, last=${savedPaths[savedPaths.length - 1]}`);
      this.savedMessage = savedPaths.length === 1
        ? `${savedPaths[0]}`
        : `${savedPaths.length}`;
      this.saving = false;
      this.closeTimer = setTimeout((): void => {
        if (!this.disposed) {
          this.terminate(systemShare.ShareAbilityResultCode.CLOSE);
        }
      }, 480);
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`save share detail failed: code=${err.code}, message=${err.message}`);
      this.errorResource = $r('app.string.share_detail_save_failed');
      this.saving = false;
    }
  }

  private totalBytes(): number {
    let total: number = 0;
    for (const item of this.items) {
      total += item.byteSize;
    }
    return total;
  }

  private hasTruncatedItem(): boolean {
    for (const item of this.items) {
      if (item.isTruncated) {
        return true;
      }
    }
    return false;
  }

  @Builder
  topBar() {
    Row({ space: 12 }) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(18)
          .fontColor([$r('app.color.design_text_primary')])
      }
      .width(38)
      .height(38)
      .backgroundColor($r('app.color.hm_input_bg'))
      .enabled(!this.saving)
      .accessibilityText($r('app.string.share_detail_cancel'))
      .onClick((): void => {
        this.handleCancel();
      })

      Stack({ alignContent: Alignment.Start }) {
        Text(this.items.length > 1
          ? $r('app.string.share_detail_title_multi', this.items.length)
          : $r('app.string.share_detail_title'))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.design_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .clip(true)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 10 })
  }

  @Builder
  filenameSection() {
    Column({ space: 8 }) {
      Text($r('app.string.share_detail_filename_label'))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_secondary'))

      TextInput({
        text: this.singleTitleInput,
        placeholder: $r('app.string.share_detail_filename_placeholder')
      })
        .fontSize(15)
        .fontColor($r('app.color.design_text_primary'))
        .backgroundColor($r('app.color.design_surface_solid'))
        .borderRadius(12)
        .border({ width: 0.5, color: $r('app.color.design_stroke') })
        .height(44)
        .padding({ left: 14, right: 14 })
        .onChange((val: string): void => {
          this.singleTitleInput = val;
        })

      if (this.willCollideSingle()) {
        Text($r('app.string.share_detail_collision_hint'))
          .fontSize(12)
          .fontColor($r('app.color.design_accent'))
      } else {
        Text(this.previewTargetPath())
          .fontSize(12)
          .fontColor($r('app.color.design_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  multiItemsSection() {
    Column({ space: 8 }) {
      Text($r('app.string.share_detail_items_label', this.items.length,
        ShareNoteHelper.formatByteSize(this.totalBytes())))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_secondary'))

      Column({ space: 6 }) {
        ForEach(this.items, (item: ShareDraftItem, idx: number) => {
          Row({ space: 10 }) {
            Text(ShareNoteHelper.detectTypeLabel(item))
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.design_accent'))
              .backgroundColor($r('app.color.design_accent_weak'))
              .padding({ left: 6, right: 6, top: 3, bottom: 3 })
              .borderRadius(6)
              .flexShrink(0)

            Text(`${item.title}.md`)
              .fontSize(14)
              .fontColor($r('app.color.design_text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)

            Text(ShareNoteHelper.formatByteSize(item.byteSize))
              .fontSize(12)
              .fontColor($r('app.color.design_text_secondary'))
              .flexShrink(0)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .backgroundColor($r('app.color.design_surface_solid'))
          .borderRadius(10)
          .border({ width: 0.5, color: $r('app.color.design_stroke') })
        }, (item: ShareDraftItem, idx: number): string => `${idx}_${item.fileName}_${item.byteSize}`)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  vaultSection() {
    Column({ space: 8 }) {
      Text($r('app.string.share_detail_vault_label'))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_secondary'))

      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.vaults, (vault: VaultInfo) => {
            Text(vault.name)
              .fontSize(14)
              .fontWeight(this.selectedVaultId === vault.id ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.selectedVaultId === vault.id
                ? $r('app.color.design_on_accent')
                : $r('app.color.design_text_primary'))
              .backgroundColor(this.selectedVaultId === vault.id
                ? $r('app.color.design_accent')
                : $r('app.color.design_surface_solid'))
              .border({
                width: 0.5,
                color: this.selectedVaultId === vault.id
                  ? $r('app.color.design_accent')
                  : $r('app.color.design_stroke')
              })
              .borderRadius(18)
              .padding({ left: 14, right: 14, top: 8, bottom: 8 })
              .maxLines(1)
              .onClick((): void => {
                if (this.selectedVaultId !== vault.id) {
                  this.selectVault(vault, true);
                }
              })
          }, (vault: VaultInfo): string => `${vault.id}_${vault.name}`)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  folderSection() {
    Column({ space: 8 }) {
      Row() {
        Text($r('app.string.share_detail_folder_label'))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_secondary'))
        Blank()
        if (this.defaultFolderHint.length > 0 && !this.showCustomFolder &&
          this.selectedFolder === this.defaultFolderHint) {
          Text($r('app.string.share_detail_default_badge'))
            .fontSize(11)
            .fontColor($r('app.color.design_accent'))
        }
      }
      .width('100%')

      Scroll() {
        Row({ space: 8 }) {
          Text($r('app.string.share_detail_root_folder'))
            .fontSize(13)
            .fontWeight(!this.showCustomFolder && this.selectedFolder.length === 0
              ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(!this.showCustomFolder && this.selectedFolder.length === 0
              ? $r('app.color.design_accent')
              : $r('app.color.design_text_primary'))
            .backgroundColor(!this.showCustomFolder && this.selectedFolder.length === 0
              ? $r('app.color.design_accent_weak')
              : $r('app.color.design_surface_solid'))
            .border({
              width: 0.5,
              color: !this.showCustomFolder && this.selectedFolder.length === 0
                ? $r('app.color.design_accent')
                : $r('app.color.design_stroke')
            })
            .borderRadius(16)
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .onClick((): void => {
              this.showCustomFolder = false;
              this.selectedFolder = '';
              const vault: VaultInfo | null = this.getSelectedVault();
              if (vault !== null) {
                this.refreshExistingFiles(vault, null);
              }
            })

          Text($r('app.string.share_detail_custom_folder'))
            .fontSize(13)
            .fontWeight(this.showCustomFolder ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.showCustomFolder
              ? $r('app.color.design_accent')
              : $r('app.color.design_text_primary'))
            .backgroundColor(this.showCustomFolder
              ? $r('app.color.design_accent_weak')
              : $r('app.color.design_surface_solid'))
            .border({
              width: 0.5,
              color: this.showCustomFolder
                ? $r('app.color.design_accent')
                : $r('app.color.design_stroke')
            })
            .borderRadius(16)
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .onClick((): void => {
              this.showCustomFolder = true;
              if (this.customFolderInput.length === 0 && this.selectedFolder.length > 0) {
                this.customFolderInput = this.selectedFolder;
              }
            })

          ForEach(this.folders, (folder: string) => {
            Text(folder)
              .fontSize(13)
              .fontWeight(!this.showCustomFolder && this.selectedFolder === folder
                ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(!this.showCustomFolder && this.selectedFolder === folder
                ? $r('app.color.design_accent')
                : $r('app.color.design_text_primary'))
              .backgroundColor(!this.showCustomFolder && this.selectedFolder === folder
                ? $r('app.color.design_accent_weak')
                : $r('app.color.design_surface_solid'))
              .border({
                width: 0.5,
                color: !this.showCustomFolder && this.selectedFolder === folder
                  ? $r('app.color.design_accent')
                  : $r('app.color.design_stroke')
              })
              .borderRadius(16)
              .padding({ left: 12, right: 12, top: 7, bottom: 7 })
              .maxLines(1)
              .onClick((): void => {
                this.showCustomFolder = false;
                this.selectedFolder = folder;
                const vault: VaultInfo | null = this.getSelectedVault();
                if (vault !== null) {
                  this.refreshExistingFiles(vault, null);
                }
              })
          }, (folder: string): string => folder)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .width('100%')

      if (this.showCustomFolder) {
        TextInput({
          text: this.customFolderInput,
          placeholder: $r('app.string.share_detail_custom_folder_placeholder')
        })
          .fontSize(14)
          .fontColor($r('app.color.design_text_primary'))
          .backgroundColor($r('app.color.design_surface_solid'))
          .borderRadius(12)
          .border({
            width: 0.5,
            color: this.isCustomFolderInvalid()
              ? $r('app.color.design_danger')
              : $r('app.color.design_stroke')
          })
          .height(42)
          .padding({ left: 12, right: 12 })
          .onChange((val: string): void => {
            this.customFolderInput = val;
            const vault: VaultInfo | null = this.getSelectedVault();
            if (vault !== null) {
              this.refreshExistingFiles(vault, null);
            }
          })

        if (this.isCustomFolderInvalid()) {
          Text($r('app.string.share_detail_folder_invalid'))
            .fontSize(12)
            .fontColor($r('app.color.design_danger'))
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  previewSection() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text($r('app.string.share_detail_preview_label'))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_secondary'))

        Blank()

        Text(ShareNoteHelper.detectTypeLabel(this.items[0]))
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.design_accent'))
          .backgroundColor($r('app.color.design_accent_weak'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)

        Text(ShareNoteHelper.formatByteSize(this.items[0].byteSize))
          .fontSize(12)
          .fontColor($r('app.color.design_text_secondary'))
      }
      .width('100%')

      Text(ShareNoteHelper.buildPreviewText(this.items[0].content))
        .fontSize(13)
        .lineHeight(20)
        .fontColor($r('app.color.design_text_primary'))
        .width('100%')
        .padding(12)
        .backgroundColor($r('app.color.design_surface_solid'))
        .borderRadius(12)
        .border({ width: 0.5, color: $r('app.color.design_stroke') })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      this.topBar()

      Divider().color($r('app.color.design_divider')).strokeWidth(0.5)

      if (this.loading) {
        Column({ space: 12 }) {
          LoadingProgress()
            .width(32)
            .height(32)
            .color($r('app.color.design_accent'))
          Text($r('app.string.share_detail_loading'))
            .fontSize(13)
            .fontColor($r('app.color.design_text_secondary'))
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 18 }) {
            if (this.savedMessage.length > 0) {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                  .fontSize(20)
                  .fontColor([$r('app.color.design_accent')])
                Text(this.items.length > 1
                  ? $r('app.string.share_detail_saved_multi', this.savedMessage)
                  : $r('app.string.share_detail_saved_single', this.savedMessage))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.design_text_primary'))
                  .layoutWeight(1)
              }
              .width('100%')
              .padding(12)
              .backgroundColor($r('app.color.design_accent_weak'))
              .borderRadius(12)
            }

            if (this.errorResource !== null) {
              Row({ space: 8 }) {
                SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
                  .fontSize(18)
                  .fontColor([$r('app.color.design_danger')])
                Text(this.errorResource)
                  .fontSize(13)
                  .fontColor($r('app.color.design_danger'))
                  .layoutWeight(1)
              }
              .width('100%')
              .padding(12)
              .backgroundColor($r('app.color.design_surface_solid'))
              .borderRadius(12)
              .border({ width: 0.5, color: $r('app.color.design_danger') })
            }

            if (this.hasTruncatedItem()) {
              Text($r('app.string.share_detail_truncated_warning'))
                .fontSize(12)
                .fontColor($r('app.color.design_danger'))
                .width('100%')
                .padding(10)
                .backgroundColor($r('app.color.design_surface_solid'))
                .borderRadius(10)
            }

            if (this.items.length === 1) {
              this.filenameSection()
            } else if (this.items.length > 1) {
              this.multiItemsSection()
            }

            if (this.vaults.length > 0) {
              this.vaultSection()
              this.folderSection()
            }

            if (this.items.length === 1) {
              this.previewSection()
            }
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 20 })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
        .align(Alignment.Top)
      }

      Divider().color($r('app.color.design_divider')).strokeWidth(0.5)

      Row({ space: 12 }) {
        Button($r('app.string.share_detail_cancel'))
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontColor($r('app.color.design_text_primary'))
          .backgroundColor($r('app.color.hm_input_bg'))
          .borderRadius(22)
          .enabled(!this.saving)
          .onClick((): void => {
            this.handleCancel();
          })

        Button(this.saving
          ? $r('app.string.share_detail_saving')
          : (this.items.length > 1
            ? $r('app.string.share_detail_save_multi', this.items.length)
            : $r('app.string.share_detail_save')))
          .layoutWeight(2)
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_on_accent'))
          .backgroundColor($r('app.color.design_accent'))
          .borderRadius(22)
          .enabled(!this.loading && !this.saving && this.savedMessage.length === 0 &&
            this.vaults.length > 0 && this.items.length > 0 && !this.isCustomFolderInvalid())
          .onClick((): void => {
            this.handleSave();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 26 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.design_bg'))
  }
}
