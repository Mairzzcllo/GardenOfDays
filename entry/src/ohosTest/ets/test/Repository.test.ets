import { describe, expect, it } from '@ohos/hypium';
import { LocalRepository } from '../../../main/ets/data/LocalRepository';
import { REPO_ERR_NOT_INIT, RepositoryError, StorePort } from '../../../main/ets/data/RepositoryPort';
import { DayRecord, SCHEMA_VERSION, StorageKey } from '../../../main/ets/data/Dto';

class FakeStore implements StorePort {
  readonly data: Map<string, string> = new Map<string, string>();

  async getString(key: string, defaultValue: string): Promise<string> {
    const value: string | undefined = this.data.get(key);
    return value === undefined ? defaultValue : value;
  }

  async putString(key: string, value: string): Promise<void> {
    this.data.set(key, value);
  }

  async remove(key: string): Promise<void> {
    this.data.delete(key);
  }

  async flush(): Promise<void> {
  }

  async clear(): Promise<void> {
    this.data.clear();
  }
}

function makeDay(dateKey: string, stage: number): DayRecord {
  return {
    dateKey: dateKey,
    mode: 'checkin',
    stage: stage,
    status: 'growing',
    flowerId: 'daisy',
    colorId: 'amber',
    habitIds: [],
    taskIds: [],
    totalCount: 0,
    completedIds: [],
    moodId: null,
    note: '',
    createdAt: 1000,
    updatedAt: 1000
  };
}

export default function repositoryTest() {
  describe('RepositorySmokeTest', () => {
    it('init_defaults', 0, async () => {
      const store: FakeStore = new FakeStore();
      const repo: LocalRepository = new LocalRepository(store);
      await repo.init(1000);

      expect(repo.getMeta().schemaVersion).assertEqual(SCHEMA_VERSION);
      expect(repo.getMeta().lastOpenAt).assertEqual(1000);
      expect(repo.listDays().length).assertEqual(0);
      expect(store.data.has(StorageKey.META)).assertTrue();
      expect(store.data.has(StorageKey.DAYS)).assertTrue();
    });

    it('save_day_and_flush', 0, async () => {
      const store: FakeStore = new FakeStore();
      const repo: LocalRepository = new LocalRepository(store);
      await repo.init(1000);
      await repo.saveDay(makeDay('2024-05-01', 2));
      await repo.flush();

      expect(repo.listDays().length).assertEqual(1);
      expect(repo.getDay('2024-05-01') !== null).assertTrue();
      expect(repo.getDay('2024-05-01')?.stage).assertEqual(2);
    });

    it('read_before_init_throws', 0, () => {
      const repo: LocalRepository = new LocalRepository(new FakeStore());
      let code: string = '';
      try {
        repo.getMeta();
      } catch (err) {
        code = (err as RepositoryError).code;
      }
      expect(code).assertEqual(REPO_ERR_NOT_INIT);
    });
  });
}
