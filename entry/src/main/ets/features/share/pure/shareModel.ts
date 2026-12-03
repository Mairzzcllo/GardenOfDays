// F8 纯 TS：月度分享长图的数据装配。不得 import @kit.*。
import { DayRecord } from '../../../data/Dto';
import { daysInMonthOf, monthOf } from '../../../domain/monthKey';
import { ArchiveRow, archiveStats, buildArchiveRow } from '../../archive/pure/archiveModel';

export interface ShareDay {
  day: number;
  hasRecord: boolean;
  colorId: string;
  flowerName: string;
  colorName: string;
  status: string;
  note: string;
}

export interface ShareMonth {
  month: string;
  label: string;
  days: ShareDay[];
  recordDays: number;
  bloomed: number;
  longestStreak: number;
  notes: string[];
}

function longestStreakOf(records: DayRecord[]): number {
  const keys: string[] = [];
  for (const record of records) {
    if (record.status === 'bloomed' || record.status === 'repaired') {
      keys.push(record.dateKey);
    }
  }
  keys.sort();
  let longest: number = 0;
  let run: number = 0;
  let previous: string = '';
  for (const key of keys) {
    if (previous.length === 0) {
      run = 1;
    } else {
      const prevDate: Date = new Date(Number(previous.substring(0, 4)),
        Number(previous.substring(5, 7)) - 1, Number(previous.substring(8, 10)), 12, 0, 0, 0);
      prevDate.setDate(prevDate.getDate() + 1);
      const nextKey: string = `${prevDate.getFullYear()}-` +
        `${prevDate.getMonth() + 1 < 10 ? '0' : ''}${prevDate.getMonth() + 1}-` +
        `${prevDate.getDate() < 10 ? '0' : ''}${prevDate.getDate()}`;
      run = nextKey === key ? run + 1 : 1;
    }
    if (run > longest) {
      longest = run;
    }
    previous = key;
  }
  return longest;
}

export function buildShareMonth(records: DayRecord[], month: string): ShareMonth {
  const byDay: Map<string, DayRecord> = new Map<string, DayRecord>();
  const monthRecords: DayRecord[] = [];
  for (const record of records) {
    if (monthOf(record.dateKey) === month) {
      byDay.set(record.dateKey, record);
      monthRecords.push(record);
    }
  }
  const total: number = daysInMonthOf(month);
  const days: ShareDay[] = [];
  const notes: string[] = [];
  for (let day: number = 1; day <= total; day++) {
    const key: string = `${month}-${day < 10 ? '0' : ''}${day}`;
    const record: DayRecord | undefined = byDay.get(key);
    if (record === undefined) {
      days.push({
        day: day, hasRecord: false, colorId: '', flowerName: '', colorName: '',
        status: '', note: ''
      });
      continue;
    }
    const row = buildArchiveRow(record);
    days.push({
      day: day,
      hasRecord: true,
      colorId: record.colorId,
      flowerName: row.flowerName,
      colorName: row.colorName,
      status: record.status,
      note: record.note
    });
    if (record.note.trim().length > 0) {
      notes.push(record.note.trim());
    }
  }
  const rows: ArchiveRow[] = [];
  for (const record of monthRecords) {
    rows.push(buildArchiveRow(record));
  }
  const stats = archiveStats(rows);
  const year: number = Number(month.substring(0, 4));
  return {
    month: month,
    label: `${year} 年 ${Number(month.substring(5, 7))} 月`,
    days: days,
    recordDays: stats.days,
    bloomed: stats.bloomed,
    longestStreak: longestStreakOf(monthRecords),
    notes: notes
  };
}

/** 长图默认不展示备注原文；只在显式勾选时拼接最多 3 条。 */
export function shareCaption(month: ShareMonth, showNotes: boolean): string {
  const lines: string[] = [];
  lines.push('把每天种下，花园会记得。');
  if (showNotes && month.notes.length > 0) {
    const limit: number = Math.min(3, month.notes.length);
    for (let i: number = 0; i < limit; i++) {
      lines.push(`· ${month.notes[i]}`);
    }
  }
  return lines.join('\n');
}
