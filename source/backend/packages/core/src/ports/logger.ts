export type LogProperties = Record<string, unknown>;
export type LogLevel = "debug" | "info" | "warn" | "error";
export type Logger = Record<
  LogLevel,
  (message: string, properties?: LogProperties) => void
>;
