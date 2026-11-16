import BuildProfile from 'BuildProfile';

/** 探针/HUD 仅在 debug 构建启用；release 不显示也不注册调试面板。 */
export const PROBE_ENABLED: boolean = BuildProfile.DEBUG;
