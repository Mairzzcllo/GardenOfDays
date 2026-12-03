import { ArchiveRow } from './pure/archiveModel';

const EMPTY_ROW: ArchiveRow = {
  dateKey: '',
  dayLabel: '',
  flowerId: '',
  flowerName: '',
  colorId: '',
  colorName: '',
  meaning: '',
  modeLabel: '',
  status: 'growing',
  statusLabel: '',
  note: '',
  late: false
};

/** 月度流水 List 的 IDataSource：搜索/切月整体替换。 */
export class ArchiveDataSource implements IDataSource {
  private rows: ArchiveRow[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): ArchiveRow {
    const row: ArchiveRow | undefined = this.rows[index];
    return row === undefined ? EMPTY_ROW : row;
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index: number = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  setRows(rows: ArchiveRow[]): void {
    this.rows = rows;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }
}
