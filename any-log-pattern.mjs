import assert from "node:assert/strict";

const mode = process.argv[2] ?? "all";

const loggerMod = await import("node:logger");
const {
  AggregateProvider,
  ConsoleProvider,
  EventProvider,
  Logger,
  create,
  getDefaultProvider,
  levels,
  setDefaultProvider,
} = loggerMod;

function tryCall(label, fn) {
  try {
    const res = fn();
    console.log(`[OK] ${label}`, res ?? "");
  } catch (err) {
    console.log(
      `[ERR] ${label} -> ${err?.name ?? "Error"}: ${err?.message ?? String(err)}`,
    );
  }
}

function inspectExports() {
  console.log("node:", process.version);
  console.log("exports:", Object.keys(loggerMod));
  console.log("levels:", levels);
  console.log("defaultProvider:", getDefaultProvider?.());
}

function testProviders() {
  console.log("\n--- 1. Providers & AggregateProvider ---");
  const events = [];

  const eventProvider = new EventProvider();
  // EventTarget 互換か、on/addListener があるか確認
  if (typeof eventProvider.on === "function") {
    eventProvider.on("log", (ev) => events.push({ source: "event", ev }));
  } else if (typeof eventProvider.addEventListener === "function") {
    eventProvider.addEventListener("log", (ev) =>
      events.push({ source: "event", ev: ev.detail ?? ev }),
    );
  }

  const consoleProvider = new ConsoleProvider();
  const aggregateProvider =
    typeof AggregateProvider === "function"
      ? new AggregateProvider([consoleProvider, eventProvider])
      : consoleProvider;

  const logger = create({
    name: "sandbox-lab",
    provider: aggregateProvider,
  });

  tryCall("logger.info", () =>
    logger.info("provider test", { step: 1, ok: true }),
  );
  tryCall("logger.warn", () => logger.warn("warn test", { code: "W_TEST" }));
  console.log("captured event count:", events.length);
}

function testLoggerClassAndDefaultProvider() {
  console.log("\n--- 2. Logger class / setDefaultProvider ---");
  const prev = getDefaultProvider?.();
  const customEvents = [];
  const ep = new EventProvider();
  if (typeof ep.on === "function") {
    ep.on("log", (ev) => customEvents.push(ev));
  }

  tryCall("setDefaultProvider", () => {
    if (typeof setDefaultProvider === "function") {
      setDefaultProvider(ep);
    }
  });

  const instance =
    typeof Logger === "function"
      ? new Logger({ name: "class-logger" })
      : create({ name: "class-logger" });

  tryCall("instance.debug", () => instance.debug("debug message", { a: 1 }));
  tryCall("instance.error", () => instance.error("error message", { b: 2 }));
  console.log("customEvents length:", customEvents.length);

  if (prev && typeof setDefaultProvider === "function") {
    tryCall("restore default provider", () => setDefaultProvider(prev));
  }
}

function testTraps() {
  console.log("\n--- 3. Serialization & Mutation Traps ---");
  const logger = create({
    name: "trap-lab",
    provider: new ConsoleProvider(),
  });

  // A. BigInt
  tryCall("BigInt attribute", () =>
    logger.info("bigint trap", { id: 9007199254740993n }),
  );

  // B. Error + cause
  const err = new Error("outer failure", {
    cause: new Error("inner root cause"),
  });
  tryCall("Error with cause", () => logger.error("error trap", { err }));

  // C. Circular reference
  const circular = { label: "loop" };
  circular.self = circular;
  tryCall("circular object", () => logger.warn("circular trap", { circular }));

  // D. Bindings isolation check (defensive copy comparison)
  const shared = { service: "nknighta-lab" };
  const snapshot = JSON.stringify(shared);
  tryCall("shared bindings object", () =>
    logger.info("bindings trap", { bindings: shared }),
  );
  assert.equal(JSON.stringify(shared), snapshot);
  console.log("[OK] shared object untouched after log call");
}

function testLevelFiltering() {
  console.log("\n--- 4. Level values sanity check ---");
  const values = Object.values(levels ?? {}).map((l) =>
    typeof l === "object" && l !== null ? l.value : l,
  );
  console.log("level values:", values);
}

if (mode === "inspect" || mode === "all") inspectExports();
if (mode === "providers" || mode === "all") testProviders();
if (mode === "default" || mode === "all") testLoggerClassAndDefaultProvider();
if (mode === "traps" || mode === "all") testTraps();
if (mode === "levels" || mode === "all") testLevelFiltering();
