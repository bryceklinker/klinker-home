import type { Logger, LogLevel, LogProperties } from "../ports/logger";

export type LogEntry = { level: LogLevel; message: string; properties: LogProperties };

export class FakeLogger implements Logger {
  readonly entries: LogEntry[] = [];

  debug = this.recorder("debug");
  info = this.recorder("info");
  warn = this.recorder("warn");
  error = this.recorder("error");

  private recorder(level: LogLevel) {
    return (message: string, properties: LogProperties = {}) => {
      this.entries.push({ level, message, properties });
    };
  }
}
