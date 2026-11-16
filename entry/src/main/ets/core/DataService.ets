import { IDataRepository } from '../data/RepositoryPort';

/**
 * 数据服务定位器：EntryAbility 装配 Repository 后写入，页面只读接口，不接触 Preferences。
 * 页面不得在此缓存 Repository 引用用于跨页写操作。
 */
export class DataService {
  private static repositoryValue: IDataRepository | null = null;

  static setRepository(repo: IDataRepository | null): void {
    DataService.repositoryValue = repo;
  }

  static getRepository(): IDataRepository | null {
    return DataService.repositoryValue;
  }
}
