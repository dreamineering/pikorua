// Minimal ambient Node globals for an offline type-check (no @types/node installed).
declare const process: {
  env: Record<string, string | undefined>;
  exit(code?: number): never;
};
