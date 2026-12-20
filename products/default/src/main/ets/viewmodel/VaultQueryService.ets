import { common } from '@kit.AbilityKit';
import {
  BacklinkItem,
  CalendarDay,
  DataViewEntry,
  DataViewResult,
  DataViewTask,
  GraphData,
  GraphEdge,
  GraphNode,
  LinkRef,
  MdBlock,
  MdBlockType,
  MdDocument,
  MdFrontmatter,
  MdListItem,
  MdPropType,
  MdProperty,
  NoteRow,
  VaultInfo
} from '@ohos/domain';
import { DataViewQuery, MarkdownParser } from '@ohos/markdown';
import { BlockDao, LinkDao, NoteDao, PropDao, TagDao, VaultManager, VaultPath } from '@ohos/vault';

/**
 * 仓库只读聚合查询服务：Dataview 查询、月度日历与局部关系图谱。
 * 从 VaultViewModel 抽离以降低上帝 VM 职责耦合。
 */
export class VaultQueryService {
  /** 执行 Dataview 查询：TASK 任务聚合 / live TABLE/LIST 笔记条目（不管理缓存）。 */
  public static async runDataViewQuery(
    context: common.Context,
    manager: VaultManager,
    vault: VaultInfo,
    selectedPath: string,
    query: string
  ): Promise<DataViewResult> {
    const result: DataViewResult = new DataViewResult();
    const dvQuery: DataViewQuery = DataViewQuery.parse(query);
    if (dvQuery.isTaskQuery()) {
      const tasks: DataViewTask[] = [];
      const rows: NoteRow[] = await NoteDao.listByVault(context, vault.id);
      let tagFilterPaths: Set<string> | null = null;
      if (dvQuery.fromTag.length > 0) {
        const matchedPaths: string[] = await TagDao.notesByTag(context, vault.id, dvQuery.fromTag);
        if (matchedPaths.length > 0) {
          tagFilterPaths = new Set<string>(matchedPaths);
        }
      }
      for (const row of rows) {
        if (row.ext !== 'md' || (dvQuery.excludeCurrent && row.path === selectedPath)) {
          continue;
        }
        if (tagFilterPaths !== null && !tagFilterPaths.has(row.path)) {
          continue;
        }
        const content: string = await manager.readNote(vault, row.path);
        const parsed: MdDocument = MarkdownParser.parse(content);
        if (!dvQuery.matchesPageSourceTag(content, parsed.frontmatter.tags)) {
          continue;
        }
        VaultQueryService.collectTasks(parsed.blocks, dvQuery, row.path, tasks);
      }
      VaultQueryService.sortTasks(tasks, dvQuery);
      VaultQueryService.applyLimit(tasks, dvQuery);
      result.tasks = tasks;
      return result;
    }
    if (dvQuery.live && (dvQuery.isTableQuery() || dvQuery.isListQuery())) {
      result.entries = await VaultQueryService.collectEntries(context, manager, vault, selectedPath, dvQuery);
      return result;
    }
    return result;
  }

  /** 查询某月的日历数据（有日记标记 + 未完成任务角标，优先从 RDB 列表块索引统计）。 */
  public static async calendarMonth(
    context: common.Context | null,
    manager: VaultManager,
    vault: VaultInfo,
    year: number,
    month: number,
    resolveDailyPath: (dateStr: string) => string
  ): Promise<CalendarDay[]> {
    const days: CalendarDay[] = [];
    const now: Date = new Date();
    const todayKey: string = VaultQueryService.dateKey(now.getFullYear(), now.getMonth() + 1, now.getDate());
    const total: number = new Date(year, month, 0).getDate();
    const pathByDay: Map<string, string> = new Map<string, string>();
    const existingPaths: string[] = [];
    for (let day = 1; day <= total; day++) {
      const dateStr: string = VaultQueryService.dateKey(year, month, day);
      const resolved: string = resolveDailyPath(dateStr);
      if (resolved.length > 0) {
        pathByDay.set(dateStr, resolved);
        existingPaths.push(resolved);
      }
    }
    const listTextByPath: Map<string, string> = context !== null && existingPaths.length > 0 ?
      await BlockDao.listBlocksByPaths(context, vault.id, existingPaths) :
      new Map<string, string>();
    for (let day = 1; day <= total; day++) {
      const item: CalendarDay = new CalendarDay();
      item.day = day;
      item.date = VaultQueryService.dateKey(year, month, day);
      item.today = item.date === todayKey;
      const path: string = pathByDay.get(item.date) ?? '';
      if (path.length > 0) {
        item.hasNote = true;
        const indexedListText: string | undefined = listTextByPath.get(path);
        if (indexedListText !== undefined && indexedListText.length > 0) {
          item.openTasks = VaultQueryService.countOpenTasks(indexedListText);
        } else {
          const content: string = await manager.readNote(vault, path);
          item.openTasks = VaultQueryService.countOpenTasks(content);
        }
      }
      days.push(item);
    }
    return days;
  }

  /** 日期键（YYYY-MM-DD）。 */
  public static dateKey(year: number, month: number, day: number): string {
    const monthText: string = month < 10 ? `0${month}` : `${month}`;
    const dayText: string = day < 10 ? `0${day}` : `${day}`;
    return `${year}-${monthText}-${dayText}`;
  }

  /** 构建局部关系图谱：当前笔记及其 1~2 跳关联笔记。 */
  public static async localGraph(context: common.Context, vaultId: number, path: string): Promise<GraphData> {
    const graph: GraphData = new GraphData();
    if (path.length === 0) {
      return graph;
    }
    const depths: Map<string, number> = new Map<string, number>();
    const nodeMap: Map<string, GraphNode> = new Map<string, GraphNode>();
    const queue: string[] = [path];
    depths.set(path, 0);
    const root: GraphNode = new GraphNode();
    root.path = path;
    root.title = VaultQueryService.noteDisplayName(path);
    root.root = true;
    nodeMap.set(path, root);
    graph.nodes.push(root);

    const maxDepth: number = 2;
    while (queue.length > 0) {
      const current: string | undefined = queue.shift();
      if (current === undefined) {
        break;
      }
      const depth: number = depths.get(current) ?? 0;
      if (depth >= maxDepth) {
        continue;
      }
      const note: NoteRow | null = await NoteDao.findByPath(context, vaultId, current);
      if (note === null) {
        continue;
      }
      const outgoing: LinkRef[] = await LinkDao.outgoing(context, note.id);
      for (const link of outgoing) {
        if (link.targetPath.length === 0) {
          continue;
        }
        VaultQueryService.addGraphNode(graph, nodeMap, depths, queue, current, link.targetPath, depth + 1);
      }
      const backlinks: BacklinkItem[] = await LinkDao.backlinks(context, vaultId, current);
      for (const item of backlinks) {
        VaultQueryService.addGraphNode(graph, nodeMap, depths, queue, item.sourcePath, current, depth + 1);
      }
    }
    return graph;
  }

  /** 聚合 live TABLE/LIST 查询的笔记条目（按路径升序）。 */
  private static async collectEntries(
    context: common.Context,
    manager: VaultManager,
    vault: VaultInfo,
    selectedPath: string,
    query: DataViewQuery
  ): Promise<DataViewEntry[]> {
    const entries: DataViewEntry[] = [];
    const rows: NoteRow[] = await NoteDao.listByVault(context, vault.id);
    const tagMap: Map<number, string[]> = await TagDao.tagsByVault(context, vault.id);
    const propMap: Map<number, MdProperty[]> = await PropDao.propsByVault(context, vault.id);
    const useRdbOnly: boolean = query.containsText.length === 0 && (tagMap.size > 0 || propMap.size > 0);
    for (const row of rows) {
      if (row.ext !== 'md') {
        continue;
      }
      if (query.excludeCurrent && row.path === selectedPath) {
        continue;
      }
      if (query.fromFolder.length > 0 &&
        !(row.path === query.fromFolder || row.path.startsWith(`${query.fromFolder}/`))) {
        continue;
      }
      if (useRdbOnly && (tagMap.has(row.id) || propMap.has(row.id) ||
        (query.fromTag.length === 0 && query.requiredTags.length === 0))) {
        const noteTags: string[] = tagMap.get(row.id) ?? [];
        if (query.fromTag.length > 0 && !VaultQueryService.tagListMatches(noteTags, query.fromTag)) {
          continue;
        }
        let allTagsMatched: boolean = true;
        for (const reqTag of query.requiredTags) {
          if (!VaultQueryService.tagListMatches(noteTags, reqTag)) {
            allTagsMatched = false;
            break;
          }
        }
        if (!allTagsMatched) {
          continue;
        }
        const fm: MdFrontmatter = new MdFrontmatter();
        fm.tags = noteTags;
        fm.properties = propMap.get(row.id) ?? [];
        const entry: DataViewEntry = new DataViewEntry();
        entry.path = row.path;
        entry.fileName = VaultQueryService.noteDisplayName(row.path);
        entry.cells = VaultQueryService.extractEntryCells(query, fm, entry.fileName);
        entries.push(entry);
        continue;
      }
      const content: string = await manager.readNote(vault, row.path);
      const parsed: MdDocument = MarkdownParser.parse(content);
      if (!query.matchesPage(content, parsed.frontmatter.tags, row.path, selectedPath)) {
        continue;
      }
      const entry: DataViewEntry = new DataViewEntry();
      entry.path = row.path;
      entry.fileName = VaultQueryService.noteDisplayName(row.path);
      entry.cells = VaultQueryService.extractEntryCells(query, parsed.frontmatter, entry.fileName);
      entries.push(entry);
    }
    entries.sort((a: DataViewEntry, b: DataViewEntry): number => a.path.localeCompare(b.path));
    VaultQueryService.sortEntries(entries, query);
    VaultQueryService.applyEntryLimit(entries, query);
    return entries;
  }

  private static tagListMatches(tags: string[], tag: string): boolean {
    const wanted: string = tag.toLowerCase();
    for (const candidate of tags) {
      const normalized: string = candidate.toLowerCase();
      if (normalized === wanted || normalized.startsWith(`${wanted}/`)) {
        return true;
      }
    }
    return false;
  }

  private static applyLimit(tasks: DataViewTask[], query: DataViewQuery): void {
    if (query.limit <= 0 || tasks.length <= query.limit) {
      return;
    }
    tasks.length = query.limit;
  }

  private static applyEntryLimit(entries: DataViewEntry[], query: DataViewQuery): void {
    if (query.limit <= 0 || entries.length <= query.limit) {
      return;
    }
    entries.length = query.limit;
  }

  private static extractEntryCells(query: DataViewQuery, frontmatter: MdFrontmatter, fileName: string): string[] {
    const keys: string[] = query.isListQuery() ? [query.listProp] : query.tableProps;
    const cells: string[] = [];
    for (const key of keys) {
      if (key.length === 0) {
        continue;
      }
      if (key === 'file' || key === 'File') {
        cells.push(`[[${fileName}]]`);
        continue;
      }
      cells.push(VaultQueryService.frontmatterValue(frontmatter, key));
    }
    return cells;
  }

  private static frontmatterValue(frontmatter: MdFrontmatter, key: string): string {
    for (const property of frontmatter.properties) {
      if (property.key === key) {
        if (property.type === MdPropType.LIST) {
          return property.listValue.join(', ');
        }
        return property.value;
      }
    }
    return '';
  }

  private static collectTasks(blocks: MdBlock[], query: DataViewQuery, path: string, out: DataViewTask[]): void {
    for (const block of blocks) {
      if (block.type === MdBlockType.LIST) {
        VaultQueryService.collectTaskItems(block.items, query, path, out);
      }
    }
  }

  private static collectTaskItems(items: MdListItem[], query: DataViewQuery, path: string, out: DataViewTask[]): void {
    for (const item of items) {
      if (item.isTask && query.matchesItem(item)) {
        const task: DataViewTask = new DataViewTask();
        task.path = path;
        task.fileName = VaultQueryService.noteDisplayName(path);
        task.item = item;
        out.push(task);
      }
      VaultQueryService.collectTaskItems(item.children, query, path, out);
    }
  }

  private static sortTasks(tasks: DataViewTask[], query: DataViewQuery): void {
    if (query.sortField.length === 0) {
      return;
    }
    tasks.sort((a: DataViewTask, b: DataViewTask): number => {
      const left: string = VaultQueryService.taskFieldValue(a, query.sortField);
      const right: string = VaultQueryService.taskFieldValue(b, query.sortField);
      const result: number = left < right ? -1 : (left > right ? 1 : 0);
      return query.sortDesc ? -result : result;
    });
  }

  private static taskFieldValue(task: DataViewTask, field: string): string {
    const key: string = field.toLowerCase();
    if (key === 'due' || key === 'duedate') {
      return task.item.dueDate;
    }
    if (key === 'start' || key === 'startdate') {
      return task.item.startDate;
    }
    if (key === 'scheduled' || key === 'scheduleddate') {
      return task.item.scheduledDate;
    }
    if (key === 'priority') {
      return task.item.priority;
    }
    if (key === 'file' || key === 'file.name' || key === 'filename') {
      return task.fileName;
    }
    if (key === 'path') {
      return task.path;
    }
    return task.item.rawLine;
  }

  private static sortEntries(entries: DataViewEntry[], query: DataViewQuery): void {
    if (query.sortField.length === 0) {
      return;
    }
    entries.sort((a: DataViewEntry, b: DataViewEntry): number => {
      const left: string = VaultQueryService.entryFieldValue(a, query, query.sortField);
      const right: string = VaultQueryService.entryFieldValue(b, query, query.sortField);
      const result: number = left < right ? -1 : (left > right ? 1 : 0);
      return query.sortDesc ? -result : result;
    });
  }

  private static entryFieldValue(entry: DataViewEntry, query: DataViewQuery, field: string): string {
    const key: string = field.toLowerCase();
    if (key === 'file' || key === 'file.name' || key === 'filename') {
      return entry.fileName;
    }
    if (key === 'path') {
      return entry.path;
    }
    for (let index = 0; index < query.tableProps.length; index++) {
      if (query.tableProps[index].toLowerCase() === key) {
        return index < entry.cells.length ? entry.cells[index] : '';
      }
    }
    return '';
  }

  private static countOpenTasks(content: string): number {
    let count: number = 0;
    const lines: string[] = content.split('\n');
    for (const line of lines) {
      if (/^\s*[-*+]\s+\[ \]\s/.test(line)) {
        count++;
      }
    }
    return count;
  }

  private static addGraphNode(
    graph: GraphData,
    nodeMap: Map<string, GraphNode>,
    depths: Map<string, number>,
    queue: string[],
    from: string,
    to: string,
    depth: number
  ): void {
    const edge: GraphEdge = new GraphEdge();
    edge.from = from;
    edge.to = to;
    graph.edges.push(edge);
    if (!nodeMap.has(to)) {
      const node: GraphNode = new GraphNode();
      node.path = to;
      node.title = VaultQueryService.noteDisplayName(to);
      node.depth = depth;
      nodeMap.set(to, node);
      graph.nodes.push(node);
    }
    if (!depths.has(to) && depth < 3) {
      depths.set(to, depth);
      queue.push(to);
    }
  }

  private static noteDisplayName(path: string): string {
    const name: string = VaultPath.basename(path);
    return name.endsWith('.md') ? name.substring(0, name.length - 3) : name;
  }
}
