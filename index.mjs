// index.mjs
import loggerModule from "node:logger";

const exportsList = Object.keys(loggerModule).sort();
console.log("[node:logger] exports:", exportsList);

// 1. levels の確認
const levels = loggerModule.levels ?? {
  info: "info",
  warn: "warn",
  error: "error",
};
console.log("[node:logger] levels:", levels);

// 2. Logger / Provider 生成の安全呼び出し
let logger = null;

if (typeof loggerModule.create === "function") {
  logger = loggerModule.create({ name: "sandbox-probe" });
} else if (typeof loggerModule.Logger === "function") {
  logger = new loggerModule.Logger({ name: "sandbox-probe" });
} else if (
  loggerModule.default &&
  typeof loggerModule.default.info === "function"
) {
  logger = loggerModule.default;
}

if (!logger) {
  console.log("[node:logger] Logger instance factory not found in this build.");
  process.exit(0);
}

// 3. Provider 関連の観測（存在する場合のみ）
if (typeof loggerModule.getDefaultProvider === "function") {
  console.log(
    "[node:logger] default provider:",
    loggerModule.getDefaultProvider(),
  );
}

// 4. 最小ログ出力（構造化オブジェクトのシリアライズ挙動を確認）
const payload = {
  event: "probe.start",
  pid: process.pid,
  meta: { runtime: "node-logger-sandbox" },
};

if (typeof logger.info === "function") {
  logger.info("hello from node:logger", payload);
} else if (typeof logger.log === "function") {
  logger.log("info", "hello from node:logger", payload);
}
