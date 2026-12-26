import {
  configureSync,
  getConsoleSink,
  getJsonLinesFormatter,
  getLogger,
} from "@logtape/logtape";
import type { Logger } from "../ports/logger";

const CATEGORY = "family-sync";

export function configureConsoleLogging(): void {
  const formatter = getJsonLinesFormatter({ message: "template", properties: "flatten" });
  configureSync({
    sinks: { console: getConsoleSink({ formatter }) },
    loggers: [
      { category: CATEGORY, sinks: ["console"], lowestLevel: "debug" },
      { category: ["logtape", "meta"], sinks: ["console"], lowestLevel: "warning" },
    ],
  });
}

export function createConsoleLogger(): Logger {
  const logger = getLogger(CATEGORY);
  return {
    debug: (message, properties = {}) => logger.debug(message, properties),
    info: (message, properties = {}) => logger.info(message, properties),
    warn: (message, properties = {}) => logger.warn(message, properties),
    error: (message, properties = {}) => logger.error(message, properties),
  };
}
