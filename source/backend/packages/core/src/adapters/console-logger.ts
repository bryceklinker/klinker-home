import { configureSync, getConsoleSink, getLogger } from "@logtape/logtape";
import type { LogRecord } from "@logtape/logtape";
import type { Logger, LogProperties } from "../ports/logger";

const CATEGORY = "family-sync";

export function createConsoleLogger(): Logger {
  configureConsoleSink();
  const logger = getLogger(CATEGORY);
  return {
    debug: (message, properties = {}) => logger.debug(message, properties),
    info: (message, properties = {}) => logger.info(message, properties),
    warn: (message, properties = {}) => logger.warn(message, properties),
    error: (message, properties = {}) => logger.error(message, properties),
  };
}

function configureConsoleSink(): void {
  configureSync({
    reset: true,
    sinks: { console: getConsoleSink({ formatter: formatRecord }) },
    loggers: [
      { category: CATEGORY, sinks: ["console"], lowestLevel: "debug" },
      { category: ["logtape", "meta"], sinks: ["console"], lowestLevel: "warning" },
    ],
  });
}

function formatRecord(record: LogRecord): string {
  return `${record.rawMessage}${formatProperties(record.properties)}`;
}

function formatProperties(properties: LogProperties): string {
  return Object.keys(properties).length === 0 ? "" : ` ${JSON.stringify(properties)}`;
}
