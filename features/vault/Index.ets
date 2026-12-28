export { DbHelper } from './src/main/ets/db/DbHelper';
export { VaultDao } from './src/main/ets/db/VaultDao';
export { NoteDao } from './src/main/ets/db/NoteDao';
export { BlockDao, FormTaskItem } from './src/main/ets/db/BlockDao';
export { LinkDao } from './src/main/ets/db/LinkDao';
export { TagDao } from './src/main/ets/db/TagDao';
export { PropDao } from './src/main/ets/db/PropDao';
export { SearchDao } from './src/main/ets/db/SearchDao';
export { SyncStateDao, SyncBaseline, SyncBaselineRow } from './src/main/ets/db/SyncStateDao';

export { VaultManager, FileStatInfo, VaultBackupInfo, TrashFolderResult, TrashMoveRecord, ExternalTextReadResult } from './src/main/ets/manager/VaultManager';
export { BookmarkStorage } from './src/main/ets/manager/BookmarkStorage';
export { VaultPath } from './src/main/ets/manager/VaultPath';
export { RepoFs, SandboxRepoFs, UriRepoFs, RepoFsFactory, RepoLocationType, FsMeta, RepoUri }
  from './src/main/ets/manager/RepoFs';
export { VaultTreeScanner, VaultTreeSnapshot, ScannedEntry }
  from './src/main/ets/manager/VaultTreeScanner';
export { ZipTransfer } from './src/main/ets/manager/ZipTransfer';
export { NoteResolver } from './src/main/ets/manager/NoteResolver';
export { LinkRewriter } from './src/main/ets/manager/LinkRewriter';
export { AttachmentResolver } from './src/main/ets/manager/AttachmentResolver';
export { TemplateEngine, TemplatePreset, TemplateRenderResult } from './src/main/ets/manager/TemplateEngine';
export { TemplateSettings, TemplateStorage } from './src/main/ets/manager/TemplateStorage';
export { FileHistory, HistorySnapshot, DiffLine } from './src/main/ets/manager/FileHistory';
export { FuzzyMatcher } from './src/main/ets/manager/FuzzyMatcher';
export { ExtensionBridge, ShareNotifyPayload, VaultNewNoteLocation } from './src/main/ets/manager/ExtensionBridge';

export { IndexPipeline } from './src/main/ets/indexer/IndexPipeline';
export { Tokenizer } from './src/main/ets/indexer/Tokenizer';
