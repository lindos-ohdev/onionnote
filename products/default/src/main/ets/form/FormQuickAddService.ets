import { common } from '@kit.AbilityKit';
import { MdDocument, NoteRow, VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { MarkdownParser } from '@ohos/markdown';
import { IndexPipeline, NoteDao, VaultManager, VaultPath } from '@ohos/vault';
import { FormTaskHelper } from './FormTaskHelper';
import { FormRefreshService } from './FormRefreshService';
import { FormQuickTaskPrefs } from './FormQuickTaskPrefs';

const LOG: Logger = new Logger('FormQuickAdd');

/** 将桌面卡片新增的待办写入今日日记，重建索引并即时刷新所有桌面卡片。 */
export async function appendQuickTaskToToday(
  context: common.Context,
  vault: VaultInfo,
  dailyNoteFolder: string,
  dailyNoteMonthlySubdir: boolean,
  taskText: string
): Promise<boolean> {
  const clean: string = taskText.trim();
  if (clean.length === 0 || vault.id <= 0) {
    return false;
  }
  const now: Date = new Date();
  const pad = (v: number): string => v < 10 ? `0${v}` : `${v}`;
  const todayKey: string = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
  const manager: VaultManager = await VaultManager.create(context);
  const candidates: string[] = VaultPath.dailyNoteCandidates(todayKey, dailyNoteFolder, dailyNoteMonthlySubdir);
  let targetPath: string = candidates.length > 0 ? candidates[0] : VaultPath.dailyNotePath(todayKey, dailyNoteFolder, dailyNoteMonthlySubdir);
  let existing: string = '';
  for (const candidate of candidates) {
    const row: NoteRow | null = await NoteDao.findByPath(context, vault.id, candidate);
    if (row !== null) {
      targetPath = candidate;
      existing = await manager.readNote(vault, candidate);
      break;
    }
  }
  const taskTag: string = await FormQuickTaskPrefs.loadTag(context);
  const headingPath: string = await FormQuickTaskPrefs.loadHeading(context);
  const insertTop: boolean = await FormQuickTaskPrefs.loadInsertTop(context);
  const nextContent: string | null = FormTaskHelper.appendTaskToDailyNote(
    existing, clean, todayKey, taskTag, headingPath, insertTop
  );
  if (nextContent === null) {
    return false;
  }
  await manager.writeNote(vault, targetPath, nextContent);
  const refreshedRow: NoteRow | null = await manager.refreshNote(vault, targetPath);
  if (refreshedRow !== null) {
    const doc: MdDocument = MarkdownParser.parse(nextContent);
    await IndexPipeline.indexNote(context, refreshedRow, doc);
  }
  await FormRefreshService.refreshAllForms(context);
  LOG.info(`quick task appended: vaultId=${vault.id}, path=${targetPath}`);
  return true;
}
