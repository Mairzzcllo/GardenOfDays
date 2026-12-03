import { ReviewRow } from './pure/reviewModel';

const EMPTY_ROW: ReviewRow = {
  scope: '',
  kind: 'month',
  label: '',
  title: '',
  dateText: ''
};

/** 已生成回顾列表的 IDataSource；条目上限 24，整体替换即可。 */
export class ReviewDataSource implements IDataSource {
  private rows: ReviewRow[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): ReviewRow {
    const row: ReviewRow | undefined = this.rows[index];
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

  setRows(rows: ReviewRow[]): void {
    this.rows = rows;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }
}
