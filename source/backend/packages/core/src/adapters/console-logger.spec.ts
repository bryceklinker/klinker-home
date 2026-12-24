import { afterEach, describe, expect, it, spyOn } from "bun:test";
import { createConsoleLogger } from "./console-logger";

describe("createConsoleLogger", () => {
  const spies = [
    spyOn(console, "debug").mockImplementation(() => {}),
    spyOn(console, "info").mockImplementation(() => {}),
    spyOn(console, "warn").mockImplementation(() => {}),
    spyOn(console, "error").mockImplementation(() => {}),
  ];
  const [debugSpy, infoSpy, warnSpy, errorSpy] = spies;

  afterEach(() => spies.forEach((spy) => spy.mockClear()));

  it("writes a message without properties as the bare message line", () => {
    createConsoleLogger().info("auth-api listening on 127.0.0.1:8080");

    expect(infoSpy).toHaveBeenCalledWith("auth-api listening on 127.0.0.1:8080");
  });

  it("appends properties to the message as JSON", () => {
    createConsoleLogger().info("signed in", { sub: "a-sub" });

    expect(infoSpy).toHaveBeenCalledWith('signed in {"sub":"a-sub"}');
  });

  it("writes braces in a message literally instead of as placeholders", () => {
    createConsoleLogger().info("test-sign-in issued sub={odd}");

    expect(infoSpy).toHaveBeenCalledWith("test-sign-in issued sub={odd}");
  });

  it("routes each level to the matching console method", () => {
    const logger = createConsoleLogger();
    logger.debug("d");
    logger.warn("w");
    logger.error("e");

    expect(debugSpy).toHaveBeenCalledWith("d");
    expect(warnSpy).toHaveBeenCalledWith("w");
    expect(errorSpy).toHaveBeenCalledWith("e");
  });
});
