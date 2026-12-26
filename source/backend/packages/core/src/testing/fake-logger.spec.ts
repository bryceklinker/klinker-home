import { describe, expect, it } from "bun:test";
import { FakeLogger } from "./fake-logger";

describe("FakeLogger", () => {
  it("captures every entry with its level, message and properties", () => {
    const logger = new FakeLogger();

    logger.debug("d");
    logger.info("i", { a: 1 });
    logger.warn("w");
    logger.error("e", { b: "2" });

    expect(logger.entries).toEqual([
      { level: "debug", message: "d", properties: {} },
      { level: "info", message: "i", properties: { a: 1 } },
      { level: "warn", message: "w", properties: {} },
      { level: "error", message: "e", properties: { b: "2" } },
    ]);
  });
});
