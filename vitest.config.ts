import { defineConfig } from 'vitest/config';

// 只测试纯逻辑（domain/ 与 data/ 中无系统依赖的模块）；不读取 DevEco tsconfig，也不进入 HAP 构建。
export default defineConfig({
  test: {
    environment: 'node',
    include: ['tests/**/*.test.ts'],
    exclude: ['entry/**', 'oh_modules/**', 'node_modules/**', 'build/**', '.hvigor/**']
  }
});
