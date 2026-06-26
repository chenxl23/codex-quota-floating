const { spawn } = require("child_process");

const timeoutMs = Number(process.env.CODEX_QUOTA_TIMEOUT_MS || 20000);
const child = spawn("codex", ["app-server"], {
  stdio: ["pipe", "pipe", "pipe"],
  windowsHide: true,
});

let stdout = "";
let stderr = "";
const pending = new Map();

function send(id, method, params) {
  child.stdin.write(`${JSON.stringify({ jsonrpc: "2.0", id, method, params })}\n`);
  return new Promise((resolve, reject) => {
    pending.set(id, { resolve, reject });
  });
}

function handleLine(line) {
  if (!line.trim()) return;

  let message;
  try {
    message = JSON.parse(line);
  } catch {
    return;
  }

  if (message.id && pending.has(message.id)) {
    const request = pending.get(message.id);
    pending.delete(message.id);
    if (message.error) {
      request.reject(message.error);
    } else {
      request.resolve(message.result);
    }
  }
}

child.stdout.on("data", (chunk) => {
  stdout += chunk.toString("utf8");
  let newlineIndex;
  while ((newlineIndex = stdout.indexOf("\n")) >= 0) {
    const line = stdout.slice(0, newlineIndex);
    stdout = stdout.slice(newlineIndex + 1);
    handleLine(line);
  }
});

child.stderr.on("data", (chunk) => {
  stderr += chunk.toString("utf8");
});

function simplifyWindow(window) {
  if (!window) return null;

  const usedPercent = Number(window.usedPercent ?? 0);
  return {
    usedPercent,
    remainingPercent: Math.max(0, 100 - usedPercent),
    resetsAt: window.resetsAt ?? null,
    windowDurationMins: window.windowDurationMins ?? null,
  };
}

function pickCodexBucket(result) {
  if (result?.rateLimitsByLimitId?.codex) {
    return result.rateLimitsByLimitId.codex;
  }

  return result?.rateLimits ?? null;
}

const timeout = setTimeout(() => {
  child.kill();
  console.error(JSON.stringify({ error: "Timed out while reading Codex rate limits." }));
  process.exit(1);
}, timeoutMs);

(async () => {
  try {
    await send(1, "initialize", {
      clientInfo: { name: "codex-quota-floating-window", version: "1.0.0" },
      capabilities: { experimentalApi: true },
    });

    const result = await send(2, "account/rateLimits/read", {});
    const bucket = pickCodexBucket(result);

    if (!bucket) {
      throw new Error("Codex rate limit bucket was not returned.");
    }

    process.stdout.write(JSON.stringify({
      ok: true,
      readAt: Math.floor(Date.now() / 1000),
      planType: bucket.planType ?? null,
      limitId: bucket.limitId ?? null,
      primary: simplifyWindow(bucket.primary),
      secondary: simplifyWindow(bucket.secondary),
      credits: bucket.credits ?? null,
      rateLimitReachedType: bucket.rateLimitReachedType ?? null,
    }));
  } catch (error) {
    process.stdout.write(JSON.stringify({
      ok: false,
      error: typeof error === "string" ? error : error?.message || JSON.stringify(error),
      stderr: stderr.trim(),
    }));
    process.exitCode = 1;
  } finally {
    clearTimeout(timeout);
    child.kill();
  }
})();
