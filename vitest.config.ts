import { defineConfig } from 'vitest/config';

// 只测试纯 TS 领域层；不读取 DevEco tsconfig，也不进入 HAP 构建。
export default defineConfig({
  test: {
    environment: 'node',
    include: ['tests/**/*.test.ts'],
    exclude: ['entry/**', 'oh_modules/**', 'node_modules/**', 'build/**', '.hvigor/**']
  }
});
