import { ComponentContent, PromptAction, UIContext } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';
import { VaultViewModel } from '../../viewmodel/VaultViewModel';
import { PublicVaultCreator, VaultLocationKind } from '../../viewmodel/PublicVaultCreator';
import { noteTitleFromPath } from './NoteActionHelper';

const LOG: Logger = new Logger('DialogHost');

/** 对话框场景类型。 */
export class DesignDialogKind {
  static readonly NONE: string = '';
  static readonly CREATE_VAULT: string = 'create_vault';
  static readonly RENAME: string = 'rename';
  static readonly NEW_FOLDER: string = 'new_folder';
  static readonly MOVE: string = 'move';
}

/** 新建仓库请求：名称 + 可选 WebDAV 同步配置（由 @Entry 落库并触发首次同步）。 */
export class CreateVaultRequest {
  name: string;
  withSync: boolean;
  serverUrl: string;
  username: string;
  password: string;
  remoteRoot: string;
  skipCertVerify: boolean;
  location: number;
  useExisting: boolean;

  constructor(name: string, withSync: boolean, serverUrl: string, username: string,
    password: string, remoteRoot: string, skipCertVerify: boolean = false, location: number = 0,
    useExisting: boolean = false) {
    this.name = name;
    this.withSync = withSync;
    this.serverUrl = serverUrl;
    this.username = username;
    this.password = password;
    this.remoteRoot = remoteRoot;
    this.skipCertVerify = skipCertVerify;
    this.location = location;
    this.useExisting = useExisting;
  }
}

/**
 * Material 3 对话框参数载荷（供 promptAction.openCustomDialog + ComponentContent 使用）。
 */
export class DialogHostParams {
  kind: string = DesignDialogKind.RENAME;
  targetPath: string = '';
  /** 批量移动：非空时优先于 targetPath，逐个移动到选定目录。 */
  targetPaths: string[] = [];
  vm: VaultViewModel = new VaultViewModel();
  initialWithSync: boolean = false;
  initialSyncUrl: string = '';
  initialSyncUser: string = '';
  initialSyncPass: string = '';
  initialSyncRoot: string = '';
  initialSkipCert: boolean = false;
  onClose: () => void = (): void => {};
  onNoteMutated: () => void = (): void => {};
  onCreateVault: (request: CreateVaultRequest) => void = (_request: CreateVaultRequest): void => {};
}

@Builder
function buildDialogHostCard(params: DialogHostParams) {
  DialogHost({
    kind: params.kind,
    targetPath: params.targetPath,
    targetPaths: params.targetPaths,
    vm: params.vm,
    initialWithSync: params.initialWithSync,
    initialSyncUrl: params.initialSyncUrl,
    initialSyncUser: params.initialSyncUser,
    initialSyncPass: params.initialSyncPass,
    initialSyncRoot: params.initialSyncRoot,
    initialSkipCert: params.initialSkipCert,
    onClose: params.onClose,
    onNoteMutated: params.onNoteMutated,
    onCreateVault: params.onCreateVault
  })
}

/**
 * 系统自定义弹窗句柄（封装 openCustomDialog / closeCustomDialog 与节点生命周期销毁）。
 * 支持蒙层点击关闭、系统返回键 / Esc 关闭与软键盘自动避让。
 */
export class DesignDialogHandle {
  private contentNode: ComponentContent<DialogHostParams> | null = null;
  private uiContext: UIContext | null = null;

  public isOpen(): boolean {
    return this.contentNode !== null;
  }

  public open(uiContext: UIContext, params: DialogHostParams, onClosed?: () => void): void {
    this.close();
    const origClose: () => void = params.onClose;
    params.onClose = (): void => {
      this.close();
      origClose();
    };
    const node: ComponentContent<DialogHostParams> =
      new ComponentContent<DialogHostParams>(uiContext, wrapBuilder(buildDialogHostCard), params);
    this.contentNode = node;
    this.uiContext = uiContext;
    uiContext.getPromptAction().openCustomDialog(node, {
      alignment: DialogAlignment.Center,
      maskColor: $r('app.color.design_dim'),
      autoCancel: true,
      onDidDisappear: (): void => {
        if (this.contentNode === node) {
          this.contentNode = null;
        }
        try {
          node.dispose();
        } catch (_err) {
        }
        if (onClosed !== undefined) {
          onClosed();
        }
      }
    }).catch((error: BusinessError): void => {
      LOG.error(`openCustomDialog failed, code=${error.code}, message=${error.message}`);
      if (this.contentNode === node) {
        this.contentNode = null;
      }
      try {
        node.dispose();
      } catch (_err) {
      }
      if (onClosed !== undefined) {
        onClosed();
      }
    });
  }

  public close(): void {
    const node: ComponentContent<DialogHostParams> | null = this.contentNode;
    const ui: UIContext | null = this.uiContext;
    if (node === null || ui === null) {
      return;
    }
    this.contentNode = null;
    ui.getPromptAction().closeCustomDialog(node).catch((error: BusinessError): void => {
      LOG.warn(`closeCustomDialog skipped/failed, code=${error.code}, message=${error.message}`);
    });
  }
}

/**
 * Material 3 对话框卡片（由 openCustomDialog 系统弹窗托管蒙层、键盘避让与返回关闭）。
 *
 * 场景：新建仓库（含 WebDAV 4 字段开关）/ 重命名 / 新建文件夹 / 移动目录选择。
 */
@ComponentV2
export struct DialogHost {
  @Param kind: string = DesignDialogKind.RENAME;
  /** 指定要重命名/移动的笔记路径；为空时回退到当前已选笔记 vm.selectedPath。 */
  @Param targetPath: string = '';
  /** 批量移动：非空时优先于 targetPath，逐个移动到选定目录。 */
  @Param targetPaths: string[] = [];
  @Param vm: VaultViewModel = new VaultViewModel();
  /** 新建仓库预填参数（默认折叠 WebDAV，仅当从同步恢复入口进入时自动展开并预填）。 */
  @Param initialWithSync: boolean = false;
  @Param initialSyncUrl: string = '';
  @Param initialSyncUser: string = '';
  @Param initialSyncPass: string = '';
  @Param initialSyncRoot: string = '';
  @Param initialSkipCert: boolean = false;
  @Event onClose: () => void = (): void => {};
  @Event onNoteMutated: () => void = (): void => {};
  @Event onCreateVault: (request: CreateVaultRequest) => void =
    (_request: CreateVaultRequest): void => {};

  /** 输入框文本（重命名 / 新建文件夹 / 新建仓库名共用）。 */
  @Local inputText: string = '';
  /** 新建仓库：是否同时配置 WebDAV 同步。 */
  @Local createWithSync: boolean = false;
  @Local vaultLocation: number = VaultLocationKind.SANDBOX;
  @Local useExistingVault: boolean = false;
  /** 新建仓库：WebDAV 四字段。 */
  @Local syncUrl: string = '';
  @Local syncUser: string = '';
  @Local syncPass: string = '';
  @Local syncRoot: string = '';
  /** 新建仓库：是否跳过 WebDAV HTTPS 证书校验。 */
  @Local skipCertVerify: boolean = false;
  /** 移动场景：目标目录列表。 */
  @Local moveDirs: string[] = [];

  aboutToAppear(): void {
    if (this.kind === DesignDialogKind.RENAME) {
      const target: string = this.effectiveTargetPath();
      this.inputText = target.length > 0 ? noteTitleFromPath(target) : '';
      return;
    }
    if (this.kind === DesignDialogKind.NEW_FOLDER) {
      this.inputText = this.vm.pendingFolderPrefix;
      this.vm.pendingFolderPrefix = '';
      return;
    }
    if (this.kind === DesignDialogKind.CREATE_VAULT) {
      this.inputText = this.vm.vaults.length === 0 ?
        (this.initialWithSync ? '我的笔记' : '示例仓库') : '';
      this.createWithSync = this.initialWithSync;
      this.syncUrl = this.initialSyncUrl;
      this.syncUser = this.initialSyncUser;
      this.syncPass = this.initialSyncPass;
      this.syncRoot = this.initialSyncRoot;
      this.skipCertVerify = this.initialSkipCert;
      return;
    }
    if (this.kind === DesignDialogKind.MOVE) {
      this.moveDirs = this.vm.listDirs();
    }
  }

  build() {
      Column() {
        Text(this.dialogTitle())
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_primary'))
          .width('100%')
          .margin({ bottom: 12 })

        if (this.kind === DesignDialogKind.CREATE_VAULT) {
          this.createVaultContent()
        } else if (this.kind === DesignDialogKind.MOVE) {
          this.moveContent()
        } else {
          this.inputContent()
        }

        Row() {
          Button($r('app.string.dialog_cancel'))
            .type(ButtonType.Capsule)
            .height(40)
            .fontSize(16)
            .backgroundColor($r('app.color.design_elevated'))
            .fontColor($r('app.color.design_text_primary'))
            .layoutWeight(1)
            .margin({ right: 12 })
            .onClick(() => {
              this.onClose();
            })
          if (this.kind !== DesignDialogKind.MOVE) {
            Button(this.kind === DesignDialogKind.RENAME ?
              $r('app.string.dialog_confirm') : $r('app.string.dialog_create'))
              .type(ButtonType.Capsule)
              .height(40)
              .fontSize(16)
              .backgroundColor($r('app.color.design_accent'))
              .fontColor($r('app.color.design_on_accent'))
              .layoutWeight(1)
              .onClick(() => {
                this.confirm();
              })
          }
        }
        .width('100%')
        .margin({ top: 16 })
      }
      .width('86%')
      .constraintSize({ maxWidth: 460 })
      .padding(24)
      .borderRadius(28)
      .backgroundColor($r('app.color.design_surface_solid'))
      .border({ width: 1, color: $r('app.color.design_stroke') })
      .shadow({ radius: 32, color: $r('app.color.design_shadow'), offsetY: 10 })
  }

  // ==================== 场景内容 ====================

  /** 重命名 / 新建文件夹：单输入框。 */
  @Builder
  inputContent() {
    TextInput({
      placeholder: this.kind === DesignDialogKind.RENAME ?
        $r('app.string.dialog_rename_hint') : $r('app.string.dialog_folder_hint'),
      text: this.inputText
    })
      .width('100%')
      .height(44)
      .fontSize(15)
      .padding({ left: 14, right: 14 })
      .borderRadius(12)
      .backgroundColor($r('app.color.design_elevated'))
      .border({ width: 1, color: $r('app.color.design_stroke') })
      .placeholderColor($r('app.color.design_text_secondary'))
      .fontColor($r('app.color.design_text_primary'))
      .caretColor($r('app.color.design_accent'))
      .onChange((value: string) => {
        this.inputText = value;
      })
  }

  /** 存储位置选项胶囊（仅支持公共目录能力的设备展示）。 */
  @Builder
  locationChip(label: ResourceStr, kind: number) {
    Text(label)
      .fontSize(13)
      .fontColor(this.vaultLocation === kind
        ? $r('app.color.design_on_accent') : $r('app.color.design_text_primary'))
      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
      .borderRadius(16)
      .backgroundColor(this.vaultLocation === kind
        ? $r('app.color.design_accent') : $r('app.color.design_elevated'))
      .onClick(() => {
        this.vaultLocation = kind;
      })
  }

  /** 新建仓库：命名 + WebDAV 同步开关与四字段。 */
  @Builder
  createVaultContent() {
    Scroll() {
      Column() {
        if (PublicVaultCreator.isSupported() || PublicVaultCreator.isCustomSupported()) {
          Text($r('app.string.vault_location_label'))
            .fontSize(13)
            .fontColor($r('app.color.design_text_secondary'))
            .width('100%')
            .margin({ bottom: 6 })
          Row({ space: 8 }) {
            this.locationChip($r('app.string.vault_location_sandbox'), VaultLocationKind.SANDBOX)
            if (PublicVaultCreator.isSupported()) {
              this.locationChip($r('app.string.vault_location_documents'), VaultLocationKind.DOCUMENTS)
            }
            if (PublicVaultCreator.isCustomSupported()) {
              this.locationChip($r('app.string.vault_location_custom'), VaultLocationKind.CUSTOM)
            }
          }
          .width('100%')
          .margin({ bottom: 6 })
          Text($r('app.string.vault_location_desc'))
            .fontSize(11)
            .fontColor($r('app.color.design_text_secondary'))
            .width('100%')
            .margin({ bottom: 8 })
          if (this.vaultLocation === VaultLocationKind.DOCUMENTS) {
            Row({ space: 8 }) {
              Column() {
                Text($r('app.string.vault_use_existing'))
                  .fontSize(13)
                  .fontColor($r('app.color.design_text_primary'))
                Text($r('app.string.vault_use_existing_desc'))
                  .fontSize(11)
                  .fontColor($r('app.color.design_text_secondary'))
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Toggle({ type: ToggleType.Switch, isOn: this.useExistingVault })
                .selectedColor($r('app.color.design_accent'))
                .onChange((isOn: boolean) => {
                  this.useExistingVault = isOn;
                })
            }
            .width('100%')
            .margin({ bottom: 6 })
          }
          if (this.vaultLocation !== VaultLocationKind.SANDBOX) {
            Text($r('app.string.vault_cloud_warning'))
              .fontSize(11)
              .fontColor($r('app.color.design_text_secondary'))
              .width('100%')
              .margin({ bottom: 12 })
          }
        }
        TextInput({
          placeholder: $r('app.string.dialog_vault_name'),
          text: this.inputText
        })
          .width('100%')
          .height(44)
          .fontSize(16)
          .padding({ left: 14, right: 14 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_elevated'))
          .border({ width: 1, color: $r('app.color.design_stroke') })
          .placeholderColor($r('app.color.design_text_secondary'))
          .fontColor($r('app.color.design_text_primary'))
          .caretColor($r('app.color.design_accent'))
          .onChange((value: string) => {
            this.inputText = value;
          })
          .margin({ bottom: 12 })

        Row() {
          Column() {
            Text($r('app.string.dialog_create_with_sync'))
              .fontSize(14)
              .fontColor($r('app.color.design_text_primary'))
            Text($r('app.string.dialog_create_with_sync_desc'))
              .fontSize(12)
              .fontColor($r('app.color.design_text_secondary'))
              .margin({ top: 2 })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.createWithSync })
            .selectedColor($r('app.color.design_accent'))
            .onChange((isOn: boolean) => {
              this.createWithSync = isOn;
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ bottom: 4 })

        if (this.createWithSync) {
          this.fieldLabel($r('app.string.sync_server'))
          this.fieldInput($r('app.string.sync_server_placeholder'), this.syncUrl, InputType.Normal,
            (value: string): void => {
              this.syncUrl = value;
            })
          this.fieldLabel($r('app.string.sync_username'))
          this.fieldInput($r('app.string.sync_username_placeholder'), this.syncUser, InputType.Normal,
            (value: string): void => {
              this.syncUser = value;
            })
          this.fieldLabel($r('app.string.sync_password'))
          this.fieldInput($r('app.string.sync_password_placeholder'), this.syncPass, InputType.Password,
            (value: string): void => {
              this.syncPass = value;
            })
          this.fieldLabel($r('app.string.sync_root'))
          this.fieldInput($r('app.string.sync_root_placeholder'), this.syncRoot, InputType.Normal,
            (value: string): void => {
              this.syncRoot = value;
            })
          Row() {
            Column() {
              Text($r('app.string.sync_skip_cert'))
                .fontSize(14)
                .fontColor($r('app.color.design_text_primary'))
              Text(this.skipCertVerify ? $r('app.string.sync_skip_cert_warning') :
                $r('app.string.sync_skip_cert_desc'))
                .fontSize(12)
                .fontColor(this.skipCertVerify ? $r('app.color.design_danger') :
                  $r('app.color.design_text_secondary'))
                .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.skipCertVerify })
              .selectedColor($r('app.color.design_danger'))
              .onChange((isOn: boolean) => {
                this.skipCertVerify = isOn;
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .margin({ top: 10, bottom: 2 })
          Text($r('app.string.dialog_create_with_sync_safe_hint'))
            .fontSize(11)
            .fontColor($r('app.color.design_text_secondary'))
            .lineHeight(16)
            .width('100%')
            .margin({ top: 8 })
        }
      }
      .width('100%')
    }
    .width('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    // openCustomDialog 自带 KeyboardAvoidMode.DEFAULT 键盘抬升避让；
    // 内容区仅保留固定高度预算 + 滚动，长表单/长目录列表在卡片内滚动。
    .constraintSize({ maxHeight: 260 })
    .flexShrink(1)
  }

  /** 新建仓库：字段标签。 */
  @Builder
  fieldLabel(label: ResourceStr) {
    Text(label)
      .fontSize(12)
      .fontColor($r('app.color.design_text_secondary'))
      .width('100%')
      .margin({ top: 8, bottom: 6 })
  }

  /** 新建仓库：字段输入框。 */
  @Builder
  fieldInput(placeholder: ResourceStr, value: string, inputType: InputType,
    onChange: (value: string) => void) {
    TextInput({
      placeholder: placeholder,
      text: value
    })
      .type(inputType)
      .width('100%')
      .height(42)
      .fontSize(15)
      .padding({ left: 12, right: 12 })
      .borderRadius(10)
      .backgroundColor($r('app.color.design_elevated'))
      .border({ width: 1, color: $r('app.color.design_stroke') })
      .placeholderColor($r('app.color.design_text_secondary'))
      .fontColor($r('app.color.design_text_primary'))
      .caretColor($r('app.color.design_accent'))
      .onChange((value: string) => {
        onChange(value);
      })
  }

  /** 移动场景：目标目录列表（根目录 + 各目录）。 */
  @Builder
  moveContent() {
    Scroll() {
      Column() {
        this.moveTargetRow($r('app.string.dialog_move_root'), '')
        ForEach(this.moveDirs, (dir: string, index: number) => {
          this.moveTargetRow(dir, dir)
        }, (dir: string, index: number): string => `move_${index}_${dir}`)
      }
      .width('100%')
    }
    .width('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .constraintSize({ maxHeight: 260 })
    .flexShrink(1)
  }

  /** 移动场景：目标目录条目。 */
  @Builder
  moveTargetRow(label: ResourceStr, dir: string) {
    Row() {
      SymbolGlyph($r('sys.symbol.folder'))
        .fontSize(16)
        .fontColor([$r('app.color.design_text_secondary')])
        .width(20)
        .height(20)
      Text(label)
        .fontSize(15)
        .fontColor($r('app.color.design_text_primary'))
        .layoutWeight(1)
    }
    .width('100%')
    .height(40)
    .padding({ left: 6, right: 6 })
    .borderRadius(10)
    .onClick(() => {
      this.confirmMoveTo(dir);
    })
  }

  // ==================== 确认逻辑 ====================

  /** 对话框标题。 */
  private dialogTitle(): ResourceStr {
    if (this.kind === DesignDialogKind.CREATE_VAULT) {
      return $r('app.string.action_create_vault');
    }
    if (this.kind === DesignDialogKind.RENAME) {
      return $r('app.string.dialog_rename_title');
    }
    if (this.kind === DesignDialogKind.NEW_FOLDER) {
      return $r('app.string.dialog_folder_title');
    }
    return $r('app.string.dialog_move_title');
  }

  /** 确认：按场景分发。 */
  private confirm(): void {
    if (this.kind === DesignDialogKind.CREATE_VAULT) {
      this.confirmCreateVault();
      return;
    }
    if (this.kind === DesignDialogKind.RENAME) {
      this.confirmRename();
      return;
    }
    if (this.kind === DesignDialogKind.NEW_FOLDER) {
      this.confirmCreateFolder();
    }
  }

  /** 确认新建仓库：上抛 @Entry 落库（含 WebDAV 配置与首次同步）。 */
  private confirmCreateVault(): void {
    const name: string = this.inputText.trim();
    this.onClose();
    if (name.length === 0) {
      return;
    }
    this.onCreateVault(new CreateVaultRequest(name, this.createWithSync,
      this.syncUrl.trim(), this.syncUser.trim(), this.syncPass, this.syncRoot.trim(),
      this.skipCertVerify, this.vaultLocation, this.useExistingVault));
  }

  private effectiveTargetPath(): string {
    return this.targetPath.length > 0 ? this.targetPath : this.vm.selectedPath;
  }

  /** 确认重命名：重命名会同步重写指向旧名的双链。 */
  private confirmRename(): void {
    const target: string = this.inputText.trim();
    const path: string = this.effectiveTargetPath();
    // E3：onClose 后本组件可能已卸载，异步回调里的 toast 必须用关闭前捕获的 PromptAction。
    const prompt: PromptAction = this.getUIContext().getPromptAction();
    this.onClose();
    if (target.length === 0 || path.length === 0) {
      return;
    }
    this.vm.renameNote(path, target).then((ok: boolean): void => {
      if (!ok) {
        prompt.showToast({ message: $r('app.string.msg_rename_failed') });
        return;
      }
      prompt.showToast({ message: $r('app.string.msg_rename_done') });
      this.onNoteMutated();
    });
  }

  /** 确认新建文件夹。 */
  private confirmCreateFolder(): void {
    const name: string = this.inputText.trim();
    // E3：同 confirmRename，关闭后异步 toast 用关闭前捕获的 PromptAction。
    const prompt: PromptAction = this.getUIContext().getPromptAction();
    this.onClose();
    if (name.length === 0) {
      return;
    }
    this.vm.createFolder(name).then((ok: boolean): void => {
      if (!ok) {
        prompt.showToast({ message: $r('app.string.msg_folder_failed') });
        return;
      }
      prompt.showToast({ message: $r('app.string.msg_folder_done') });
    });
  }

  /** 确认移动到目标目录。 */
  private confirmMoveTo(dir: string): void {
    // E3：onClose 后本组件可能已卸载，异步回调里的 toast 必须用关闭前捕获的 PromptAction。
    const prompt: PromptAction = this.getUIContext().getPromptAction();
    const batch: string[] = this.targetPaths.length > 0 ? this.targetPaths.slice() : [];
    const single: string = this.effectiveTargetPath();
    this.onClose();
    if (batch.length > 0) {
      this.moveMany(batch, dir, prompt).catch((): void => {});
      return;
    }
    if (single.length === 0) {
      return;
    }
    this.vm.moveNote(single, dir).then((ok: boolean): void => {
      if (!ok) {
        prompt.showToast({ message: $r('app.string.msg_move_failed') });
        return;
      }
      prompt.showToast({ message: $r('app.string.msg_move_done') });
      this.onNoteMutated();
    });
  }

  /** 批量移动：逐条移动，任意失败提示失败，全部完成后统一回调刷新。 */
  private async moveMany(paths: string[], dir: string, prompt: PromptAction): Promise<void> {
    let failed: number = 0;
    let done: number = 0;
    for (const path of paths) {
      const ok: boolean = await this.vm.moveNote(path, dir);
      if (ok) {
        done++;
      } else {
        failed++;
      }
    }
    prompt.showToast({ message: failed > 0 ? $r('app.string.msg_move_failed') : $r('app.string.msg_move_done') });
    if (done > 0) {
      this.onNoteMutated();
    }
  }
}
