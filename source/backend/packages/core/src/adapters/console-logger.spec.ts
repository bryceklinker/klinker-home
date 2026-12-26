import { afterEach, beforeEach, describe, expect, it, spyOn } from "bun:test";
import type { Mock } from "bun:test";
import { resetSync } from "@logtape/logtape";
import { configureConsoleLogging, createConsoleLogger } from "./console-logger";

type ConsoleMethod = "debug" | "info" | "warn" | "error";
type ConsoleSpy = Mock<(...args: unknown[]) => void>;

describe("createConsoleLogger", () => {
  let spies: Record<ConsoleMethod, ConsoleSpy>;

  beforeEach(() => {
    spies = {
      debug: spyOn(console, "debug").mockImplementation(() => {}),
      info: spyOn(console, "info").mockImplementation(() => {}),
      warn: spyOn(console, "warn").mockImplementation(() => {}),
      error: spyOn(console, "error").mockImplementation(() => {}),
    };
    configureConsoleLogging();
  });

  afterEach(() => {
    resetSync();
    Object.values(spies).forEach((spy) => spy.mockRestore());
  });

  function writtenRecord(method: ConsoleMethod): Record<string, unknown> {
    const [line] = spies[method].mock.calls[0] as [string];
    return JSON.parse(line) as Record<string, unknown>;
  }

  it("writes one JSON record with timestamp, level, category, message and properties", () => {
    createConsoleLogger().info("auth-api listening", { host: "127.0.0.1", port: 8080 });

    expect(writtenRecord("info")).toEqual({
      "@timestamp": expect.stringMatching(
        /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/,
      ),
      level: "INFO",
      logger: "family-sync",
      message: "auth-api listening",
      host: "127.0.0.1",
      port: 8080,
    });
  });

  it("writes each record on a single line", () => {
    createConsoleLogger().info("multi\nline", { sub: "a\nb" });

    const [line] = spies.info.mock.calls[0] as [string];
    expect(line.trimEnd()).not.toContain("\n");
  });

  it("writes braces in a message literally instead of as placeholders", () => {
    createConsoleLogger().info("issued {sub}", { sub: "x" });

    expect(writtenRecord("info").message).toBe("issued {sub}");
  });

  it("routes each level to the matching console method", () => {
    const logger = createConsoleLogger();
    logger.debug("d");
    logger.warn("w");
    logger.error("e");

    expect(writtenRecord("debug")).toMatchObject({ level: "DEBUG", message: "d" });
    expect(writtenRecord("warn")).toMatchObject({ level: "WARN", message: "w" });
    expect(writtenRecord("error")).toMatchObject({ level: "ERROR", message: "e" });
  });
});
