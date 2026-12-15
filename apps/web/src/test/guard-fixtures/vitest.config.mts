// Runs only the guard fixtures below, with the web app's real config and setup (vitest.setup.ts). Used by
// src/test/scroll-trigger-guard-wiring.test.ts in a child vitest; the main suite never collects *.fixture.tsx.
// `include` is replaced, not merged: mergeConfig would append to the base include and run the whole suite as well.
import { defineConfig } from "vitest/config";
import base from "../../../vitest.config.mts";

export default defineConfig({ ...base, test: { ...base.test, include: ["src/test/guard-fixtures/*.fixture.tsx"] } });
