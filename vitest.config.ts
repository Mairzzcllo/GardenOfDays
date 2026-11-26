import { defineConfig } from 'vitest/config';

// 固定时区，保证本地日期键相关用例跨机器可复现（文档要求结论标注环境）。
process.env.TZ = 'Asia/Shanghai';

// 只测试纯逻辑（domain/ 与 data/ 中无系统依赖的模块）；不读取 DevEco tsconfig，也不进入 HAP 构建。
export default defineConfig({
  test: {
    environment: 'node',
    include: ['tests/**/*.test.ts'],
    exclude: ['entry/**', 'oh_modules/**', 'node_modules/**', 'build/**', '.hvigor/**'],
    coverage: {
      include: [
        'entry/src/main/ets/domain/**/*.ts',
        'entry/src/main/ets/data/**/*.ts',
        'entry/src/main/ets/features/**/pure/**/*.ts'
      ],
      reporter: ['text', 'json-summary'],
      thresholds: {
        statements: 80,
        branches: 80,
        functions: 80,
        lines: 80
      }
    }
  }
});
