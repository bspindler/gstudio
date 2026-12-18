import { defineConfig } from 'vitest/config';

// Tests for the top-level studio scripts. Only this folder: scripts/hal has its own project (hal/vitest.config.ts).
export default defineConfig({ test: { name: 'scripts', include: ['*.unit.test.ts'] } });
