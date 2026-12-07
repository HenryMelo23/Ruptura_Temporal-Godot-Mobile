"use strict";

const http = require("http");
const crypto = require("crypto");
const fs = require("fs");
const path = require("path");
const { spawn } = require("child_process");
const { renderLeaderboardSite } = require("./leaderboard_site");
const { projectRun, compareRuns, policy: rankingPolicy } = require("./ranking_score");
const { createObservatory } = require("./umbra_observatory");
const { normalizeUmbraCombat, createCollective, summarizeCombat } = require("./umbra_collective");

const MANAGER_PORT = numberEnv("PORT", 8090);
// Staging/canary bind to loopback so an isolated instance never answers the
// public interface. Production keeps the historical 0.0.0.0 default.
const MANAGER_BIND = process.env.MANAGER_BIND || "0.0.0.0";
const ROOM_HOST = process.env.ROOM_HOST || "72.61.217.238";
const ROOM_PORT_START = numberEnv("ROOM_PORT_START", 4522);
const ROOM_PORT_END = numberEnv("ROOM_PORT_END", 4599);
const GODOT_BIN = process.env.GODOT_BIN || "/opt/godot/Godot_v4.7-stable_linux.x86_64";
const PROJECT_PATH = process.env.PROJECT_PATH || "/opt/ruptura/Ruptura_Temporal-Godot-Mobile";
const ROOM_IDLE_MS = numberEnv("ROOM_IDLE_MS", 30 * 60 * 1000);
const ROOM_OWNER_CONNECT_TIMEOUT_MS = numberEnv("ROOM_OWNER_CONNECT_TIMEOUT_MS", 45 * 1000);
const ROOM_OWNER_HEARTBEAT_TIMEOUT_MS = numberEnv("ROOM_OWNER_HEARTBEAT_TIMEOUT_MS", 35 * 1000);
const ROOM_EVENT_LIMIT = numberEnv("ROOM_EVENT_LIMIT", 80);
const WARM_STANDBY_ROOMS = numberEnv("WARM_STANDBY_ROOMS", 2, true);
const WARM_STANDBY_REFILL_MS = numberEnv("WARM_STANDBY_REFILL_MS", 1500);
const ROOM_READY_TIMEOUT_MS = numberEnv("ROOM_READY_TIMEOUT_MS", 30 * 1000);
const MAX_PLAYERS = 3;
const STREAMING_ENABLED = process.env.STREAMING_ENABLED === "1";
const STREAM_PUBLIC_HOST = process.env.STREAM_PUBLIC_HOST || ROOM_HOST;
const STREAM_PUBLIC_SCHEME = process.env.STREAM_PUBLIC_SCHEME || "http";
const STREAM_WEBRTC_PORT = numberEnv("STREAM_WEBRTC_PORT", 8889);
const STREAM_HLS_PORT = numberEnv("STREAM_HLS_PORT", 8888);
const STREAM_RTMP_PORT = numberEnv("STREAM_RTMP_PORT", 1935);
const STREAM_RTMP_APP = process.env.STREAM_RTMP_APP || "live";
const DEFAULT_MANAGER_PUBLIC_BASE_URL = "http://72.61.217.238:8090";
const STREAM_MANAGER_PUBLIC_BASE_URL = publicManagerBaseUrl();
const STREAM_TTL_MS = numberEnv("STREAM_TTL_MS", 30 * 60 * 1000);
const STREAM_MAX_ACTIVE = numberEnv("STREAM_MAX_ACTIVE", 2);
const STREAM_FRAME_MAX_BYTES = numberEnv("STREAM_FRAME_MAX_BYTES", 2_400_000);
const STREAM_FRAME_BUFFER_MAX = numberEnv("STREAM_FRAME_BUFFER_MAX", 8);
const STREAM_FRAME_BUFFER_MS = numberEnv("STREAM_FRAME_BUFFER_MS", 100);
const RUN_REPORT_MAX_BYTES = numberEnv("RUN_REPORT_MAX_BYTES", 512 * 1024);
const LEADERBOARD_PATH = process.env.LEADERBOARD_PATH || path.join(__dirname, "leaderboard_runs.json");
const LEADERBOARD_MAX_RUNS = numberEnv("LEADERBOARD_MAX_RUNS", 500);
const umbraObservatory = createObservatory(process.env.UMBRA_OBSERVATORY_PATH || `${LEADERBOARD_PATH}.umbra_observatory.json`);
// Mente coletiva da UMBRA: acumulador persistente (nao gira com o ranking).
const umbraCollective = createCollective(process.env.UMBRA_COLLECTIVE_PATH || `${LEADERBOARD_PATH}.umbra_collective.json`);
let observatoryErrorReported = false;
function observeUmbra(runs) {
  try { const result = umbraObservatory.update(runs); observatoryErrorReported = false; return result; }
  catch (error) {
    if (!observatoryErrorReported) console.error("Umbra observatory unavailable; historical file preserved:", error.message);
    observatoryErrorReported = true;
    return { available: false, reason: "historical_store_unavailable", evasionAvailable: false };
  }
}
const PLAYER_PROGRESS_PATH = process.env.PLAYER_PROGRESS_PATH || path.join(__dirname, "player_progress.json");
const PLAYER_PROGRESS_SCHEMA_VERSION = 2;
const PLAYER_PROGRESS_EVENT_VERSION = 2;
const PLAYER_PROGRESS_EVENT_LIMIT = 120;
const PLAYER_PROGRESS_RATE_WINDOW_MS = numberEnv("PLAYER_PROGRESS_RATE_WINDOW_MS", 10 * 60 * 1000);
const PLAYER_PROGRESS_CREATE_LIMIT = numberEnv("PLAYER_PROGRESS_CREATE_LIMIT", 8);
const PLAYER_PROGRESS_CLAIM_LIMIT = numberEnv("PLAYER_PROGRESS_CLAIM_LIMIT", 6);
const PLAYER_PROGRESS_EVENTS_IP_LIMIT = numberEnv("PLAYER_PROGRESS_EVENTS_IP_LIMIT", 240);
const PLAYER_PROGRESS_EVENTS_IDENTITY_LIMIT = numberEnv("PLAYER_PROGRESS_EVENTS_IDENTITY_LIMIT", 120);
const RUN_REPORT_INTEGRITY_VERSION = 1;
const RUN_REPORT_INTEGRITY_MIN_VERSION_CODE = 23002;
const RUN_REPORT_INTEGRITY_SALT = "ruptura-temporal-run-integrity-v1-2.0.30c";
const RUN_REPORT_SESSION_MIN_VERSION_CODE = numberEnv("RUN_REPORT_SESSION_MIN_VERSION_CODE", 23003);
const RUN_REPORT_COMPETITIVE_MIN_VERSION_CODE = numberEnv("RUN_REPORT_COMPETITIVE_MIN_VERSION_CODE", RUN_REPORT_SESSION_MIN_VERSION_CODE);
const RUN_REPORT_MAX_CLOCK_SKEW_SECONDS = numberEnv("RUN_REPORT_MAX_CLOCK_SKEW_SECONDS", 10 * 60);
const RUN_REPORT_MAX_AGE_SECONDS = numberEnv("RUN_REPORT_MAX_AGE_SECONDS", 36 * 60 * 60);
const RUN_SECURITY_PATH = process.env.RUN_SECURITY_PATH || path.join(__dirname, "leaderboard_security.json");
const RUN_SESSION_TTL_MS = numberEnv("RUN_SESSION_TTL_MS", 8 * 60 * 60 * 1000);
const RUN_SESSION_CHECKPOINT_INTERVAL_SECONDS = numberEnv("RUN_SESSION_CHECKPOINT_INTERVAL_SECONDS", 120);
const RUN_SESSION_MAX_CHECKPOINT_GAP_SECONDS = numberEnv("RUN_SESSION_MAX_CHECKPOINT_GAP_SECONDS", 95);
const RUN_SESSION_TIMELINE_LIMIT = numberEnv("RUN_SESSION_TIMELINE_LIMIT", 1440);
const UMBRA_TRAINING_MIN_PHASE1_SECONDS = numberEnv("UMBRA_TRAINING_MIN_PHASE1_SECONDS", 300);
const UMBRA_MIND_REFRESH_DAYS = numberEnv("UMBRA_MIND_REFRESH_DAYS", 7);
const RUN_SECURITY_WINDOW_MS = numberEnv("RUN_SECURITY_WINDOW_MS", 10 * 60 * 1000);
const RUN_SECURITY_MAX_REPORTS_PER_WINDOW = numberEnv("RUN_SECURITY_MAX_REPORTS_PER_WINDOW", 10);
const RUN_SECURITY_BLOCK_THRESHOLD = numberEnv("RUN_SECURITY_BLOCK_THRESHOLD", 4);
const RUN_SECURITY_BLOCK_MS = numberEnv("RUN_SECURITY_BLOCK_MS", 30 * 60 * 1000);
const RUN_SECURITY_AUDIT_LIMIT = numberEnv("RUN_SECURITY_AUDIT_LIMIT", 500);
const RUN_AUDIT_BENIGN_REASONS = new Set([
  "duration_exceeds_wall_clock",
  "checkpoint_duration_regressed",
  "checkpoint_phase_regressed",
  "checkpoint_cards_jump",
  "session_cards_not_observed",
  "session_phase_not_observed",
  "session_kills_not_observed",
  "session_points_not_observed",
  "session_boss_damage_not_observed",
  "session_checkpoint_gap"
]);
const ANDROID_UPDATE_ROOT = path.resolve(process.env.ANDROID_UPDATE_ROOT || path.join(__dirname, "updates", "android"));
const WINDOWS_UPDATE_ROOT = path.resolve(process.env.WINDOWS_UPDATE_ROOT || path.join(__dirname, "updates", "windows"));
const LINUX_UPDATE_ROOT = path.resolve(process.env.LINUX_UPDATE_ROOT || path.join(__dirname, "updates", "linux"));
const CONTENT_UPDATE_ROOT = path.resolve(process.env.CONTENT_UPDATE_ROOT || path.join(__dirname, "updates", "content"));
const ANDROID_UPDATE_MANIFEST = path.join(ANDROID_UPDATE_ROOT, "latest.json");
const WINDOWS_UPDATE_MANIFEST = path.join(WINDOWS_UPDATE_ROOT, "latest.json");
const LINUX_UPDATE_MANIFEST = path.join(LINUX_UPDATE_ROOT, "latest.json");
const CONTENT_UPDATE_MANIFEST = path.join(CONTENT_UPDATE_ROOT, "latest.json");

const rooms = new Map();
const streams = new Map();
const playerProgressRateBuckets = new Map();
let playerProgressStoreState = { mode: "healthy", error: "" };
let warmRefillTimer = null;
let projectIdentityCache = null;

function numberEnv(name, fallback, allowZero = false) {
  const value = Number(process.env[name]);
  return Number.isFinite(value) && (value > 0 || (allowZero && value === 0)) ? value : fallback;
}

function clampNumber(value, fallback, min, max) {
  const numeric = Number(value);
  if (!Number.isFinite(numeric)) {
    return fallback;
  }
  return Math.max(min, Math.min(max, numeric));
}

function publicManagerBaseUrl() {
  const configured = String(process.env.STREAM_MANAGER_PUBLIC_BASE_URL || "").trim().replace(/\/+$/, "");
  if (!configured) {
    return DEFAULT_MANAGER_PUBLIC_BASE_URL;
  }
  if (/^https?:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/i.test(configured) && process.env.ALLOW_LOCAL_PUBLIC_BASE_URL !== "1") {
    console.warn(`Ignoring local STREAM_MANAGER_PUBLIC_BASE_URL=${configured}; using ${DEFAULT_MANAGER_PUBLIC_BASE_URL}`);
    return DEFAULT_MANAGER_PUBLIC_BASE_URL;
  }
  return configured;
}

function leaderboardRunUrl(run) {
  return `${STREAM_MANAGER_PUBLIC_BASE_URL}/leaderboard/run/${encodeURIComponent(String(run && run.id || ""))}`;
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Methods": "GET,POST,DELETE,OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type,X-Frame-Seq,X-Frame-At",
    "Content-Type": "application/json",
    "Content-Length": Buffer.byteLength(body)
  });
  res.end(body);
}

function sendStreamingDisabled(res) {
  sendJson(res, 410, {
    ok: false,
    error: "streaming disabled",
    message: "Ruptura QA streaming was removed. Multiplayer, ranking, and APK updates remain active."
  });
}

function updateConfig(platform) {
  if (platform === "windows") {
    return {
      platform: "windows",
      root: WINDOWS_UPDATE_ROOT,
      manifest: WINDOWS_UPDATE_MANIFEST,
      extension: ".exe",
      urlField: "exe_url",
      downloadPath: "/updates/windows/download/"
    };
  }
  if (platform === "linux") {
    return {
      platform: "linux",
      root: LINUX_UPDATE_ROOT,
      manifest: LINUX_UPDATE_MANIFEST,
      extension: ".x86_64",
      urlField: "linux_url",
      downloadPath: "/updates/linux/download/"
    };
  }
  return {
    platform: "android",
    root: ANDROID_UPDATE_ROOT,
    manifest: ANDROID_UPDATE_MANIFEST,
    extension: ".apk",
    urlField: "apk_url",
    downloadPath: "/updates/android/download/"
  };
}

function updateDownloadContentType(platform) {
  if (platform === "windows") {
    return "application/vnd.microsoft.portable-executable";
  }
  if (platform === "android") {
    return "application/vnd.android.package-archive";
  }
  return "application/octet-stream";
}

function projectIdentity() {
  const projectFile = path.join(PROJECT_PATH, "project.godot");
  const mainScript = path.join(PROJECT_PATH, "scripts", "main.gd");
  try {
    const projectStat = fs.statSync(projectFile);
    const mainStat = fs.statSync(mainScript);
    const cacheKey = `${projectStat.mtimeMs}:${projectStat.size}:${mainStat.mtimeMs}:${mainStat.size}`;
    if (projectIdentityCache && projectIdentityCache.cacheKey === cacheKey) {
      return projectIdentityCache.payload;
    }
    const projectSource = fs.readFileSync(projectFile, "utf8");
    const mainSource = fs.readFileSync(mainScript, "utf8");
    const versionMatch = projectSource.match(/^\s*config\/version="([^"]+)"/m);
    const rpcMatches = mainSource.match(/^\s*@rpc\(/gm) || [];
    const payload = {
      version: versionMatch ? versionMatch[1] : "",
      mainGdSha256: crypto.createHash("sha256").update(mainSource).digest("hex"),
      rpcDeclarationCount: rpcMatches.length,
      projectPath: PROJECT_PATH
    };
    projectIdentityCache = { cacheKey, payload };
    return payload;
  } catch (error) {
    return {
      version: "",
      mainGdSha256: "",
      rpcDeclarationCount: 0,
      projectPath: PROJECT_PATH,
      error: error.message
    };
  }
}

function readUpdateManifest(platform = "android") {
  const config = updateConfig(platform);
  try {
    const raw = fs.readFileSync(config.manifest, "utf8").replace(/^\uFEFF/, "");
    const parsed = JSON.parse(raw);
    const filename = path.basename(String(parsed.filename || ""));
    const versionCode = Math.max(0, Math.floor(Number(parsed.version_code) || 0));
    const sha256 = String(parsed.sha256 || "").toLowerCase();
    const filePath = filename ? path.join(config.root, filename) : "";
    if (!filename.endsWith(config.extension) || versionCode <= 0 || !/^[a-f0-9]{64}$/.test(sha256) || !filePath || !fs.existsSync(filePath)) {
      return null;
    }
    const stat = fs.statSync(filePath);
    if (!stat.isFile()) {
      return null;
    }
    return {
      version: String(parsed.version || "").slice(0, 32),
      versionCode,
      filename,
      sha256,
      size: stat.size,
      notes: Array.isArray(parsed.notes) ? parsed.notes.map((note) => String(note).slice(0, 240)).slice(0, 8) : [],
      mandatory: Boolean(parsed.mandatory),
      publishedAt: String(parsed.published_at || "").slice(0, 64),
      filePath
    };
  } catch (_error) {
    return null;
  }
}

function readContentUpdateManifest() {
  try {
    const raw = fs.readFileSync(CONTENT_UPDATE_MANIFEST, "utf8").replace(/^\uFEFF/, "");
    const parsed = JSON.parse(raw);
    const contentVersionCode = Math.max(0, Math.floor(Number(parsed.content_version_code || parsed.version_code) || 0));
    const packs = Array.isArray(parsed.packs) ? parsed.packs : [];
    const normalizedPacks = [];
    for (const pack of packs) {
      const rawFilename = String(pack && pack.filename || "");
      const filename = path.basename(rawFilename);
      const sha256 = String(pack && pack.sha256 || "").toLowerCase();
      const filePath = filename ? path.join(CONTENT_UPDATE_ROOT, filename) : "";
      const requiredGameVersionCode = Math.max(0, Math.floor(Number(pack && pack.required_game_version_code) || 0));
      if (filename !== rawFilename || !/^[A-Za-z0-9_.-]+\.pck$/.test(filename) || !/^[a-f0-9]{64}$/.test(sha256) || !filePath || !fs.existsSync(filePath)) {
        return null;
      }
      const stat = fs.statSync(filePath);
      if (!stat.isFile()) {
        return null;
      }
      normalizedPacks.push({
        filename,
        sha256,
        size: stat.size,
        requiredGameVersionCode,
        platform: String(pack.platform || ""),
        signature: String(pack.signature || ""),
        filePath
      });
    }
    if (contentVersionCode <= 0 || normalizedPacks.length === 0) {
      return null;
    }
    return {
      contentVersion: String(parsed.content_version || parsed.version || "").slice(0, 32),
      contentVersionCode,
      notes: Array.isArray(parsed.notes) ? parsed.notes.map((note) => String(note).slice(0, 240)).slice(0, 8) : [],
      packs: normalizedPacks,
      publishedAt: String(parsed.published_at || "").slice(0, 64)
    };
  } catch (_error) {
    return null;
  }
}

function readAndroidUpdateManifest() {
  return readUpdateManifest("android");
}

function updatePublic(platform = "android", currentVersionCode = 0) {
  const config = updateConfig(platform);
  const update = readUpdateManifest(platform);
  if (!update) {
    return { ok: true, available: false, current_version_code: currentVersionCode };
  }
  const payload = {
    ok: true,
    available: update.versionCode > currentVersionCode,
    current_version_code: currentVersionCode,
    version: update.version,
    version_code: update.versionCode,
    size: update.size,
    sha256: update.sha256,
    notes: update.notes,
    mandatory: update.mandatory,
    published_at: update.publishedAt,
    filename: update.filename
  };
  payload[config.urlField] = `${STREAM_MANAGER_PUBLIC_BASE_URL}${config.downloadPath}${encodeURIComponent(update.filename)}`;
  payload.download_url = payload[config.urlField];
  return payload;
}

function androidUpdatePublic(currentVersionCode = 0) {
  return updatePublic("android", currentVersionCode);
}

function downloadCatalog() {
  return ["windows", "linux", "android"].map((platform) => {
    const config = updateConfig(platform);
    const update = readUpdateManifest(platform);
    if (!update) return { platform, available: false };
    return {
      platform,
      available: true,
      version: update.version,
      versionCode: update.versionCode,
      filename: update.filename,
      size: update.size,
      sha256: update.sha256,
      notes: update.notes,
      mandatory: update.mandatory,
      publishedAt: update.publishedAt,
      // Relative links keep browser downloads on the verified public domain.
      downloadUrl: `${config.downloadPath}${encodeURIComponent(update.filename)}`
    };
  });
}

function contentUpdatePublic(currentContentVersionCode = 0, gameVersionCode = 0, platform = "") {
  const update = readContentUpdateManifest();
  if (!update) {
    return { ok: true, available: false, current_content_version_code: currentContentVersionCode };
  }
  const packs = update.packs.filter((pack) => pack.requiredGameVersionCode === gameVersionCode && pack.platform === platform && pack.signature);
  return {
    ok: true,
    available: update.contentVersionCode > currentContentVersionCode && packs.length > 0,
    current_content_version_code: currentContentVersionCode,
    content_version: update.contentVersion,
    content_version_code: update.contentVersionCode,
    notes: update.notes,
    published_at: update.publishedAt,
    packs: packs.map((pack) => ({
      filename: pack.filename,
      sha256: pack.sha256,
      size: pack.size,
      required_game_version_code: pack.requiredGameVersionCode,
      platform: pack.platform,
      signature: pack.signature,
      download_url: `${STREAM_MANAGER_PUBLIC_BASE_URL}/updates/content/download/${encodeURIComponent(pack.filename)}`
    }))
  };
}

function sendUpdateFile(req, res, platform, filename) {
  const update = readUpdateManifest(platform);
  const requested = path.basename(decodeURIComponent(filename || ""));
  if (!update || requested !== update.filename) {
    sendJson(res, 404, { error: `${platform} update not found` });
    return;
  }
  const total = update.size;
  const range = String(req.headers.range || "");
  let start = 0;
  let end = total - 1;
  let status = 200;
  if (range) {
    const match = range.match(/^bytes=(\d*)-(\d*)$/);
    if (!match) {
      res.writeHead(416, { "Content-Range": `bytes */${total}` });
      res.end();
      return;
    }
    if (match[1] === "" && match[2] !== "") {
      const suffix = Math.max(1, Number(match[2]) || 0);
      start = Math.max(0, total - suffix);
    } else {
      start = Math.max(0, Number(match[1]) || 0);
      end = match[2] === "" ? end : Math.min(end, Number(match[2]) || 0);
    }
    if (start > end || start >= total) {
      res.writeHead(416, { "Content-Range": `bytes */${total}` });
      res.end();
      return;
    }
    status = 206;
  }
  const headers = {
    "Accept-Ranges": "bytes",
    "Cache-Control": "public, max-age=31536000, immutable",
    "Content-Type": updateDownloadContentType(platform),
    "Content-Disposition": `attachment; filename="${update.filename.replace(/"/g, "")}"`,
    "Content-Length": end - start + 1
  };
  if (status === 206) {
    headers["Content-Range"] = `bytes ${start}-${end}/${total}`;
  }
  res.writeHead(status, headers);
  if (req.method === "HEAD") {
    res.end();
    return;
  }
  const stream = fs.createReadStream(update.filePath, { start, end });
  stream.on("error", () => res.destroy());
  stream.pipe(res);
}

function sendAndroidApk(req, res, filename) {
  sendUpdateFile(req, res, "android", filename);
}

function sendContentPack(req, res, filename) {
  const update = readContentUpdateManifest();
  const requested = path.basename(decodeURIComponent(filename || ""));
  const pack = update && update.packs.find((entry) => entry.filename === requested);
  if (!pack) {
    sendJson(res, 404, { error: "content update not found" });
    return;
  }
  const total = pack.size;
  const range = String(req.headers.range || "");
  let start = 0;
  let end = total - 1;
  let status = 200;
  if (range) {
    const match = range.match(/^bytes=(\d+)-(\d*)$/);
    if (!match) {
      res.writeHead(416, { "Content-Range": `bytes */${total}` });
      res.end();
      return;
    }
    start = Number(match[1]);
    end = match[2] === "" ? end : Math.min(end, Number(match[2]));
    if (!Number.isFinite(start) || !Number.isFinite(end) || start > end || start >= total) {
      res.writeHead(416, { "Content-Range": `bytes */${total}` });
      res.end();
      return;
    }
    status = 206;
  }
  const headers = {
    "Accept-Ranges": "bytes",
    "Cache-Control": "public, max-age=31536000, immutable",
    "Content-Type": "application/octet-stream",
    "Content-Disposition": `attachment; filename="${pack.filename.replace(/"/g, "")}"`,
    "Content-Length": end - start + 1
  };
  if (status === 206) {
    headers["Content-Range"] = `bytes ${start}-${end}/${total}`;
  }
  res.writeHead(status, headers);
  if (req.method === "HEAD") {
    res.end();
    return;
  }
  const stream = fs.createReadStream(pack.filePath, { start, end });
  stream.on("error", () => res.destroy());
  stream.pipe(res);
}

function readJson(req, maxBytes = 16 * 1024) {
  return new Promise((resolve, reject) => {
    let body = "";
    req.setEncoding("utf8");
    req.on("data", (chunk) => {
      body += chunk;
      if (Buffer.byteLength(body) > maxBytes) {
        reject(new Error("payload too large"));
        req.destroy();
      }
    });
    req.on("end", () => {
      if (!body) {
        resolve({});
        return;
      }
      try {
        resolve(JSON.parse(body));
      } catch (error) {
        reject(error);
      }
    });
    req.on("error", reject);
  });
}

function readBinary(req, maxBytes = STREAM_FRAME_MAX_BYTES) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    let settled = false;
    req.on("data", (chunk) => {
      if (settled) {
        return;
      }
      total += chunk.length;
      if (total > maxBytes) {
        settled = true;
        const error = new Error("frame too large");
        error.statusCode = 413;
        reject(error);
        req.resume();
        return;
      }
      chunks.push(chunk);
    });
    req.on("end", () => {
      if (!settled) {
        settled = true;
        resolve(Buffer.concat(chunks, total));
      }
    });
    req.on("error", (error) => {
      if (!settled) {
        settled = true;
        reject(error);
      }
    });
  });
}

function roomPublic(room) {
  const expiresInMs = Math.max(0, room.lastSeen + ROOM_IDLE_MS - Date.now());
  return {
    code: room.code,
    name: room.roomName || `Sala ${room.code}`,
    ownerName: room.ownerName || "host",
    locked: Boolean(room.passwordHash),
    host: ROOM_HOST,
    port: room.port,
    players: room.players,
    maxPlayers: MAX_PLAYERS,
    createdAt: room.createdAt,
    lastSeen: room.lastSeen,
    expiresInMs,
    heartbeatCount: room.heartbeatCount || 0
  };
}

function sanitizeRoomName(value, ownerName = "host") {
  const clean = String(value || "").replace(/[^\w .-]/g, " ").replace(/\s+/g, " ").trim().slice(0, 24);
  return clean.length >= 2 ? clean : `Sala de ${String(ownerName || "host").slice(0, 16)}`;
}

function normalizeRoomPassword(value) {
  return String(value || "").trim().replace(/["\\]/g, "").slice(0, 32);
}

function passwordHash(value) {
  const password = normalizeRoomPassword(value);
  return password ? crypto.createHash("sha256").update(password, "utf8").digest("hex") : "";
}

function roomPasswordMatches(room, value) {
  if (!room || !room.passwordHash) {
    return true;
  }
  return passwordHash(value) === room.passwordHash;
}

function boundUdpPorts() {
  const ports = new Set();
  if (process.platform !== "linux") {
    return ports;
  }
  for (const table of ["/proc/net/udp", "/proc/net/udp6"]) {
    try {
      const lines = fs.readFileSync(table, "utf8").split(/\r?\n/).slice(1);
      for (const line of lines) {
        const columns = line.trim().split(/\s+/);
        const localAddress = columns[1] || "";
        const separator = localAddress.lastIndexOf(":");
        if (separator < 0) {
          continue;
        }
        const port = Number.parseInt(localAddress.slice(separator + 1), 16);
        if (Number.isInteger(port) && port > 0) {
          ports.add(port);
        }
      }
    } catch (_error) {
      // Non-Linux development environments do not expose procfs.
    }
  }
  return ports;
}

function allocatePort() {
  const used = new Set(Array.from(rooms.values()).map((room) => room.port));
  const occupied = boundUdpPorts();
  for (let port = ROOM_PORT_START; port <= ROOM_PORT_END; port += 1) {
    if (!used.has(port) && !occupied.has(port)) {
      return port;
    }
  }
  return 0;
}

function createCode() {
  return crypto.randomBytes(3).toString("hex").toUpperCase();
}

function roomIsReady(room) {
  if (!room || room.stopping || !rooms.has(room.code)) {
    return false;
  }
  room.ready = room.ready || boundUdpPorts().has(room.port);
  return room.ready;
}

function waitForRoomReady(room, timeoutMs = ROOM_READY_TIMEOUT_MS) {
  const startedAt = Date.now();
  return new Promise((resolve, reject) => {
    const check = () => {
      if (!rooms.has(room.code) || room.stopping || room.child.exitCode !== null) {
        reject(new Error(`room ${room.code} exited before opening UDP port ${room.port}`));
        return;
      }
      if (roomIsReady(room)) {
        resolve(room);
        return;
      }
      if (Date.now() - startedAt >= timeoutMs) {
        stopRoom(room.code, "startup timeout");
        reject(new Error(`room ${room.code} did not open UDP port ${room.port} in time`));
        return;
      }
      setTimeout(check, 100);
    };
    check();
  });
}

function spawnRoomProcess(args) {
  if (/\.js$/i.test(GODOT_BIN)) {
    return spawn(process.execPath, [GODOT_BIN, ...args], {
      cwd: PROJECT_PATH,
      stdio: ["ignore", "pipe", "pipe"]
    });
  }
  return spawn(GODOT_BIN, args, {
    cwd: PROJECT_PATH,
    stdio: ["ignore", "pipe", "pipe"]
  });
}

function logRoomEvent(room, kind, detail = {}) {
  if (!room) {
    return;
  }
  const event = {
    at: Date.now(),
    kind,
    ...detail
  };
  if (!Array.isArray(room.events)) {
    room.events = [];
  }
  room.events.push(event);
  while (room.events.length > ROOM_EVENT_LIMIT) {
    room.events.shift();
  }
  const detailText = Object.entries(detail)
    .map(([key, value]) => `${key}=${value}`)
    .join(" ");
  console.log(`room_event code=${room.code} kind=${kind}${detailText ? " " + detailText : ""}`);
}

function touchRoom(room, reason, detail = {}) {
  if (!room || room.stopping || !rooms.has(room.code)) {
    return;
  }
  room.lastSeen = Date.now();
  scheduleRoomStop(room);
  logRoomEvent(room, reason, {
    players: room.players,
    expiresInMs: roomPublic(room).expiresInMs,
    ...detail
  });
}

function roomOwnerIsJoinable(room) {
  if (!room || room.standby || room.stopping) {
    return false;
  }
  if (!room.ownerHeartbeatAt || room.ownerHeartbeatAt <= 0) {
    return false;
  }
  return Date.now() - room.ownerHeartbeatAt < ROOM_OWNER_HEARTBEAT_TIMEOUT_MS;
}

function scheduleRoomOwnerWatchdog(room) {
  if (!room || room.standby || room.stopping || !rooms.has(room.code)) {
    return;
  }
  clearTimeout(room.ownerWatchdogTimer);
  const ownerActivityAt = room.ownerHeartbeatAt || room.createdAt;
  const timeoutMs = room.ownerHeartbeatAt > 0 ? ROOM_OWNER_HEARTBEAT_TIMEOUT_MS : ROOM_OWNER_CONNECT_TIMEOUT_MS;
  const delayMs = Math.max(1000, ownerActivityAt + timeoutMs - Date.now());
  room.ownerWatchdogTimer = setTimeout(() => {
    if (!rooms.has(room.code) || room.stopping) {
      return;
    }
    if (!roomOwnerIsJoinable(room)) {
      stopRoom(room.code, room.ownerHeartbeatAt > 0 ? "owner heartbeat timeout" : "owner connect timeout");
      return;
    }
    scheduleRoomOwnerWatchdog(room);
  }, delayMs);
  room.ownerWatchdogTimer.unref();
}

function createStreamId() {
  return `rtm_${crypto.randomBytes(6).toString("hex")}`;
}

function streamPublic(stream) {
  refreshStreamFps(stream);
  const path = stream.path;
  const isNative = stream.protocol === "rtmp-hls";
  const rtmpPath = `${STREAM_RTMP_APP}/${path}`;
  const rtmpUrl = `rtmp://${STREAM_PUBLIC_HOST}:${STREAM_RTMP_PORT}/${rtmpPath}`;
  const hlsUrl = `${STREAM_PUBLIC_SCHEME}://${STREAM_PUBLIC_HOST}:${STREAM_HLS_PORT}/${rtmpPath}/`;
  const hlsPlaylistUrl = `${STREAM_PUBLIC_SCHEME}://${STREAM_PUBLIC_HOST}:${STREAM_HLS_PORT}/${rtmpPath}/index.m3u8`;
  const webrtcUrl = `${STREAM_PUBLIC_SCHEME}://${STREAM_PUBLIC_HOST}:${STREAM_WEBRTC_PORT}/${rtmpPath}/`;
  const mjpegUrl = `${STREAM_MANAGER_PUBLIC_BASE_URL}/streams/${stream.id}/mjpeg`;
  const frameUrl = `${STREAM_MANAGER_PUBLIC_BASE_URL}/streams/${stream.id}/frame`;
  const mjpegPublishUrl = `${STREAM_MANAGER_PUBLIC_BASE_URL}/streams/${stream.id}/mjpeg-publish`;
  return {
    id: stream.id,
    path,
    rtmpPath,
    room: stream.room,
    player: stream.player,
    protocol: stream.protocol,
    publishUrl: isNative ? rtmpUrl : frameUrl,
    watchUrl: isNative ? hlsUrl : mjpegUrl,
    rtmpPublishUrl: rtmpUrl,
    hlsUrl,
    hlsPlaylistUrl,
    webrtcUrl,
    frameUrl,
    mjpegPublishUrl,
    mjpegUrl,
    viewerUrl: `${STREAM_MANAGER_PUBLIC_BASE_URL}/streams/${stream.id}`,
    createdAt: stream.createdAt,
    expiresAt: stream.expiresAt,
    lastFrameAt: stream.lastFrameAt,
    frameCount: stream.frameCount,
    framesPerSecond: stream.framesPerSecond,
    bytesReceived: stream.bytesReceived,
    streamWidth: stream.streamWidth,
    streamHeight: stream.streamHeight,
    streamFps: stream.streamFps,
    streamQuality: stream.streamQuality,
    streamBitrate: stream.streamBitrate,
    bufferMs: stream.bufferMs
  };
}

function createStream(payload = {}) {
  const id = createStreamId();
  const now = Date.now();
  const stream = {
    id,
    path: id,
    room: String(payload.room || ""),
    player: String(payload.player || "QA"),
    version: String(payload.version || ""),
    protocol: payload.protocol === "rtmp-hls" ? "rtmp-hls" : "frame-mjpeg",
    streamWidth: clampNumber(payload.streamWidth, 640, 320, 1280),
    streamHeight: clampNumber(payload.streamHeight, 360, 180, 720),
    streamFps: clampNumber(payload.streamFps, 24, 8, 60),
    streamQuality: clampNumber(payload.streamQuality, 0.64, 0.42, 0.78),
    streamBitrate: clampNumber(payload.streamBitrate, 1_600_000, 250_000, 10_000_000),
    bufferMs: clampNumber(payload.bufferMs, STREAM_FRAME_BUFFER_MS, 50, 220),
    createdAt: now,
    expiresAt: now + STREAM_TTL_MS,
    lastFrame: null,
    lastFrameType: "image/jpeg",
    lastFrameAt: 0,
    lastFrameSeq: 0,
    frameCount: 0,
    framesThisSecond: 0,
    framesPerSecond: 0,
    fpsWindowStartedAt: now,
    bytesReceived: 0,
    frameBuffer: [],
    mjpegPublishBuffer: Buffer.alloc(0),
    subscribers: new Set(),
    idleTimer: null
  };
  streams.set(id, stream);
  stream.idleTimer = setTimeout(() => streams.delete(id), STREAM_TTL_MS);
  stream.idleTimer.unref();
  console.log(`stream ${id} opened for ${stream.player || "QA"}${stream.room ? ` room=${stream.room}` : ""}`);
  return stream;
}

function closeStream(id) {
  const stream = streams.get(String(id || ""));
  if (!stream) {
    return false;
  }
  clearTimeout(stream.idleTimer);
  for (const res of stream.subscribers) {
    try {
      res.end();
    } catch (_error) {
      // ignore closed sockets
    }
  }
  stream.subscribers.clear();
  streams.delete(stream.id);
  console.log(`stream ${stream.id} closed`);
  return true;
}

function refreshStreamTtl(stream) {
  clearTimeout(stream.idleTimer);
  stream.expiresAt = Date.now() + STREAM_TTL_MS;
  stream.idleTimer = setTimeout(() => closeStream(stream.id), STREAM_TTL_MS);
  stream.idleTimer.unref();
}

function contentTypeForFrame(req) {
  const requested = String(req.headers["content-type"] || "").split(";")[0].trim().toLowerCase();
  if (requested === "image/png" || requested === "image/webp" || requested === "image/jpeg") {
    return requested;
  }
  return "image/jpeg";
}

function pushFrameToSubscriber(res, frame, contentType, seq, createdAt) {
  if (res.rupturaBlocked) {
    return;
  }
  res.write(`--ruptura-frame\r\nContent-Type: ${contentType}\r\nContent-Length: ${frame.length}\r\nX-Frame-Seq: ${seq}\r\nX-Frame-At: ${createdAt}\r\n\r\n`);
  res.write(frame);
  const ok = res.write("\r\n");
  if (!ok) {
    res.rupturaBlocked = true;
    res.once("drain", () => {
      res.rupturaBlocked = false;
      if (res.rupturaLatest && !res.destroyed) {
        const latest = res.rupturaLatest;
        res.rupturaLatest = null;
        pushFrameToSubscriber(res, latest.frame, latest.contentType, latest.seq, latest.createdAt);
      }
    });
  }
}

function refreshStreamFps(stream, now = Date.now()) {
  if (!stream.fpsWindowStartedAt) {
    stream.fpsWindowStartedAt = now;
  }
  if (now - stream.fpsWindowStartedAt >= 1000) {
    stream.framesPerSecond = stream.framesThisSecond;
    stream.framesThisSecond = 0;
    stream.fpsWindowStartedAt = now;
  }
}

function publishFrame(stream, frame, contentType, seq = 0) {
  const now = Date.now();
  const frameSeq = seq || stream.lastFrameSeq + 1;
  stream.lastFrame = frame;
  stream.lastFrameType = contentType;
  stream.lastFrameAt = now;
  stream.lastFrameSeq = Math.max(stream.lastFrameSeq, frameSeq);
  stream.frameCount += 1;
  refreshStreamFps(stream, now);
  stream.framesThisSecond += 1;
  stream.bytesReceived += frame.length;
  stream.frameBuffer.push({ frame, contentType, seq: frameSeq, createdAt: now });
  const keepAfter = now - Math.max(stream.bufferMs, STREAM_FRAME_BUFFER_MS);
  stream.frameBuffer = stream.frameBuffer
    .filter((entry) => entry.createdAt >= keepAfter)
    .slice(-STREAM_FRAME_BUFFER_MAX);
  refreshStreamTtl(stream);
  for (const res of Array.from(stream.subscribers)) {
    try {
      if (res.rupturaBlocked) {
        res.rupturaLatest = { frame, contentType, seq: frameSeq, createdAt: now };
        continue;
      }
      pushFrameToSubscriber(res, frame, contentType, frameSeq, now);
    } catch (_error) {
      stream.subscribers.delete(res);
    }
  }
  return true;
}

function publishMjpegChunk(stream, chunk) {
  if (!Buffer.isBuffer(chunk) || chunk.length === 0) {
    return 0;
  }
  stream.mjpegPublishBuffer = Buffer.concat([stream.mjpegPublishBuffer || Buffer.alloc(0), chunk]);
  if (stream.mjpegPublishBuffer.length > STREAM_FRAME_MAX_BYTES * 3) {
    const start = stream.mjpegPublishBuffer.indexOf(Buffer.from([0xff, 0xd8]), Math.max(0, stream.mjpegPublishBuffer.length - STREAM_FRAME_MAX_BYTES * 2));
    stream.mjpegPublishBuffer = start >= 0 ? stream.mjpegPublishBuffer.slice(start) : Buffer.alloc(0);
  }
  let published = 0;
  while (stream.mjpegPublishBuffer.length > 4) {
    const start = stream.mjpegPublishBuffer.indexOf(Buffer.from([0xff, 0xd8]));
    if (start < 0) {
      stream.mjpegPublishBuffer = stream.mjpegPublishBuffer.slice(-2);
      break;
    }
    const end = stream.mjpegPublishBuffer.indexOf(Buffer.from([0xff, 0xd9]), start + 2);
    if (end < 0) {
      if (start > 0) stream.mjpegPublishBuffer = stream.mjpegPublishBuffer.slice(start);
      break;
    }
    const frame = stream.mjpegPublishBuffer.slice(start, end + 2);
    stream.mjpegPublishBuffer = stream.mjpegPublishBuffer.slice(end + 2);
    if (frame.length <= STREAM_FRAME_MAX_BYTES) {
      publishFrame(stream, frame, "image/jpeg");
      published += 1;
    }
  }
  return published;
}

function sendLatestFrame(res, stream) {
  if (!stream.lastFrame) {
    sendJson(res, 404, { error: "frame not ready" });
    return;
  }
  res.writeHead(200, {
    "Access-Control-Allow-Origin": "*",
    "Cache-Control": "no-store, no-cache, must-revalidate",
    "Pragma": "no-cache",
    "X-Accel-Buffering": "no",
    "Content-Type": stream.lastFrameType,
    "Content-Length": stream.lastFrame.length,
    "X-Frame-Seq": String(stream.lastFrameSeq),
    "X-Frame-At": String(stream.lastFrameAt)
  });
  res.end(stream.lastFrame);
}

function sendMjpegStream(req, res, stream) {
  res.writeHead(200, {
    "Access-Control-Allow-Origin": "*",
    "Cache-Control": "no-store, no-cache, must-revalidate",
    "Pragma": "no-cache",
    "Connection": "keep-alive",
    "X-Accel-Buffering": "no",
    "Content-Type": "multipart/x-mixed-replace; boundary=ruptura-frame"
  });
  stream.subscribers.add(res);
  req.on("close", () => stream.subscribers.delete(res));
  res.write("\r\n");
  const now = Date.now();
  const buffered = stream.frameBuffer.filter((entry) => entry.createdAt >= now - Math.max(stream.bufferMs, STREAM_FRAME_BUFFER_MS));
  if (buffered.length > 0) {
    for (const entry of buffered) {
      pushFrameToSubscriber(res, entry.frame, entry.contentType, entry.seq, entry.createdAt);
    }
  } else if (stream.lastFrame) {
    pushFrameToSubscriber(res, stream.lastFrame, stream.lastFrameType, stream.lastFrameSeq, stream.lastFrameAt);
  }
}

function sendHtml(res, status, html) {
  res.writeHead(status, {
    "Access-Control-Allow-Origin": "*",
    "Content-Type": "text/html; charset=utf-8",
    "Content-Length": Buffer.byteLength(html)
  });
  res.end(html);
}

function streamViewerHtml(stream) {
  const data = streamPublic(stream);
  const title = `Ruptura QA Stream ${data.id}`;
  const mjpegUrl = data.mjpegUrl;
  const frameUrl = data.frameUrl;
  const hlsUrl = data.hlsUrl;
  const hlsPlaylistUrl = data.hlsPlaylistUrl || data.hlsUrl;
  const webrtcUrl = data.webrtcUrl;
  const webrtcEmbedUrl = `${webrtcUrl}?controls=false&muted=true&autoplay=true&playsInline=true&disablepictureinpicture=true`;
  const statusUrl = `${data.viewerUrl}?format=json`;
  const aspectRatio = `${Math.max(1, data.streamWidth)} / ${Math.max(1, data.streamHeight)}`;
  return `<!doctype html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${title}</title>
  <style>
    :root{color-scheme:dark}
    *{box-sizing:border-box}
    html,body{margin:0;min-height:100%;background:#050608;color:#e9ffff;font-family:Arial,sans-serif}
    body{display:flex;flex-direction:column}
    header{min-height:48px;display:flex;align-items:center;gap:16px;flex-wrap:wrap;padding:9px 16px;background:#0b1220;border-bottom:1px solid #1f3b48;font-size:13px}
    strong{color:#00ffd5}
    #stage{min-height:calc(100vh - 48px);display:grid;place-items:center;padding:26px;background:radial-gradient(circle at 50% 30%,#16202b 0,#090b0e 62%,#030405 100%)}
    #shell{position:relative;width:min(1180px,94vw,calc((100vh - 124px) * (${aspectRatio})));aspect-ratio:${aspectRatio};display:grid;place-items:center;padding:12px;border:1px solid rgba(0,255,213,.55);border-radius:14px;background:linear-gradient(145deg,rgba(0,255,213,.10),rgba(255,255,255,.025));box-shadow:0 0 0 1px rgba(255,255,255,.06) inset,0 22px 65px rgba(0,0,0,.58),0 0 45px rgba(0,255,213,.10)}
    #screen{position:relative;width:100%;height:100%;overflow:hidden;border-radius:8px;background:#000;box-shadow:0 0 0 1px rgba(255,255,255,.10) inset}
    img,video,iframe{display:block;width:100%;height:100%;border:0;object-fit:contain;background:#000}
    #empty{position:absolute;inset:0;display:grid;place-items:center;color:#fff;text-shadow:0 2px 2px #000;font-weight:700;z-index:2}
    .muted{color:#9fb3c8}
    @media (max-width:700px){header{gap:10px;font-size:12px}#stage{padding:12px}#shell{width:min(98vw,calc((100vh - 76px) * (${aspectRatio})));padding:7px;border-radius:10px}}
  </style>
</head>
<body>
  <header><strong>Ruptura Temporal QA</strong><span>${data.player}</span><span>${data.room || "solo"}</span><span>${data.id}</span><span>${data.streamWidth}x${data.streamHeight} ${data.streamFps}fps</span><span id="status" class="muted">aguardando frame</span></header>
  <main id="stage"><section id="shell"><div id="screen"><div id="empty">Aguardando imagem real do jogo...</div><iframe id="webrtc" title="Ruptura WebRTC Stream" allow="autoplay; fullscreen" src="about:blank"></iframe><video id="video" autoplay muted playsinline controls></video><img id="player" alt="Ruptura QA Stream" src="${mjpegUrl}"></div></section></main>
  <script src="https://cdn.jsdelivr.net/npm/hls.js@1"></script>
  <script>
    const protocol = "${data.protocol}";
    const hlsUrl = "${hlsUrl}";
    const hlsPlaylistUrl = "${hlsPlaylistUrl}";
    const webrtcUrl = "${webrtcEmbedUrl}";
    const statusEl = document.getElementById("status");
    const emptyEl = document.getElementById("empty");
    const img = document.getElementById("player");
    const video = document.getElementById("video");
    const webrtc = document.getElementById("webrtc");
    let lastCount = 0;
    let fallbackTimer = null;
    let usingWebRtc = false;
    function showFallbackHls(message) {
      usingWebRtc = false;
      video.style.display = "none";
      webrtc.style.display = "block";
      webrtc.src = hlsUrl;
      if (message) emptyEl.textContent = message;
    }
    if (protocol === "rtmp-hls") {
      img.style.display = "none";
      video.style.display = "none";
      usingWebRtc = true;
      // MediaMTX exposes the same RTMP path through WebRTC. This is the
      // preferred QA view because HLS buffering is what adds multi-second delay.
      webrtc.src = webrtcUrl;
      const fallbackToHls = setTimeout(() => {
        if (usingWebRtc) showFallbackHls("WebRTC demorou; usando HLS de reserva...");
        startHls();
      }, 4500);
      webrtc.onload = () => {
        clearTimeout(fallbackToHls);
        emptyEl.style.display = "none";
        statusEl.textContent = "${data.streamWidth}x${data.streamHeight} ${data.streamFps}fps alvo | WebRTC baixa latencia";
      };
      function startHls() {
      if (video.canPlayType("application/vnd.apple.mpegurl")) {
        video.src = hlsPlaylistUrl;
      } else if (window.Hls && Hls.isSupported()) {
        const hls = new Hls({
          lowLatencyMode: true,
          liveSyncDuration: 0.55,
          liveMaxLatencyDuration: 1.2,
          maxLiveSyncPlaybackRate: 1.35,
          maxBufferLength: 1.2,
          backBufferLength: 0,
          enableWorker: true
        });
        hls.loadSource(hlsPlaylistUrl);
        hls.attachMedia(video);
      } else {
        emptyEl.textContent = "Navegador sem HLS. Abra no Chrome/Edge atualizado.";
      }
      }
      video.onplaying = () => { emptyEl.style.display = "none"; };
      video.onerror = () => { emptyEl.textContent = "Aguardando publicacao HLS do celular..."; };
    } else {
      webrtc.style.display = "none";
      video.style.display = "none";
    }
    img.onload = () => { emptyEl.style.display = "none"; };
    img.onerror = () => {
      if (fallbackTimer) return;
      fallbackTimer = setInterval(() => {
        img.src = "${frameUrl}?t=" + Date.now();
      }, 350);
    };
    async function tick() {
      try {
        const res = await fetch("${statusUrl}", { cache: "no-store" });
        const data = await res.json();
        const age = data.lastFrameAt ? Math.max(0, ((Date.now() - data.lastFrameAt) / 1000)).toFixed(1) : "-";
        if (data.protocol === "rtmp-hls") {
          if (!usingWebRtc) statusEl.textContent = data.streamWidth + "x" + data.streamHeight + " " + data.streamFps + "fps alvo | HLS reserva";
        } else {
          statusEl.textContent = data.frameCount ? ("envio " + (data.framesPerSecond || 0) + " fps | ultimo " + age + "s | buffer " + (data.bufferMs || 0) + "ms") : "aguardando frame";
        }
        if (data.frameCount && data.frameCount !== lastCount) {
          lastCount = data.frameCount;
          emptyEl.style.display = "none";
        }
      } catch (_error) {
        statusEl.textContent = "reconectando";
      }
    }
    setInterval(tick, 1000);
    tick();
  </script>
</body>
</html>`;
}

function startRoom(ownerName, options = {}) {
  const standby = Boolean(options.standby);
  const port = allocatePort();
  if (!port) {
    throw new Error("no room ports available");
  }

  let code = createCode();
  while (rooms.has(code)) {
    code = createCode();
  }

  const args = [
    "--headless",
    "--path",
    PROJECT_PATH,
    "--",
    "--dedicated-server",
    `--room-code=${code}`,
    `--port=${port}`
  ];
  if (standby) {
    args.push("--warm-standby");
  }
  const child = spawnRoomProcess(args);

  const room = {
    code,
    port,
    ownerName: standby ? "" : (ownerName || "host"),
    roomName: standby ? "" : sanitizeRoomName(options.roomName || "", ownerName),
    passwordHash: standby ? "" : passwordHash(options.password || ""),
    players: standby ? 0 : 1,
    standby,
    createdAt: Date.now(),
    lastSeen: Date.now(),
    child,
    idleTimer: null,
    stopping: false,
    ready: false,
    heartbeatCount: 0,
    lastHeartbeatAt: 0,
    ownerHeartbeatAt: 0,
    ownerWatchdogTimer: null,
    ownerExitBuffer: "",
    events: []
  };
  rooms.set(code, room);
  logRoomEvent(room, standby ? "standby_started" : "room_started", { owner: room.ownerName, port });

  child.stdout.on("data", (chunk) => {
    const text = chunk.toString("utf8");
    if (/ONLINE ROOM|ROOM .*READY|DEDICATED.*READY/i.test(text)) {
      room.ready = true;
    }
    process.stdout.write(`[${code}] ${chunk}`);
    room.ownerExitBuffer = (room.ownerExitBuffer + text).slice(-128);
    if (!room.standby && !room.stopping && /(?:^|\r?\n)ONLINE ROOM OWNER LEFT\r?\n/.test(room.ownerExitBuffer)) {
      stopRoom(code, "owner disconnected", 3000);
    }
  });
  child.stderr.on("data", (chunk) => process.stderr.write(`[${code}] ${chunk}`));
  child.on("error", (error) => {
    clearTimeout(room.idleTimer);
    clearTimeout(room.ownerWatchdogTimer);
    rooms.delete(code);
    console.error(`room ${code}${room.standby ? " standby" : ""} failed to start: ${error.message}`);
    if (room.standby && !room.stopping) {
      scheduleWarmStandbyRefill();
    }
  });
  child.on("exit", (status, signal) => {
    clearTimeout(room.idleTimer);
    clearTimeout(room.ownerWatchdogTimer);
    rooms.delete(code);
    const uptimeMs = Date.now() - room.createdAt;
    const idleForMs = Date.now() - room.lastSeen;
    console.log(`room ${code}${room.standby ? " standby" : ""} exited status=${status} signal=${signal} uptimeMs=${uptimeMs} idleForMs=${idleForMs} stopping=${room.stopping}`);
    if (room.standby && !room.stopping) {
      scheduleWarmStandbyRefill();
    }
  });

  if (!standby) {
    scheduleRoomStop(room);
    scheduleRoomOwnerWatchdog(room);
  }
  console.log(`room ${code}${standby ? " warmed" : " started"} on ${ROOM_HOST}:${port}`);
  return room;
}

function scheduleRoomStop(room) {
  clearTimeout(room.idleTimer);
  const delayMs = Math.max(5000, room.lastSeen + ROOM_IDLE_MS - Date.now());
  room.idleTimer = setTimeout(() => {
    stopRoom(room.code, "idle timeout");
  }, delayMs);
}

function stopRoom(code, reason, graceMs = 0) {
  const room = rooms.get(code);
  if (!room) {
    return false;
  }
  const uptimeMs = Date.now() - room.createdAt;
  const idleForMs = Date.now() - room.lastSeen;
  logRoomEvent(room, "stopping", { reason, uptimeMs, idleForMs, players: room.players });
  console.log(`stopping room ${code}: ${reason} players=${room.players} uptimeMs=${uptimeMs} idleForMs=${idleForMs}`);
  room.stopping = true;
  clearTimeout(room.idleTimer);
  clearTimeout(room.ownerWatchdogTimer);
  rooms.delete(code);
  let exited = false;
  room.child.once("exit", () => {
    exited = true;
  });
  if (graceMs > 0) {
    setTimeout(() => {
      if (!exited) room.child.kill("SIGTERM");
    }, graceMs).unref();
  } else {
    room.child.kill("SIGTERM");
  }
  setTimeout(() => {
    if (!exited) {
      room.child.kill("SIGKILL");
    }
  }, graceMs + 5000).unref();
  return true;
}

function warmStandbyRooms() {
  return Array.from(rooms.values()).filter((room) => room.standby && room.players === 0 && roomIsReady(room));
}

function standbyRooms() {
  return Array.from(rooms.values()).filter((room) => room.standby && room.players === 0);
}

function activeRooms() {
  return Array.from(rooms.values()).filter((room) => !room.standby);
}

function scheduleWarmStandbyRefill() {
  if (WARM_STANDBY_ROOMS <= 0 || warmRefillTimer) {
    return;
  }
  warmRefillTimer = setTimeout(() => {
    warmRefillTimer = null;
    ensureWarmStandby();
  }, WARM_STANDBY_REFILL_MS);
  warmRefillTimer.unref();
}

function ensureWarmStandby() {
  if (WARM_STANDBY_ROOMS <= 0) {
    return;
  }
  let missing = WARM_STANDBY_ROOMS - standbyRooms().length;
  while (missing > 0) {
    try {
      startRoom("", { standby: true });
    } catch (error) {
      console.error(`failed to warm standby room: ${error.message}`);
      break;
    }
    missing -= 1;
  }
}

function claimWarmStandby(ownerName, options = {}) {
  const room = warmStandbyRooms().sort((left, right) => left.createdAt - right.createdAt)[0];
  if (!room) {
    return null;
  }
  room.standby = false;
  room.ownerName = ownerName || "host";
  room.roomName = sanitizeRoomName(options.roomName || "", room.ownerName);
  room.passwordHash = passwordHash(options.password || "");
  room.players = 1;
  room.createdAt = Date.now();
  room.lastSeen = Date.now();
  room.heartbeatCount = 0;
  room.lastHeartbeatAt = 0;
  room.ownerHeartbeatAt = 0;
  scheduleRoomStop(room);
  scheduleRoomOwnerWatchdog(room);
  logRoomEvent(room, "standby_claimed", { owner: room.ownerName, port: room.port });
  console.log(`room ${room.code} claimed from warm standby by ${room.ownerName}`);
  scheduleWarmStandbyRefill();
  return room;
}

function availableRoom() {
  const candidates = activeRooms()
    .filter((room) => room.players < MAX_PLAYERS && !room.passwordHash && roomOwnerIsJoinable(room))
    .sort((left, right) => right.createdAt - left.createdAt);
  if (candidates.length === 0) {
    return null;
  }
  return reserveRoom(candidates[0]);
}

function listAvailableRooms() {
  return activeRooms()
    .filter((room) => room.players < MAX_PLAYERS && roomOwnerIsJoinable(room))
    .sort((left, right) => right.createdAt - left.createdAt)
    .map(roomPublic);
}

function reserveRoom(room, payload = {}) {
  if (!room || room.players >= MAX_PLAYERS || !roomOwnerIsJoinable(room)) {
    return null;
  }
  if (!roomPasswordMatches(room, payload.password || "")) {
    return null;
  }
  room.players += 1;
  touchRoom(room, "player_joined", { players: room.players });
  return room;
}

function roomByCode(code) {
  return rooms.get(String(code || "").toUpperCase()) || null;
}

function escapeHtml(value) {
  return String(value ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function safeNumber(value, fallback = 0) {
  const number = Number(value);
  return Number.isFinite(number) ? number : fallback;
}

function loadLeaderboardStore() {
  try {
    if (!fs.existsSync(LEADERBOARD_PATH)) {
      return { runs: [], profiles: {} };
    }
    const parsed = JSON.parse(fs.readFileSync(LEADERBOARD_PATH, "utf8"));
    return {
      runs: Array.isArray(parsed.runs) ? parsed.runs : [],
      profiles: parsed.profiles && typeof parsed.profiles === "object" ? parsed.profiles : {}
    };
  } catch (error) {
    console.error(`failed to read leaderboard: ${error.message}`);
    return { runs: [], profiles: {} };
  }
}

function saveLeaderboardStore(store) {
  fs.mkdirSync(path.dirname(LEADERBOARD_PATH), { recursive: true });
  fs.writeFileSync(LEADERBOARD_PATH, JSON.stringify(store, null, 2));
}

function defaultPlayerProgressStore() {
  return { schemaVersion: PLAYER_PROGRESS_SCHEMA_VERSION, identities: {}, recoveryIndex: {} };
}

function parsePlayerProgressStore(filePath) {
  const parsed = JSON.parse(fs.readFileSync(filePath, "utf8"));
  if (!parsed || typeof parsed !== "object" || !parsed.identities || typeof parsed.identities !== "object" || !parsed.recoveryIndex || typeof parsed.recoveryIndex !== "object") {
    throw new Error("invalid progress store shape");
  }
  const schemaVersion = Math.floor(Number(parsed.schemaVersion) || 0);
  if (schemaVersion < 1 || schemaVersion > PLAYER_PROGRESS_SCHEMA_VERSION) {
    throw new Error(`unsupported progress store schema ${schemaVersion}`);
  }
  return { schemaVersion: PLAYER_PROGRESS_SCHEMA_VERSION, identities: parsed.identities, recoveryIndex: parsed.recoveryIndex };
}

function loadPlayerProgressStore() {
  const backupPath = `${PLAYER_PROGRESS_PATH}.bak`;
  if (!fs.existsSync(PLAYER_PROGRESS_PATH) && !fs.existsSync(backupPath)) {
    playerProgressStoreState = { mode: "healthy", error: "" };
    return defaultPlayerProgressStore();
  }
  try {
    const store = parsePlayerProgressStore(PLAYER_PROGRESS_PATH);
    playerProgressStoreState = { mode: "healthy", error: "" };
    return store;
  } catch (primaryError) {
    try {
      const backup = parsePlayerProgressStore(backupPath);
      playerProgressStoreState = { mode: "recovered_backup", error: String(primaryError.message || primaryError).slice(0, 160) };
      console.error("player progress primary store is unreadable; using verified backup in protected recovery mode");
      return backup;
    } catch (_backupError) {
      playerProgressStoreState = { mode: "protected_read_only", error: String(primaryError.message || primaryError).slice(0, 160) };
      console.error("player progress store and backup are unreadable; refusing writes until restore");
      return null;
    }
  }
}

function savePlayerProgressStore(store) {
  if (!store || playerProgressStoreState.mode === "protected_read_only") return false;
  const directory = path.dirname(PLAYER_PROGRESS_PATH);
  const tempPath = path.join(directory, `.${path.basename(PLAYER_PROGRESS_PATH)}.${process.pid}.${crypto.randomBytes(6).toString("hex")}.tmp`);
  const backupPath = `${PLAYER_PROGRESS_PATH}.bak`;
  fs.mkdirSync(directory, { recursive: true });
  try {
    if (playerProgressStoreState.mode === "healthy" && fs.existsSync(PLAYER_PROGRESS_PATH)) fs.copyFileSync(PLAYER_PROGRESS_PATH, backupPath);
    const descriptor = fs.openSync(tempPath, "w", 0o600);
    try {
      fs.writeFileSync(descriptor, JSON.stringify({ ...store, schemaVersion: PLAYER_PROGRESS_SCHEMA_VERSION }, null, 2), "utf8");
      fs.fsyncSync(descriptor);
    } finally {
      fs.closeSync(descriptor);
    }
    fs.renameSync(tempPath, PLAYER_PROGRESS_PATH);
    playerProgressStoreState = { mode: "healthy", error: "" };
    return true;
  } catch (error) {
    try { if (fs.existsSync(tempPath)) fs.unlinkSync(tempPath); } catch (_) {}
    console.error(`failed to save player progress atomically: ${error.message}`);
    playerProgressStoreState = { mode: "protected_read_only", error: String(error.message || error).slice(0, 160) };
    return false;
  }
}

function sha256Hex(value) {
  return crypto.createHash("sha256").update(String(value)).digest("hex");
}

function randomToken(prefix, bytes = 18) {
  return `${prefix}_${crypto.randomBytes(bytes).toString("hex")}`;
}

function recoveryCode() {
  const compact = crypto.randomBytes(16).toString("hex").toUpperCase();
  return compact.match(/.{1,4}/g).join("-");
}

function cleanRecoveryCode(value) {
  return String(value || "").replace(/[^A-Za-z0-9]/g, "").toUpperCase().slice(0, 64);
}

function cleanProgressString(value, limit = 96) {
  return String(value || "").replace(/[^A-Za-z0-9_.-]/g, "").slice(0, limit);
}

const PLAYER_PROGRESS_ALWAYS_CARDS = [
  "Speed Boost", "Porcao", "Disparo crescente", "Tempestade", "Roubo de Vida",
  "Speed Atack", "Teleporte", "Defesa", "Sorte", "orbita_coletora"
];
const PLAYER_PROGRESS_ALWAYS_MANIFESTATIONS = ["eletrica"];
// 04/12: o jogo comeca sem espectro; a Impulsiva e o primeiro desafio.
const PLAYER_PROGRESS_ALWAYS_SPECTERS = [];
const PLAYER_PROGRESS_RULES = {
  cards: {
    "Trembo": { metric: "survive_seconds", target: 1800 },
    "Petro": { metric: "survive_seconds", target: 1200 },
    "Poison": { metric: "enemy_kills", target: 180 },
    "Coletora": { metric: "enemy_kills", target: 280 },
    "Mercenaria": { metric: "enemy_kills", target: 420 },
    "devorador_destinos": { metric: "boss_kills", target: 2 },
    "escolha_adiada": { metric: "shop_rerolls", target: 18, all: [{ metric: "shop_purchases", target: 12 }] },
    "tregua": { metric: "survive_seconds", target: 1500 },
    "cinzas": { metric: "shop_purchases", target: 30, all: [{ metric: "survive_seconds", target: 900 }] },
    "reserva_pulso": { metric: "healing_events", target: 24, all: [{ metric: "survive_seconds", target: 900 }] },
    "casulo_reativo": { metric: "damage_taken_events", target: 45, all: [{ metric: "phase_reached", target: 2 }] },
    "passagem_intangivel": { metric: "teleports_used", target: 90, all: [{ metric: "survive_seconds", target: 900 }] },
    "ancora_vital": { metric: "damage_taken_events", target: 65, all: [{ metric: "phase_reached", target: 2 }] },
    "inercia_cronal": { metric: "damage_taken_events", target: 80 },
    "leitura_instante": { metric: "survive_seconds", target: 1800 },
    "margem_segura": { metric: "phase_reached", target: 3 },
    "moeda_estavel": { metric: "shop_purchases", target: 18 },
    "pacto_possibilidades": { metric: "unique_cards_bought", target: 18 },
    "solo_consolidado": { metric: "phase_reached", target: 3 },
    "rastro_previsto": { metric: "teleports_used", target: 140 },
    "rebate_temporal": { metric: "shots_fired", target: 750 },
    "impulso_instavel": { metric: "abilities_used", target: 140 },
    "eco_colateral": { metric: "enemy_kills", target: 520 },
    "zona_repetida": { metric: "survive_seconds", target: 2400 },
    "folego_final": { metric: "enemy_kills", target: 650 },
    "margem_sangrenta": { metric: "damage_taken_events", target: 105 },
    "ressonancia_vital": { metric: "abilities_used", target: 220 },
    "intervalo_fraturado": { metric: "abilities_used", target: 280 },
    "nucleo_revigorante": { metric: "healing_events", target: 45 },
    "limiar_de_ruina": { metric: "enemy_kills", target: 760 },
    "estase_reparadora": { metric: "stationary_seconds", target: 240, all: [{ metric: "survive_seconds", target: 1200 }] },
    "egide_hemofaga": { metric: "healing_events", target: 70 },
    "fratura_cronal": { metric: "boss_kills", target: 2 },
    "pulso_desestabilizador": { metric: "boss_kills", target: 2 },
    "pressao_cerco": { metric: "boss_kills", target: 2 },
    "choque_fontes": { metric: "boss_kills", target: 3 },
    "ferrolho_ruptura": { metric: "boss_kills", target: 3 },
    "limiar_colapso": { metric: "boss_kills", target: 3 },
    "desvio_probabilidade": { metric: "damage_taken_events", target: 140 },
    "ponto_cego": { metric: "teleports_used", target: 220 },
    "mandamento_ruptura": { metric: "boss_kills", target: 4 },
    "carta_zero": { metric: "unique_cards_bought", target: 26 },
    "necrocronismo": { metric: "enemy_kills", target: 980 },
    "coracao_antimateria": { metric: "boss_kills", target: 4 },
    "cofre_excesso": { metric: "boss_kills", target: 4 }
  },
	manifestations: {
		lacerante: { metric: "enemy_kills", target: 250 },
		// 04/12: Pai-Rato, Capitao e desvios na Sapopeia (melhor partida).
		prismatica: { metric: "sapopeia_dodges", target: 20 },
		parasitica: { metric: "pai_rato_kills", target: 1 },
		gravitante: { metric: "capitao_kills", target: 1 }
  },
  specters: {
    impulsiva: { metric: "kill_streak_no_damage", target: 12 },
    racional: { metric: "stationary_seconds", target: 150, all: [{ metric: "survive_seconds", target: 900 }] },
    devota: { metric: "healing_events", target: 25 },
    vanguarda: { metric: "damage_taken_events", target: 45, all: [{ metric: "phase_reached", target: 2 }] },
    insana: { metric: "shots_fired", target: 650 },
    voraz: { metric: "capitao_kills", target: 1 },
    nula: { metric: "survive_seconds", target: 1800 },
    abissal: { metric: "phase_reached", target: 6 },
    profetica: { metric: "boss_kills", target: 2 },
    sanguinaria: { metric: "damage_taken_events", target: 70 },
    crepuscular: { metric: "phase_reached", target: 4 },
    peregrino: { metric: "phase_reached", target: 3 },
    equilibrista: { metric: "survive_seconds", target: 2400 },
    avarento: { metric: "points_held", target: 8000 },
    oportunista: { metric: "abilities_used", target: 220 }
  }
};
const PLAYER_PROGRESS_KNOWN_SPECTERS = new Set([
  ...PLAYER_PROGRESS_ALWAYS_SPECTERS,
  ...Object.keys(PLAYER_PROGRESS_RULES.specters)
]);

function newPlayerProgressIdentity(payload = {}) {
  const recovery = recoveryCode();
  const now = Date.now();
  return {
    playerId: randomToken("rtp", 12),
    nickname: String(payload.nickname || "").trim().slice(0, 32),
    previousProfileIds: cleanProgressString(payload.profile_id, 64) ? [cleanProgressString(payload.profile_id, 64)] : [],
    tokenHash: "",
    // The displayed recovery code is grouped for readability. Persist its
    // canonical form so claiming works whether the player enters separators
    // or not.
    recoveryHash: sha256Hex(cleanRecoveryCode(recovery)),
    recoveryCode: recovery,
    createdAt: new Date(now).toISOString(),
    updatedAt: new Date(now).toISOString(),
    progress: {},
    unlocked: { cards: [], manifestations: [], specters: [] },
    specterLevels: {},
    spectralCoins: 0,
    appliedEvents: {},
    lastEventSequenceByDevice: {}
  };
}

function defaultProgressSnapshot(identity) {
  const unlocked = recomputePlayerUnlocks(identity.progress || {});
  return {
    schema_version: PLAYER_PROGRESS_SCHEMA_VERSION,
    version: Math.max(1, Math.floor(Number(identity.version || 1))),
    player_id: identity.playerId,
    progress: identity.progress || {},
    unlocked: Array.from(new Set([...(identity.unlocked && identity.unlocked.cards || []), ...unlocked.cards])).sort(),
    unlocked_manifestations: Array.from(new Set([...(identity.unlocked && identity.unlocked.manifestations || []), ...unlocked.manifestations])).sort(),
    unlocked_specters: Array.from(new Set([...(identity.unlocked && identity.unlocked.specters || []), ...unlocked.specters])).sort(),
    specter_levels: identity.specterLevels || {},
    spectral_coins: Math.max(0, Math.floor(Number(identity.spectralCoins) || 0)),
    updated_at: identity.updatedAt || new Date().toISOString()
  };
}

function ruleComplete(rule, progress) {
  if (!rule || typeof rule !== "object") return false;
  if (safeNumber(progress[rule.metric]) < safeNumber(rule.target)) return false;
  const all = Array.isArray(rule.all) ? rule.all : [];
  for (const extra of all) {
    if (safeNumber(progress[extra.metric]) < safeNumber(extra.target)) return false;
  }
  return true;
}

// Desbloqueio ja conquistado nunca volta a trancar quando uma regra muda:
// o conjunto anterior (previous) entra na uniao.
function recomputePlayerUnlocks(progress, previous = {}) {
  const kept = previous && typeof previous === "object" ? previous : {};
  const cards = new Set([...PLAYER_PROGRESS_ALWAYS_CARDS, ...(Array.isArray(kept.cards) ? kept.cards : [])]);
  const manifestations = new Set([...PLAYER_PROGRESS_ALWAYS_MANIFESTATIONS, ...(Array.isArray(kept.manifestations) ? kept.manifestations : [])]);
  const specters = new Set([...PLAYER_PROGRESS_ALWAYS_SPECTERS, ...(Array.isArray(kept.specters) ? kept.specters : [])]);
  for (const [key, rule] of Object.entries(PLAYER_PROGRESS_RULES.cards)) if (ruleComplete(rule, progress)) cards.add(key);
  for (const [key, rule] of Object.entries(PLAYER_PROGRESS_RULES.manifestations)) if (ruleComplete(rule, progress)) manifestations.add(key);
  for (const [key, rule] of Object.entries(PLAYER_PROGRESS_RULES.specters)) if (ruleComplete(rule, progress)) specters.add(key);
  return { cards: Array.from(cards).sort(), manifestations: Array.from(manifestations).sort(), specters: Array.from(specters).sort() };
}

function issueIdentityToken(identity) {
  const token = randomToken("rtt", 24);
  identity.tokenHash = sha256Hex(token);
  identity.updatedAt = new Date().toISOString();
  return token;
}

function constantTimeDigestEquals(left, right) {
  const a = Buffer.from(String(left || ""), "hex");
  const b = Buffer.from(String(right || ""), "hex");
  return a.length === b.length && a.length > 0 && crypto.timingSafeEqual(a, b);
}

function authenticatePlayerProgress(store, playerId, authToken) {
  const id = cleanProgressString(playerId, 64);
  const identity = id ? store.identities[id] : null;
  if (!identity || !authToken || !constantTimeDigestEquals(sha256Hex(authToken), identity.tokenHash)) {
    return null;
  }
  return identity;
}

function findIdentityByRecovery(store, recovery) {
  const hash = sha256Hex(cleanRecoveryCode(recovery));
  const playerId = store.recoveryIndex[hash];
  return playerId ? store.identities[playerId] : null;
}

function progressRateAllowed(ip, identityId, action, cost = 1) {
  const now = Date.now();
  const limits = { create: PLAYER_PROGRESS_CREATE_LIMIT, claim: PLAYER_PROGRESS_CLAIM_LIMIT, events_ip: PLAYER_PROGRESS_EVENTS_IP_LIMIT, events_identity: PLAYER_PROGRESS_EVENTS_IDENTITY_LIMIT };
  const key = `${action}:${identityId || ip || "unknown"}`;
  const previous = playerProgressRateBuckets.get(key) || { startedAt: now, count: 0 };
  const bucket = now - previous.startedAt >= PLAYER_PROGRESS_RATE_WINDOW_MS ? { startedAt: now, count: 0 } : previous;
  bucket.count += Math.max(1, Math.floor(cost));
  playerProgressRateBuckets.set(key, bucket);
  if (playerProgressRateBuckets.size > 4000) for (const [entry, state] of playerProgressRateBuckets) if (now - state.startedAt >= PLAYER_PROGRESS_RATE_WINDOW_MS) playerProgressRateBuckets.delete(entry);
  return { allowed: bucket.count <= (limits[action] || 1), retryAfterSeconds: Math.max(1, Math.ceil((PLAYER_PROGRESS_RATE_WINDOW_MS - (now - bucket.startedAt)) / 1000)) };
}

function progressStoreUnavailable(res) {
  sendJson(res, 503, { ok: false, error: "progress temporarily unavailable" });
}

function metricLimit(metric, maxMode) {
  if (maxMode) {
    if (metric === "survive_seconds") return 21600;
    if (metric === "phase_reached") return 16;
    if (metric === "unique_cards_bought") return 128;
    if (metric === "sapopeia_dodges") return 400;
    if (metric === "kill_streak_no_damage") return 20000;
    if (metric === "points_held") return 1000000000;
    return 0;
  }
  return {
    enemy_kills: 20000,
    boss_kills: 32,
    pai_rato_kills: 32,
    capitao_kills: 32,
    umbra_victories: 1,
    shop_purchases: 200,
    shop_rerolls: 400,
    stationary_seconds: 20,
    shots_fired: 5000,
    teleports_used: 800,
    abilities_used: 1000,
    healing_events: 300,
    damage_taken_events: 500
  }[metric] || 0;
}

function knownProgressMetric(metric) {
  if (metric === "umbra_victories") return true;
  for (const group of Object.values(PLAYER_PROGRESS_RULES)) {
    for (const rule of Object.values(group)) {
      if (rule.metric === metric) return true;
      for (const extra of Array.isArray(rule.all) ? rule.all : []) {
        if (extra.metric === metric) return true;
      }
    }
  }
  return false;
}

function applyPlayerProgressEvent(identity, event) {
  if (!event || typeof event !== "object") return { ok: false, reason: "event_not_object" };
  const schemaVersion = Math.floor(Number(event.schema_version) || 0);
  const eventVersion = Math.floor(Number(event.event_version) || 0);
  if (![1, PLAYER_PROGRESS_SCHEMA_VERSION].includes(schemaVersion)) return { ok: false, reason: "schema_mismatch", permanent: true };
  if (![1, PLAYER_PROGRESS_EVENT_VERSION].includes(eventVersion)) return { ok: false, reason: "event_version_mismatch", permanent: true };
  const eventId = cleanProgressString(event.event_id, 128);
  if (!eventId) return { ok: false, reason: "missing_event_id", permanent: true };
  identity.appliedEvents = identity.appliedEvents && typeof identity.appliedEvents === "object" ? identity.appliedEvents : {};
  if (identity.appliedEvents[eventId]) return { ok: true, duplicate: true, eventId };
  const deviceId = cleanProgressString(event.device_id, 64);
  const clientSequence = Math.max(0, Math.floor(safeNumber(event.client_sequence)));
  if (eventVersion >= 2) {
    identity.lastEventSequenceByDevice = identity.lastEventSequenceByDevice && typeof identity.lastEventSequenceByDevice === "object" ? identity.lastEventSequenceByDevice : {};
    const previousSequence = Math.max(0, Math.floor(safeNumber(identity.lastEventSequenceByDevice[deviceId])));
    if (!deviceId || clientSequence !== previousSequence + 1) return { ok: false, reason: "event_sequence_mismatch", eventId, permanent: true };
  }
  const type = String(event.type || "");
  if (type === "unlock_progress") {
    const metric = cleanProgressString(event.metric, 64);
    const maxMode = Boolean(event.max_mode);
    const amount = Math.max(0, safeNumber(event.amount));
    const limit = metricLimit(metric, maxMode);
    if (!knownProgressMetric(metric) || amount <= 0 || amount > limit) return { ok: false, reason: "invalid_metric_amount", eventId, permanent: true };
    identity.progress = identity.progress && typeof identity.progress === "object" ? identity.progress : {};
    const current = Math.max(0, safeNumber(identity.progress[metric]));
    identity.progress[metric] = maxMode ? Math.max(current, amount) : current + amount;
  } else if (type === "spectral_core") {
    const amount = Math.max(0, Math.floor(safeNumber(event.amount)));
    if (amount <= 0 || amount > 50) return { ok: false, reason: "invalid_spectral_core", eventId, permanent: true };
    identity.spectralCoins = Math.max(0, Math.floor(safeNumber(identity.spectralCoins))) + amount;
  } else if (type === "specter_upgrade") {
    const key = cleanProgressString(event.specter_key, 64);
    const targetLevel = Math.max(1, Math.floor(safeNumber(event.target_level)));
    const cost = Math.max(0, Math.floor(safeNumber(event.cost)));
    identity.specterLevels = identity.specterLevels && typeof identity.specterLevels === "object" ? identity.specterLevels : {};
    const currentLevel = Math.max(1, Math.floor(safeNumber(identity.specterLevels[key], 1)));
    if (!PLAYER_PROGRESS_KNOWN_SPECTERS.has(key) || targetLevel !== currentLevel + 1 || targetLevel > 10 || cost < 0) {
      return { ok: false, reason: "invalid_specter_upgrade", eventId, permanent: true };
    }
    if (Math.max(0, Math.floor(safeNumber(identity.spectralCoins))) < cost) {
      return { ok: false, reason: "insufficient_spectral_coins", eventId, permanent: true };
    }
    identity.spectralCoins = Math.max(0, Math.floor(safeNumber(identity.spectralCoins))) - cost;
    identity.specterLevels[key] = targetLevel;
  } else {
    return { ok: false, reason: "unknown_event_type", eventId, permanent: true };
  }
  identity.appliedEvents[eventId] = new Date().toISOString();
  if (eventVersion >= 2) identity.lastEventSequenceByDevice[deviceId] = clientSequence;
  identity.version = Math.max(1, Math.floor(safeNumber(identity.version, 1))) + 1;
  identity.updatedAt = new Date().toISOString();
  identity.unlocked = recomputePlayerUnlocks(identity.progress || {}, identity.unlocked);
  return { ok: true, eventId };
}

function defaultSecurityStore() {
  return { ips: {}, sessions: {}, audit: [] };
}

function loadSecurityStore() {
  try {
    if (!fs.existsSync(RUN_SECURITY_PATH)) {
      return defaultSecurityStore();
    }
    const parsed = JSON.parse(fs.readFileSync(RUN_SECURITY_PATH, "utf8"));
    return {
      ips: parsed.ips && typeof parsed.ips === "object" ? parsed.ips : {},
      sessions: parsed.sessions && typeof parsed.sessions === "object" ? parsed.sessions : {},
      audit: Array.isArray(parsed.audit) ? parsed.audit : []
    };
  } catch (error) {
    console.error(`failed to read ranking security store: ${error.message}`);
    return defaultSecurityStore();
  }
}

function cleanupSecurityStore(store, now = Date.now()) {
  store.sessions = store.sessions && typeof store.sessions === "object" ? store.sessions : {};
  for (const [id, session] of Object.entries(store.sessions)) {
    const createdAt = Number(session && session.createdAt) || 0;
    const endedAt = Number(session && session.endedAt) || 0;
    if (!createdAt || now - createdAt > RUN_SESSION_TTL_MS || (endedAt && now - endedAt > RUN_SECURITY_WINDOW_MS)) {
      delete store.sessions[id];
    }
  }
}

function saveSecurityStore(store) {
  fs.mkdirSync(path.dirname(RUN_SECURITY_PATH), { recursive: true });
  fs.writeFileSync(RUN_SECURITY_PATH, JSON.stringify(store, null, 2));
}

function clientIp(req) {
  const forwarded = String(req.headers["x-forwarded-for"] || "").split(",")[0].trim();
  const raw = forwarded || req.socket && req.socket.remoteAddress || "unknown";
  return raw.replace(/^::ffff:/, "").slice(0, 64);
}

function securityIpState(store, ip) {
  const key = String(ip || "unknown").slice(0, 64);
  if (!store.ips[key] || typeof store.ips[key] !== "object") {
    store.ips[key] = {
      strikes: 0,
      reports: [],
      blockedUntil: 0,
      lastReason: "",
      lastSeen: 0
    };
  }
  return store.ips[key];
}

function cleanSecurityWindow(state, now = Date.now()) {
  state.reports = Array.isArray(state.reports) ? state.reports.filter((stamp) => now - Number(stamp) <= RUN_SECURITY_WINDOW_MS) : [];
}

function isSecurityBlocked(ip) {
  const store = loadSecurityStore();
  const state = securityIpState(store, ip);
  const now = Date.now();
  if (Number(state.blockedUntil) > now) {
    return { blocked: true, retryAfterSeconds: Math.ceil((Number(state.blockedUntil) - now) / 1000) };
  }
  if (Number(state.blockedUntil) > 0) {
    state.blockedUntil = 0;
    saveSecurityStore(store);
  }
  return { blocked: false, retryAfterSeconds: 0 };
}

function registerRunReportAttempt(ip) {
  const store = loadSecurityStore();
  const state = securityIpState(store, ip);
  const now = Date.now();
  cleanSecurityWindow(state, now);
  state.reports.push(now);
  state.lastSeen = now;
  let limited = false;
  if (state.reports.length > RUN_SECURITY_MAX_REPORTS_PER_WINDOW) {
    limited = true;
    state.strikes = Math.max(Number(state.strikes) || 0, RUN_SECURITY_BLOCK_THRESHOLD);
    state.lastReason = "run_report_rate_limit";
    state.blockedUntil = Math.max(Number(state.blockedUntil) || 0, now + RUN_SECURITY_BLOCK_MS);
  }
  saveSecurityStore(store);
  return { limited, retryAfterSeconds: limited ? Math.ceil((Number(state.blockedUntil) - now) / 1000) : 0 };
}

function recordSecurityStrike(ip, reasons, context = {}) {
  const store = loadSecurityStore();
  cleanupSecurityStore(store);
  const state = securityIpState(store, ip);
  const now = Date.now();
  cleanSecurityWindow(state, now);
  const reasonList = Array.isArray(reasons) && reasons.length ? reasons.map(String).slice(0, 16) : ["suspicious_run_report"];
  const severity = reasonList.some((reason) => (
    reason.includes("signature")
    || reason.includes("protocol")
    || reason.includes("clock")
    || reason.includes("payload")
    || reason.includes("rate")
  )) ? 2 : 1;
  state.strikes = Math.max(0, Math.floor(Number(state.strikes) || 0)) + severity;
  state.lastSeen = now;
  state.lastReason = reasonList.join(",");
  if (state.strikes >= RUN_SECURITY_BLOCK_THRESHOLD) {
    const multiplier = Math.min(6, Math.max(1, state.strikes - RUN_SECURITY_BLOCK_THRESHOLD + 1));
    state.blockedUntil = Math.max(Number(state.blockedUntil) || 0, now + RUN_SECURITY_BLOCK_MS * multiplier);
  }
  store.audit.unshift({
    at: new Date(now).toISOString(),
    ip: String(ip || "unknown").slice(0, 64),
    reasons: reasonList,
    severity,
    strikes: state.strikes,
    blockedUntil: state.blockedUntil || 0,
    player: String(context.player || "").slice(0, 32),
    profileId: String(context.profileId || context.profile_id || "").slice(0, 64),
    version: String(context.version || "").slice(0, 24),
    versionCode: Math.max(0, Math.floor(safeNumber(context.versionCode || context.version_code))),
    score: Math.max(0, Math.floor(safeNumber(context.score || context.leaderboard_score)))
  });
  store.audit = store.audit.slice(0, RUN_SECURITY_AUDIT_LIMIT);
  saveSecurityStore(store);
  console.warn(`ranking security strike ip=${ip} reasons=${reasonList.join(",")} strikes=${state.strikes}`);
  return state;
}

function sessionTokenHash(token) {
  return crypto.createHash("sha256").update(String(token || "")).digest("hex");
}

function normalizeSessionMetrics(payload) {
  const stats = payload && payload.player_stats && typeof payload.player_stats === "object" ? payload.player_stats : {};
  const scaling = payload && payload.enemy_scaling && typeof payload.enemy_scaling === "object" ? payload.enemy_scaling : {};
  return {
    duration: Math.max(0, Math.floor(safeNumber(payload && payload.duration_seconds))),
    phase: Math.max(0, Math.floor(safeNumber(payload && payload.phase))),
    kills: Math.max(0, Math.floor(safeNumber(payload && payload.kills))),
    pointsEarned: Math.max(0, Math.floor(safeNumber(payload && payload.points_earned))),
    pointsSpent: Math.max(0, Math.floor(safeNumber(payload && payload.points_spent))),
    cardsTotal: Math.max(0, Math.floor(safeNumber(payload && payload.cards_total))),
    bossDamage: Math.max(0, Math.floor(safeNumber(payload && payload.boss_damage_total))),
    enemyDamage: Math.max(0, Math.floor(safeNumber(payload && payload.enemy_damage_total))),
    damageTaken: Math.max(0, Math.floor(safeNumber(payload && payload.damage_taken_total))),
    scoreCurrent: Math.max(0, Math.floor(safeNumber(payload && payload.score_current))),
    scoreTotal: Math.max(0, Math.floor(safeNumber(payload && payload.score_total))),
    hp: Math.max(0, safeNumber(stats.hp)),
    hpMax: Math.max(0, safeNumber(stats.hp_max)),
    damage: Math.max(0, safeNumber(payload && payload.base_damage_end)),
    defense: Math.max(0, safeNumber(stats.defense)),
    critChance: Math.max(0, safeNumber(stats.crit_chance)),
    attackInterval: Math.max(0, safeNumber(stats.attack_interval)),
    speed: Math.max(0, safeNumber(stats.speed)),
    enemyBaseHp: Math.max(0, safeNumber(scaling.base_hp)),
    enemyLimit: Math.max(0, Math.floor(safeNumber(scaling.limit))),
    enemySpeed: Math.max(0, safeNumber(scaling.base_speed)),
    enemyCloseDamage: Math.max(0, safeNumber(scaling.close_damage)),
    enemyFarDamage: Math.max(0, safeNumber(scaling.far_damage))
  };
}

function timelinePointFromMetrics(metrics, source = "checkpoint") {
  return {
    source,
    duration: Math.max(0, Math.floor(safeNumber(metrics && metrics.duration))),
    phase: Math.max(0, Math.floor(safeNumber(metrics && metrics.phase))),
    kills: Math.max(0, Math.floor(safeNumber(metrics && metrics.kills))),
    pointsEarned: Math.max(0, Math.floor(safeNumber(metrics && metrics.pointsEarned))),
    pointsSpent: Math.max(0, Math.floor(safeNumber(metrics && metrics.pointsSpent))),
    scoreCurrent: Math.max(0, Math.floor(safeNumber(metrics && metrics.scoreCurrent))),
    scoreTotal: Math.max(0, Math.floor(safeNumber(metrics && metrics.scoreTotal))),
    cardsTotal: Math.max(0, Math.floor(safeNumber(metrics && metrics.cardsTotal))),
    bossDamage: Math.max(0, Math.floor(safeNumber(metrics && metrics.bossDamage))),
    enemyDamage: Math.max(0, Math.floor(safeNumber(metrics && metrics.enemyDamage))),
    damageTaken: Math.max(0, Math.floor(safeNumber(metrics && metrics.damageTaken))),
    hp: Math.max(0, safeNumber(metrics && metrics.hp)),
    hpMax: Math.max(0, safeNumber(metrics && metrics.hpMax)),
    damage: Math.max(0, safeNumber(metrics && metrics.damage)),
    defense: Math.max(0, safeNumber(metrics && metrics.defense)),
    critChance: Math.max(0, safeNumber(metrics && metrics.critChance)),
    attackInterval: Math.max(0, safeNumber(metrics && metrics.attackInterval)),
    speed: Math.max(0, safeNumber(metrics && metrics.speed)),
    enemyBaseHp: Math.max(0, safeNumber(metrics && metrics.enemyBaseHp)),
    enemyLimit: Math.max(0, Math.floor(safeNumber(metrics && metrics.enemyLimit))),
    enemySpeed: Math.max(0, safeNumber(metrics && metrics.enemySpeed)),
    enemyCloseDamage: Math.max(0, safeNumber(metrics && metrics.enemyCloseDamage)),
    enemyFarDamage: Math.max(0, safeNumber(metrics && metrics.enemyFarDamage))
  };
}

function createRunSession(ip, payload) {
  const store = loadSecurityStore();
  const now = Date.now();
  cleanupSecurityStore(store, now);
  const versionCode = Math.max(0, Math.floor(safeNumber(payload.version_code)));
  const sessionId = crypto.randomBytes(12).toString("hex");
  const token = crypto.randomBytes(32).toString("hex");
  const metrics = normalizeSessionMetrics(payload);
  store.sessions[sessionId] = {
    id: sessionId,
    tokenHash: sessionTokenHash(token),
    ip: String(ip || "unknown").slice(0, 64),
    createdAt: now,
    lastAt: now,
    endedAt: 0,
    player: String(payload.player || "Jogador").slice(0, 32),
    profileId: String(payload.profile_id || "").slice(0, 64),
    version: String(payload.version || "").slice(0, 24),
    versionCode,
    room: String(payload.room || "solo").slice(0, 32),
    platform: String(payload.platform || "").slice(0, 32),
    checkpoints: 0,
    last: metrics,
    max: metrics,
    timeline: [timelinePointFromMetrics(metrics, "initial")],
    anomalies: []
  };
  saveSecurityStore(store);
  return { sessionId, token, checkpointIntervalSeconds: RUN_SESSION_CHECKPOINT_INTERVAL_SECONDS };
}

function validateSessionIdentity(session, ip, token, versionCode) {
  const reasons = [];
  if (!session || typeof session !== "object") {
    reasons.push("session_not_found");
    return reasons;
  }
  if (session.endedAt) reasons.push("session_already_closed");
  if (Date.now() - (Number(session.createdAt) || 0) > RUN_SESSION_TTL_MS) reasons.push("session_expired");
  if (session.ip && ip && session.ip !== ip) reasons.push("session_ip_mismatch");
  if (session.tokenHash !== sessionTokenHash(token)) reasons.push("session_token_mismatch");
  if (Math.max(0, Math.floor(safeNumber(session.versionCode))) !== Math.max(0, Math.floor(safeNumber(versionCode)))) reasons.push("session_version_mismatch");
  return reasons;
}

function mergeSessionMetrics(session, nextMetrics) {
  const previous = session.last || normalizeSessionMetrics({});
  const anomalies = [];
  const elapsed = Math.max(1, nextMetrics.duration - Math.max(0, Math.floor(safeNumber(previous.duration))));
  if (nextMetrics.duration + 30 < safeNumber(previous.duration)) anomalies.push("checkpoint_duration_regressed");
  if (nextMetrics.kills + 3 < safeNumber(previous.kills)) anomalies.push("checkpoint_kills_regressed");
  if (nextMetrics.pointsEarned + 250 < safeNumber(previous.pointsEarned)) anomalies.push("checkpoint_points_regressed");
  if (nextMetrics.cardsTotal + 1 < safeNumber(previous.cardsTotal)) anomalies.push("checkpoint_cards_regressed");
  if (nextMetrics.kills - safeNumber(previous.kills) > elapsed * 18 + 140) anomalies.push("checkpoint_kills_jump");
  if (nextMetrics.bossDamage - safeNumber(previous.bossDamage) > elapsed * 7000 + 180000) anomalies.push("checkpoint_boss_damage_jump");
  if (nextMetrics.cardsTotal - safeNumber(previous.cardsTotal) > Math.max(32, Math.floor(elapsed / 2) + 18)) anomalies.push("checkpoint_cards_jump");
  if (nextMetrics.pointsSpent > nextMetrics.pointsEarned + 2500) anomalies.push("checkpoint_points_spent_above_earned");
  session.last = nextMetrics;
  session.max = session.max || normalizeSessionMetrics({});
  for (const key of Object.keys(nextMetrics)) {
    session.max[key] = Math.max(safeNumber(session.max[key]), safeNumber(nextMetrics[key]));
  }
  if (anomalies.length) {
    session.anomalies = Array.from(new Set([...(session.anomalies || []), ...anomalies])).slice(0, 24);
  }
  return anomalies;
}

function updateRunSession(ip, payload) {
  const store = loadSecurityStore();
  const now = Date.now();
  cleanupSecurityStore(store, now);
  const sessionId = String(payload.session_id || payload.run_session_id || "").trim();
  const token = String(payload.session_token || payload.run_session_token || "").trim();
  const session = store.sessions[sessionId];
  const versionCode = Math.max(0, Math.floor(safeNumber(payload.version_code)));
  const reasons = validateSessionIdentity(session, ip, token, versionCode);
  if (reasons.length) {
    saveSecurityStore(store);
    return { ok: false, reasons, session: null };
  }
  const metrics = normalizeSessionMetrics(payload);
  const anomalies = mergeSessionMetrics(session, metrics);
  session.lastAt = now;
  session.checkpoints = Math.max(0, Math.floor(safeNumber(session.checkpoints))) + 1;
  session.timeline = Array.isArray(session.timeline) ? session.timeline : [];
  session.timeline.push(timelinePointFromMetrics(metrics, "checkpoint"));
  session.timeline = session.timeline.slice(-RUN_SESSION_TIMELINE_LIMIT);
  saveSecurityStore(store);
  return { ok: anomalies.length === 0, reasons: anomalies, session };
}

function hardRunAuditReasons(reasons) {
  return (Array.isArray(reasons) ? reasons : [])
    .map(String)
    .filter((reason) => reason && !RUN_AUDIT_BENIGN_REASONS.has(reason));
}

function evaluateRunSession(payload, ip, versionCode) {
  if (versionCode < RUN_REPORT_SESSION_MIN_VERSION_CODE) {
    return [];
  }
  const reasons = [];
  const sessionId = String(payload.run_session_id || "").trim();
  const token = String(payload.run_session_token || "").trim();
  if (!sessionId || !token) {
    return ["session_missing"];
  }
  const store = loadSecurityStore();
  const now = Date.now();
  cleanupSecurityStore(store, now);
  const session = store.sessions[sessionId];
  reasons.push(...validateSessionIdentity(session, ip, token, versionCode));
  if (reasons.length || !session) {
    saveSecurityStore(store);
    return reasons;
  }
  const finalMetrics = normalizeSessionMetrics(payload);
  const last = session.last || normalizeSessionMetrics({});
  const max = session.max || last;
  const sinceLastSeconds = Math.max(0, Math.floor((now - (Number(session.lastAt) || now)) / 1000));
  if (Math.floor(safeNumber(session.checkpoints)) < 1 && finalMetrics.duration >= RUN_SESSION_CHECKPOINT_INTERVAL_SECONDS * 2) reasons.push("session_checkpoint_missing");
  if (sinceLastSeconds > RUN_SESSION_MAX_CHECKPOINT_GAP_SECONDS * 3 && finalMetrics.duration >= RUN_SESSION_MAX_CHECKPOINT_GAP_SECONDS) reasons.push("session_checkpoint_gap");
  if (finalMetrics.duration + 10 < safeNumber(last.duration)) reasons.push("session_final_duration_regressed");
  if (finalMetrics.phase < 0 || finalMetrics.phase > 6) reasons.push("session_phase_out_of_range");
  if (finalMetrics.kills > safeNumber(max.kills) + Math.max(80, sinceLastSeconds * 18 + 20)) reasons.push("session_kills_not_observed");
  if (finalMetrics.cardsTotal > safeNumber(max.cardsTotal) + Math.max(36, Math.floor(sinceLastSeconds / 2) + 18)) reasons.push("session_cards_not_observed");
  if (finalMetrics.pointsEarned > safeNumber(max.pointsEarned) + Math.max(1800, sinceLastSeconds * 400)) reasons.push("session_points_not_observed");
  if (finalMetrics.bossDamage > safeNumber(max.bossDamage) + Math.max(140000, sinceLastSeconds * 7000)) reasons.push("session_boss_damage_not_observed");
  if (Array.isArray(session.anomalies) && session.anomalies.length) reasons.push(...hardRunAuditReasons(session.anomalies).slice(0, 8));
  session.endedAt = now;
  session.final = finalMetrics;
  saveSecurityStore(store);
  return Array.from(new Set(hardRunAuditReasons(reasons)));
}

function runTimelineFromSession(payload, ip, versionCode) {
  const sessionId = String(payload && payload.run_session_id || "").trim();
  const token = String(payload && payload.run_session_token || "").trim();
  if (!sessionId || !token || versionCode < RUN_REPORT_SESSION_MIN_VERSION_CODE) {
    return [];
  }
  const store = loadSecurityStore();
  const session = store.sessions[sessionId];
  if (!session || typeof session !== "object") {
    return [];
  }
  if (session.ip && ip && session.ip !== ip) {
    return [];
  }
  if (session.tokenHash !== sessionTokenHash(token)) {
    return [];
  }
  if (Math.max(0, Math.floor(safeNumber(session.versionCode))) !== Math.max(0, Math.floor(safeNumber(versionCode)))) {
    return [];
  }
  const timeline = (Array.isArray(session.timeline) ? session.timeline : [])
    .map((point) => timelinePointFromMetrics(point, String(point && point.source || "checkpoint")))
    .filter((point) => point.source === "initial" || point.duration > 0 || point.kills > 0 || point.pointsEarned > 0);
  const finalPoint = timelinePointFromMetrics(normalizeSessionMetrics(payload), "final");
  const lastPoint = timeline[timeline.length - 1];
  if (!lastPoint || lastPoint.duration !== finalPoint.duration || lastPoint.pointsEarned !== finalPoint.pointsEarned || lastPoint.kills !== finalPoint.kills) {
    timeline.push(finalPoint);
  } else {
    timeline[timeline.length - 1] = { ...lastPoint, ...finalPoint, source: "final" };
  }
  return timeline
    .sort((left, right) => safeNumber(left.duration) - safeNumber(right.duration))
    .slice(-RUN_SESSION_TIMELINE_LIMIT);
}

function runAnalysisCalculable(runTimeline, durationSeconds) {
  const timeline = Array.isArray(runTimeline) ? runTimeline : [];
  const hasInitial = timeline.some((point) => String(point && point.source) === "initial");
  const hasTwoMinuteEvidence = timeline.some((point) => safeNumber(point && point.duration) >= RUN_SESSION_CHECKPOINT_INTERVAL_SECONDS);
  return safeNumber(durationSeconds) >= RUN_SESSION_CHECKPOINT_INTERVAL_SECONDS && hasInitial && hasTwoMinuteEvidence;
}

function profileKeyForRun(run) {
  const profileId = String(run.profileId || "").trim();
  if (profileId) {
    return profileId;
  }
  const player = String(run.player || "Jogador").trim().toLowerCase();
  return `name-${crypto.createHash("sha1").update(player || "jogador").digest("hex").slice(0, 16)}`;
}

function runTrainingEligible(run) {
  return Boolean(run && run.umbraTrainingEligible && run.rankEligible !== false);
}

function behaviorForRun(run) {
  return normalizeBehaviorMetrics(run && (run.behaviorMetrics || run.behavior_metrics));
}

function knowledgeForRun(run) {
  return normalizeUmbraKnowledge(run && (run.umbraKnowledge || run.umbra_knowledge));
}

function mean(values) {
  const clean = values.map(Number).filter(Number.isFinite);
  return clean.length ? clean.reduce((sum, value) => sum + value, 0) / clean.length : 0;
}

function classifyUmbraArchetypeFromRuns(runs) {
  if (!Array.isArray(runs) || runs.length === 0) return "SOBREVIVENTE_ADAPTATIVO";
  const behaviors = runs.map(behaviorForRun);
  const edge = mean(behaviors.map((b) => b.edgeRatio));
  const corner = mean(behaviors.map((b) => b.cornerRatio));
  const dash = mean(behaviors.map((b) => b.dashPerMinute));
  const shots = mean(behaviors.map((b) => b.shotsPerMinute));
  const hitRate = mean(behaviors.map((b) => b.hitRate));
  const stationary = mean(behaviors.map((b) => b.stationaryRatio));
  const damageTakenPerMinute = mean(runs.map((run) => safeNumber(run.damageTaken) / Math.max(1, safeNumber(run.durationSeconds)) * 60));
  if (corner >= 0.12 || edge >= 0.34) return "REFUGIADO_DE_CANTO";
  if (dash >= 8) return "DEPENDENTE_DE_DASH";
  if (shots >= 48 && hitRate < 0.34) return "ATIRADOR_DISTANTE";
  if (stationary < 0.14 && edge < 0.22) return "CORREDOR_CIRCULAR";
  if (damageTakenPerMinute >= 120 && edge < 0.25) return "AGRESSOR_IMPULSIVO";
  if (hitRate >= 0.48 && damageTakenPerMinute < 80) return "SOBREVIVENTE_ADAPTATIVO";
  return "SOBREVIVENTE_ADAPTATIVO";
}

function profileForArchetype(archetype, confidence = 0.45, secondary = "INDEFINIDO") {
  return {
    arquetipo_principal: archetype,
    arquetipo_secundario: secondary,
    confianca: Math.max(0, Math.min(0.95, confidence)),
    historico_arquetipos: [archetype].filter(Boolean)
  };
}

function buildUmbraDossier(key, player, runs) {
  const eligibleRuns = runs.filter(runTrainingEligible);
  const knowledgeRows = eligibleRuns.map(knowledgeForRun).filter((row) => row.sampleSeconds >= 30 && row.totalPercent > 0);
  const learnedArchetype = knowledgeRows.length ? knowledgeRows[knowledgeRows.length - 1].archetype : "INDEFINIDO";
  const archetype = learnedArchetype !== "INDEFINIDO" ? learnedArchetype : classifyUmbraArchetypeFromRuns(eligibleRuns);
  const behaviors = eligibleRuns.map(behaviorForRun);
  const reportedConfidence = mean(knowledgeRows.map((row) => row.totalPercent / 100));
  const confidence = Math.min(0.92, Math.max(0.18, reportedConfidence * 0.72 + Math.min(0.28, eligibleRuns.length * 0.04)));
  const knowledgeCategories = {};
  for (const category of ["movement", "shooting", "choices", "preferences", "weaknesses"]) {
    knowledgeCategories[category] = Math.round(mean(knowledgeRows.map((row) => row.categories[category].percent)));
  }
  return {
    runs: eligibleRuns.length,
    perfil_jogador: profileForArchetype(archetype, confidence),
    knowledge: {
      schema_version: 1,
      total_percent: Math.round(mean(knowledgeRows.map((row) => row.totalPercent))),
      categories: knowledgeCategories,
      evidence_runs: knowledgeRows.length
    },
    behavior: {
      edge_ratio: Number(mean(behaviors.map((b) => b.edgeRatio)).toFixed(4)),
      corner_ratio: Number(mean(behaviors.map((b) => b.cornerRatio)).toFixed(4)),
      center_ratio: Number(mean(behaviors.map((b) => b.centerRatio)).toFixed(4)),
      dash_per_minute: Number(mean(behaviors.map((b) => b.dashPerMinute)).toFixed(2)),
      shots_per_minute: Number(mean(behaviors.map((b) => b.shotsPerMinute)).toFixed(2)),
      hit_rate: Number(mean(behaviors.map((b) => b.hitRate)).toFixed(4)),
      stationary_ratio: Number(mean(behaviors.map((b) => b.stationaryRatio)).toFixed(4)),
      damage_taken_per_minute: Number(mean(eligibleRuns.map((run) => safeNumber(run.damageTaken) / Math.max(1, safeNumber(run.durationSeconds)) * 60)).toFixed(2))
    }
  };
}

function buildUmbraMind(snapshot, query = new URLSearchParams()) {
  const runs = Array.isArray(snapshot && snapshot.runs) ? snapshot.runs : [];
  const eligible = runs.filter(runTrainingEligible);
  const grouped = new Map();
  for (const run of eligible) {
    const key = profileKeyForRun(run);
    if (!grouped.has(key)) grouped.set(key, []);
    grouped.get(key).push(run);
  }
  const dossiers = {};
  for (const [key, playerRuns] of grouped.entries()) {
    dossiers[key] = buildUmbraDossier(key, "", playerRuns);
  }
  const globalArchetype = classifyUmbraArchetypeFromRuns(eligible);
  // A mente coletiva muda a cada partida que chega na UMBRA.
  const collective = umbraCollective.build();
  const versionSeed = `${Math.floor(Date.now() / (UMBRA_MIND_REFRESH_DAYS * 24 * 60 * 60 * 1000))}-${eligible.length}-${grouped.size}-${collective.collective_version}`;
  const mindVersion = `umbra-week-${crypto.createHash("sha1").update(versionSeed).digest("hex").slice(0, 10)}`;
  const profileId = String(query.get("profile_id") || "").trim();
  const current = String(query.get("current") || "").trim();
  const selected = dossiers[profileId] || null;
  const cohorts = {};
  for (const dossier of Object.values(dossiers)) {
    const archetype = String(dossier && dossier.perfil_jogador && dossier.perfil_jogador.arquetipo_principal || "INDEFINIDO");
    if (!cohorts[archetype]) cohorts[archetype] = { archetype, players: 0, runs: 0, knowledge_total: 0 };
    cohorts[archetype].players += 1;
    cohorts[archetype].runs += Math.max(0, Math.floor(safeNumber(dossier.runs)));
    cohorts[archetype].knowledge_total += Math.max(0, Math.min(100, safeNumber(dossier.knowledge && dossier.knowledge.total_percent)));
  }
  for (const cohort of Object.values(cohorts)) {
    cohort.knowledge_percent = Math.round(cohort.knowledge_total / Math.max(1, cohort.players));
    delete cohort.knowledge_total;
  }
  const files = {
    "umbra_global_profile.json": {
      mind_version: mindVersion,
      trained_runs: eligible.length,
      trained_players: grouped.size,
      min_phase1_seconds: UMBRA_TRAINING_MIN_PHASE1_SECONDS,
      perfil_jogador: selected ? selected.perfil_jogador : profileForArchetype(globalArchetype, eligible.length ? 0.42 : 0.0)
    },
    "umbra_archetypes.json": {
      mind_version: mindVersion,
      actions: {
        REFUGIADO_DE_CANTO: ["CORTAR_BORDAS", 0.25],
        DEPENDENTE_DE_DASH: ["PUNIR_DASH_PREVISIVEL", 0.2],
        CACADOR_DE_ORBES: ["ISCA_DE_ORBE", 0.2],
        AGRESSOR_IMPULSIVO: ["CONTRA_IMPULSO", 0.2],
        ATIRADOR_DISTANTE: ["QUEBRAR_DISTANCIA", 0.25],
        CORREDOR_CIRCULAR: ["QUEBRAR_ROTACAO", 0.2],
        SOBREVIVENTE_ADAPTATIVO: ["RESPEITAR_ADAPTATIVO", 0.1]
      }
    },
    "umbra_collective_mind.json": { ...collective, mind_version: mindVersion },
    "umbra_player_dossiers.json": {
      mind_version: mindVersion,
      schema_version: 2,
      selected_profile: profileId,
      selected: selected || null,
      cohort_count: Object.keys(cohorts).length,
      cohorts
    }
  };
  return {
    ok: true,
    mind_version: mindVersion,
    updated: current !== mindVersion,
    refresh_days: UMBRA_MIND_REFRESH_DAYS,
    trained_runs: eligible.length,
    trained_players: grouped.size,
    rejected_runs: runs.length - eligible.length,
    collective_runs: collective.runs,
    collective_samples: collective.samples,
    files
  };
}

const MANIFESTATION_UNLOCK_ALIASES = {
  eletrica: "eletrica",
  lacerante: "lacerante",
  prismatica: "prismatica",
  parasitica: "parasitica",
  gravitante: "gravitante"
};

const SPECTER_UNLOCK_ALIASES = {
  impulsiva: "impulsiva",
  racional: "racional",
  devota: "devota",
  vanguarda: "vanguarda",
  insana: "insana",
  voraz: "voraz",
  nula: "nula",
  abissal: "abissal",
  profetica: "profetica",
  sanguinaria: "sanguinaria",
  crepuscular: "crepuscular",
  peregrino: "peregrino",
  peregrina: "peregrino",
  equilibrista: "equilibrista",
  avarento: "avarento",
  avarenta: "avarento",
  oportunista: "oportunista"
};

function normalizeUnlockAlias(value) {
  return String(value || "")
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]/g, "");
}

function unlockKeyFromValue(value, aliases) {
  return aliases[normalizeUnlockAlias(value)] || "";
}

function veteranUnlockSnapshot(query) {
  const profileId = String(query.get("profile_id") || "").trim().slice(0, 64);
  const player = String(query.get("player") || "").trim().toLowerCase().slice(0, 32);
  const versionCode = Math.max(0, Math.floor(Number(query.get("version_code")) || 0));
  const store = loadLeaderboardStore();
  const manifestations = new Set(["eletrica"]);
  const specters = new Set(["impulsiva"]);
  let matchedRuns = 0;

  for (const run of Array.isArray(store.runs) ? store.runs : []) {
    const runProfileId = String(run.profileId || "").trim();
    const byProfile = profileId && runProfileId && runProfileId === profileId;
    const byName = !byProfile && player && String(run.player || "").trim().toLowerCase() === player && run.rankEligible !== false;
    if (!byProfile && !byName) continue;
    matchedRuns += 1;
    const manifestation = unlockKeyFromValue(run.manifestationKey || run.manifestation, MANIFESTATION_UNLOCK_ALIASES);
    const specter = unlockKeyFromValue(run.spectrumKey || run.spectrum, SPECTER_UNLOCK_ALIASES);
    if (manifestation) manifestations.add(manifestation);
    if (specter) specters.add(specter);
  }

  return {
    ok: true,
    profile_id: profileId,
    matched_runs: matchedRuns,
    version_code: versionCode,
    manifestations: Array.from(manifestations).sort(),
    specters: Array.from(specters).sort()
  };
}

function normalizeCardRows(cards) {
  if (!Array.isArray(cards)) {
    return [];
  }
  return cards
    .map((card) => ({
      id: String(card.id || card.name || ""),
      name: String(card.name || card.id || "Carta"),
      nick: String(card.nick || ""),
      rarity: String(card.rarity || ""),
      count: Math.max(0, Math.floor(safeNumber(card.count))),
      effect: String(card.effect || ""),
      icon: String(card.icon || ""),
      frame2: String(card.frame_2 || card.frame2 || "")
    }))
    .filter((card) => card.count > 0)
    .slice(0, 80);
}

function normalizeDamageThreats(rows) {
  if (!Array.isArray(rows)) return [];
  return rows.map((row) => ({
    kind: String(row.kind || row.source || "desconhecido").slice(0, 64),
    name: String(row.name || row.kind || "Fonte desconhecida").slice(0, 80),
    icon: String(row.icon || "").slice(0, 240),
    phase: Math.max(1, Math.min(5, Math.floor(safeNumber(row.phase, 1)))),
    damage: Math.max(0, Math.floor(safeNumber(row.damage))),
    hits: Math.max(0, Math.floor(safeNumber(row.hits)))
  })).filter((row) => row.damage > 0).slice(0, 80);
}

function normalizeDamageEvents(rows) {
  if (!Array.isArray(rows)) return [];
  return rows.map((row) => ({
    x: Math.max(0, Math.min(1, safeNumber(row.x))),
    y: Math.max(0, Math.min(1, safeNumber(row.y))),
    amount: Math.max(0, Math.floor(safeNumber(row.amount))),
    source: String(row.source || "desconhecido").slice(0, 64),
    name: String(row.name || row.source || "Fonte desconhecida").slice(0, 80),
    time: Math.max(0, safeNumber(row.time)),
    phase: Math.max(1, Math.min(5, Math.floor(safeNumber(row.phase, 1))))
  })).filter((row) => row.amount > 0).slice(0, 240);
}

function normalizeHeatmap(value) {
  const source = value && typeof value === "object" ? value : {};
  const columns = Math.max(1, Math.min(64, Math.floor(safeNumber(source.columns, 16))));
  const rows = Math.max(1, Math.min(36, Math.floor(safeNumber(source.rows, 9))));
  const cells = Array.isArray(source.cells) ? source.cells.map((cell) => ({
    phase: Math.max(1, Math.min(5, Math.floor(safeNumber(cell.phase, 1)))),
    x: Math.max(0, Math.min(columns - 1, Math.floor(safeNumber(cell.x)))),
    y: Math.max(0, Math.min(rows - 1, Math.floor(safeNumber(cell.y)))),
    count: Math.max(0, Math.floor(safeNumber(cell.count)))
  })).filter((cell) => cell.count > 0).slice(0, columns * rows * 5) : [];
  return {
    columns,
    rows,
    sampleInterval: Math.max(0.1, Math.min(10, safeNumber(source.sample_interval, 0.5))),
    worldWidth: Math.max(1, Math.floor(safeNumber(source.world_width, 1600))),
    worldHeight: Math.max(1, Math.floor(safeNumber(source.world_height, 900))),
    cells
  };
}

function normalizeBehaviorMetrics(value) {
  const source = value && typeof value === "object" ? value : {};
  const phaseSecondsSource = source.phase_seconds && typeof source.phase_seconds === "object" ? source.phase_seconds : {};
  const phaseSeconds = {};
  for (const key of Object.keys(phaseSecondsSource).slice(0, 8)) {
    const phase = Math.max(0, Math.min(7, Math.floor(safeNumber(key))));
    if (phase > 0) phaseSeconds[String(phase)] = Math.max(0, safeNumber(phaseSecondsSource[key]));
  }
  const phase1Seconds = Math.max(0, safeNumber(source.phase1_seconds, phaseSeconds["1"] || 0));
  if (phase1Seconds > 0) phaseSeconds["1"] = phase1Seconds;
  return {
    phaseSeconds,
    phase1Seconds,
    distanceTraveled: Math.max(0, Math.floor(safeNumber(source.distance_traveled))),
    edgeSeconds: Math.max(0, safeNumber(source.edge_seconds)),
    cornerSeconds: Math.max(0, safeNumber(source.corner_seconds)),
    centerSeconds: Math.max(0, safeNumber(source.center_seconds)),
    edgeRatio: Math.max(0, Math.min(1, safeNumber(source.edge_ratio))),
    cornerRatio: Math.max(0, Math.min(1, safeNumber(source.corner_ratio))),
    centerRatio: Math.max(0, Math.min(1, safeNumber(source.center_ratio))),
    dashCount: Math.max(0, Math.floor(safeNumber(source.dash_count))),
    dashPerMinute: Math.max(0, safeNumber(source.dash_per_minute)),
    shotsFired: Math.max(0, Math.floor(safeNumber(source.shots_fired))),
    shotsPerMinute: Math.max(0, safeNumber(source.shots_per_minute)),
    hits: Math.max(0, Math.floor(safeNumber(source.hits))),
    bossHits: Math.max(0, Math.floor(safeNumber(source.boss_hits))),
    hitRate: Math.max(0, Math.min(1, safeNumber(source.hit_rate))),
    stationaryRatio: Math.max(0, Math.min(1, safeNumber(source.stationary_ratio)))
  };
}

function normalizeUmbraKnowledge(value) {
  const source = value && typeof value === "object" ? value : {};
  const categorySource = source.categories && typeof source.categories === "object" ? source.categories : {};
  const categories = {};
  for (const key of ["movement", "shooting", "choices", "preferences", "weaknesses"]) {
    const row = categorySource[key] && typeof categorySource[key] === "object" ? categorySource[key] : {};
    categories[key] = {
      percent: Math.max(0, Math.min(100, Math.round(safeNumber(row.percent)))),
      insight: String(row.insight || "").slice(0, 96)
    };
  }
  const vectorSource = source.behavior_vector && typeof source.behavior_vector === "object" ? source.behavior_vector : (source.behaviorVector && typeof source.behaviorVector === "object" ? source.behaviorVector : {});
  return {
    schemaVersion: Math.max(1, Math.min(1, Math.floor(safeNumber(source.schema_version, source.schemaVersion || 1)))),
    totalPercent: Math.max(0, Math.min(100, Math.round(safeNumber(source.total_percent, source.totalPercent || 0)))),
    archetype: String(source.archetype || "INDEFINIDO").replace(/[^A-Z0-9_]/g, "").slice(0, 48) || "INDEFINIDO",
    sampleSeconds: Math.max(0, Math.min(6 * 60 * 60, safeNumber(source.sample_seconds, source.sampleSeconds || 0))),
    phasesObserved: Math.max(0, Math.min(7, Math.floor(safeNumber(source.phases_observed, source.phasesObserved || 0)))),
    categories,
    behaviorVector: {
      edgeRatio: Math.max(0, Math.min(1, safeNumber(vectorSource.edge_ratio, vectorSource.edgeRatio || 0))),
      cornerRatio: Math.max(0, Math.min(1, safeNumber(vectorSource.corner_ratio, vectorSource.cornerRatio || 0))),
      centerRatio: Math.max(0, Math.min(1, safeNumber(vectorSource.center_ratio, vectorSource.centerRatio || 0))),
      stationaryRatio: Math.max(0, Math.min(1, safeNumber(vectorSource.stationary_ratio, vectorSource.stationaryRatio || 0))),
      dashPerMinute: Math.max(0, Math.min(180, safeNumber(vectorSource.dash_per_minute, vectorSource.dashPerMinute || 0))),
      shotsPerMinute: Math.max(0, Math.min(1200, safeNumber(vectorSource.shots_per_minute, vectorSource.shotsPerMinute || 0))),
      hitRate: Math.max(0, Math.min(1, safeNumber(vectorSource.hit_rate, vectorSource.hitRate || 0))),
      damageTakenPerMinute: Math.max(0, Math.min(20000, safeNumber(vectorSource.damage_taken_per_minute, vectorSource.damageTakenPerMinute || 0)))
    }
  };
}

function umbraTrainingEligibility(payload, durationSeconds, rankEligible) {
  const behavior = normalizeBehaviorMetrics(payload && payload.behavior_metrics);
  const reasons = [];
  if (!rankEligible) reasons.push("run_not_rank_eligible");
  if (safeNumber(behavior.phase1Seconds) < UMBRA_TRAINING_MIN_PHASE1_SECONDS) reasons.push("phase1_under_5_minutes");
  if (durationSeconds < UMBRA_TRAINING_MIN_PHASE1_SECONDS) reasons.push("run_under_5_minutes");
  if (Math.floor(safeNumber(payload && payload.kills)) <= 0) reasons.push("no_combat_signal");
  return {
    eligible: reasons.length === 0,
    reasons,
    behavior
  };
}

function runReportSignatureSource(payload) {
  const fields = [
    "player",
    "profile_id",
    "room",
    "version",
    "version_code",
    "platform",
    "role",
    "result",
    "started_unix",
    "ended_unix",
    "duration_seconds",
    "phase",
    "kills",
    "points_earned",
    "points_spent",
    "score_current",
    "score_total",
    "cards_total",
    "manifestation_key",
    "spectrum_key",
    "enemy_damage_total",
    "damage_taken_total",
    "boss_damage_total",
    "leaderboard_score",
    "run_session_id",
    "run_session_checkpoints"
  ];
  return `${fields.map((field) => `${field}=${String(payload[field] ?? "")}`).join("|")}|salt=${RUN_REPORT_INTEGRITY_SALT}`;
}

function runReportSignature(payload) {
  return crypto.createHash("sha256").update(runReportSignatureSource(payload)).digest("hex");
}

function computeLeaderboardScore(payload) {
  const stats = payload.player_stats && typeof payload.player_stats === "object" ? payload.player_stats : {};
  let score = Math.round(safeNumber(payload.duration_seconds) * 2);
  score += Math.floor(safeNumber(payload.kills)) * 20;
  score += Math.floor(safeNumber(payload.phase)) * 250;
  score += Math.round(safeNumber(payload.boss_damage_total) / 12);
  score += Math.floor(safeNumber(payload.cards_total)) * 15;
  score += Math.round(Math.max(0, safeNumber(stats.hp)) * 0.5);
  if (String(payload.result || "") === "Vitoria") score += 1500;
  return Math.max(0, Math.floor(score));
}

function computeStoredRunScore(run) {
  const stats = run && run.playerStats && typeof run.playerStats === "object" ? run.playerStats : {};
  let score = Math.round(safeNumber(run && run.durationSeconds) * 2);
  score += Math.floor(safeNumber(run && run.kills)) * 20;
  score += Math.floor(safeNumber(run && run.phase)) * 250;
  score += Math.round(safeNumber(run && run.bossDamage) / 12);
  score += Math.floor(safeNumber(run && run.cardsTotal)) * 15;
  score += Math.round(Math.max(0, safeNumber(stats.hp)) * 0.5);
  if (String(run && run.result || "") === "Vitoria") score += 1500;
  return Math.max(0, Math.floor(score));
}

function evaluateRunIntegrity(payload, ip = "") {
  const reasons = [];
  const versionCode = Math.max(0, Math.floor(safeNumber(payload.version_code)));
  const duration = Math.max(0, Math.floor(safeNumber(payload.duration_seconds)));
  const startedUnix = Math.max(0, Math.floor(safeNumber(payload.started_unix)));
  const endedUnix = Math.max(0, Math.floor(safeNumber(payload.ended_unix, Date.now() / 1000)));
  const nowUnix = Math.floor(Date.now() / 1000);
  const kills = Math.max(0, Math.floor(safeNumber(payload.kills)));
  const pointsEarned = Math.max(0, Math.floor(safeNumber(payload.points_earned)));
  const pointsSpent = Math.max(0, Math.floor(safeNumber(payload.points_spent)));
  const cardsTotal = Math.max(0, Math.floor(safeNumber(payload.cards_total)));
  const bossDamage = Math.max(0, Math.floor(safeNumber(payload.boss_damage_total)));
  const reportedScore = Math.max(0, Math.floor(safeNumber(payload.leaderboard_score, payload.score_total || payload.score_current)));
  const expectedScore = computeLeaderboardScore(payload);
  const hasSessionEvidence = versionCode >= RUN_REPORT_SESSION_MIN_VERSION_CODE && String(payload.run_session_id || "").trim() !== "";
  if (versionCode < RUN_REPORT_COMPETITIVE_MIN_VERSION_CODE) {
    reasons.push("legacy_unsigned_protocol_closed");
  }
  if (versionCode >= RUN_REPORT_INTEGRITY_MIN_VERSION_CODE) {
    const integrity = payload.integrity && typeof payload.integrity === "object" ? payload.integrity : {};
    const signature = String(integrity.signature || "").toLowerCase();
    if (Math.floor(safeNumber(integrity.version)) !== RUN_REPORT_INTEGRITY_VERSION) {
      reasons.push("integrity_version_missing");
    }
    if (!/^[0-9a-f]{64}$/.test(signature) || signature !== runReportSignature(payload)) {
      reasons.push("signature_mismatch");
    }
  }
  if (duration < 3 || duration > 6 * 60 * 60) reasons.push("duration_out_of_range");
  if (startedUnix > 0 && endedUnix > 0 && endedUnix + RUN_REPORT_MAX_CLOCK_SKEW_SECONDS < startedUnix) reasons.push("clock_inverted");
  if (endedUnix > nowUnix + RUN_REPORT_MAX_CLOCK_SKEW_SECONDS) reasons.push("clock_future");
  if (endedUnix > 0 && nowUnix - endedUnix > RUN_REPORT_MAX_AGE_SECONDS) reasons.push("clock_too_old");
  if (!hasSessionEvidence && startedUnix > 0 && endedUnix > 0 && duration > Math.max(0, endedUnix - startedUnix) + 5 * 60) reasons.push("duration_exceeds_wall_clock");
  if (kills > duration * 16 + 240) reasons.push("kills_too_high_for_time");
  if (bossDamage > duration * 5500 + 250000) reasons.push("boss_damage_too_high_for_time");
  if (cardsTotal > Math.floor(pointsEarned / 100) + 18) reasons.push("cards_too_high_for_points");
  if (pointsSpent > pointsEarned + 1500) reasons.push("points_spent_above_earned");
  if (versionCode >= RUN_REPORT_INTEGRITY_MIN_VERSION_CODE && Math.abs(reportedScore - expectedScore) > 8) reasons.push("reported_score_mismatch");
  reasons.push(...evaluateRunSession(payload, ip, versionCode));
  return {
    rankEligible: reasons.length === 0,
    reasons,
    reportedScore,
    expectedScore,
    versionCode
  };
}

function normalizeRunPayload(payload, ip = "") {
  const player = String(payload.player || "Jogador").trim().slice(0, 32) || "Jogador";
  const durationSeconds = Math.max(0, Math.floor(safeNumber(payload.duration_seconds)));
  const bossDamage = Math.max(0, Math.floor(safeNumber(payload.boss_damage_total)));
  const kills = Math.max(0, Math.floor(safeNumber(payload.kills)));
  const integrity = evaluateRunIntegrity(payload, ip);
  const score = integrity.rankEligible ? (integrity.versionCode >= RUN_REPORT_INTEGRITY_MIN_VERSION_CODE ? integrity.expectedScore : integrity.reportedScore) : 0;
  const endedUnix = Math.max(0, Math.floor(safeNumber(payload.ended_unix, Date.now() / 1000)));
  const runTimeline = runTimelineFromSession(payload, ip, integrity.versionCode);
  const analysisCalculable = runAnalysisCalculable(runTimeline, durationSeconds);
  const umbraTraining = umbraTrainingEligibility(payload, durationSeconds, integrity.rankEligible);
  return {
    id: crypto.createHash("sha1").update(JSON.stringify(payload) + Date.now()).digest("hex").slice(0, 18),
    player,
    profileId: String(payload.profile_id || "").trim().slice(0, 64),
    room: String(payload.room || "solo").slice(0, 32),
    version: String(payload.version || "").slice(0, 24),
    versionCode: integrity.versionCode,
    platform: String(payload.platform || "").slice(0, 32),
    role: String(payload.role || "solo").slice(0, 16),
    result: String(payload.result || "").slice(0, 32),
    deathCause: String(payload.death_cause || "").trim().slice(0, 160),
    deathSource: String(payload.death_source || "").trim().slice(0, 96),
    deathPhase: Math.max(0, Math.floor(safeNumber(payload.death_phase))),
    date: String(payload.date || new Date().toISOString()).slice(0, 48),
    startedUnix: Math.max(0, Math.floor(safeNumber(payload.started_unix))),
    endedUnix,
    duration: String(payload.duration || "").slice(0, 16),
    durationSeconds,
    phase: Math.max(0, Math.floor(safeNumber(payload.phase))),
    kills,
    score,
    reportedScore: integrity.reportedScore,
    serverScore: integrity.expectedScore,
    rankEligible: integrity.rankEligible,
    suspicious: !integrity.rankEligible,
    suspicionReasons: integrity.reasons,
    scoreCurrent: Math.max(0, Math.floor(safeNumber(payload.score_current))),
    scoreTotal: Math.max(0, Math.floor(safeNumber(payload.score_total))),
    pointsEarned: Math.max(0, Math.floor(safeNumber(payload.points_earned))),
    pointsSpent: Math.max(0, Math.floor(safeNumber(payload.points_spent))),
    baseDamageStart: Math.max(0, safeNumber(payload.base_damage_start)),
    baseDamageEnd: Math.max(0, safeNumber(payload.base_damage_end)),
    bossDamage,
    enemyDamage: Math.max(0, Math.floor(safeNumber(payload.enemy_damage_total))),
    damageTaken: Math.max(0, Math.floor(safeNumber(payload.damage_taken_total))),
    damageThreats: normalizeDamageThreats(payload.damage_taken_detail),
    damageEvents: normalizeDamageEvents(payload.damage_events),
    heatmap: normalizeHeatmap(payload.position_heatmap),
    behaviorMetrics: umbraTraining.behavior,
    umbraKnowledge: normalizeUmbraKnowledge(payload.umbra_knowledge),
    umbraCombat: normalizeUmbraCombat(payload.umbra_combat),
    umbraTrainingEligible: umbraTraining.eligible,
    umbraTrainingReasons: umbraTraining.reasons,
    manifestation: String(payload.manifestation || "").slice(0, 64),
    manifestationKey: String(payload.manifestation_key || "").slice(0, 48),
    spectrum: String(payload.spectrum || "").slice(0, 64),
    spectrumKey: String(payload.spectrum_key || "").slice(0, 48),
    cardsTotal: Math.max(0, Math.floor(safeNumber(payload.cards_total))),
    cards: normalizeCardRows(payload.cards_detail),
    playerStats: payload.player_stats && typeof payload.player_stats === "object" ? payload.player_stats : {},
    enemyScaling: payload.enemy_scaling && typeof payload.enemy_scaling === "object" ? payload.enemy_scaling : {},
    timeline: runTimeline,
    timelineSource: runTimeline.length > 1 ? "session_checkpoints" : "final_report",
    analysisCalculable,
    analysisNote: analysisCalculable
      ? "baseline inicial e janela minima de 2 minutos observados"
      : (durationSeconds < RUN_SESSION_CHECKPOINT_INTERVAL_SECONDS ? "run menor que 2 minutos; parametros insuficientes para grafico confiavel" : "baseline inicial/checkpoint de 2 minutos ausente"),
    network: payload.network && typeof payload.network === "object" ? payload.network : {},
    runSessionId: String(payload.run_session_id || "").slice(0, 64),
    settings: payload.settings && typeof payload.settings === "object" ? payload.settings : {},
    bossDetail: Array.isArray(payload.boss_detail) ? payload.boss_detail.slice(0, 8) : [],
    balanceFlags: Array.isArray(payload.balance_flags) ? payload.balance_flags.map(String).slice(0, 12) : []
  };
}

function recordRun(payload, ip = "") {
  const store = loadLeaderboardStore();
  const run = projectRun(normalizeRunPayload(payload, ip));
  const profileKey = profileKeyForRun(run);
  const existingProfile = store.profiles[profileKey] || {};
  const canonicalPlayer = String(existingProfile.player || run.player || "Jogador").slice(0, 32);
  run.profileKey = profileKey;
  run.player = canonicalPlayer;
  store.profiles[profileKey] = {
    player: canonicalPlayer,
    profileId: run.profileId,
    firstSeen: existingProfile.firstSeen || run.endedUnix,
    lastSeen: run.endedUnix,
    bestScore: Math.max(0, ...store.runs.filter(r => profileKeyForRun(r) === profileKey && r.rankEligible !== false).map(r => projectRun(r)).filter(r => !r.rankingWithdrawn).map(r => r.score), run.score),
    runs: Math.max(0, Math.floor(safeNumber(existingProfile.runs))) + 1
  };
  // A UMBRA aprende com a partida antes de o run virar so resumo no ranking.
  try { umbraCollective.ingest(run); } catch (error) { console.error("Umbra collective ingest failed:", error.message); }
  run.umbraCombat = summarizeCombat(run.umbraCombat);
  store.runs.unshift(run);
  // Preserve encounter evidence before the bounded ranking archive rotates.
  observeUmbra(store.runs.map(projectRun));
  store.runs = store.runs
    .map(projectRun).sort(compareRuns)
    .slice(0, LEADERBOARD_MAX_RUNS);
  saveLeaderboardStore(store);
  return run;
}

function rebuildLeaderboardProfiles(store) {
  const profiles = {};
  for (const run of Array.isArray(store.runs) ? store.runs : []) {
    const key = profileKeyForRun(run);
    const existing = profiles[key] || {};
    const canonicalPlayer = String(existing.player || run.player || "Jogador").slice(0, 32);
    profiles[key] = {
      player: canonicalPlayer,
      profileId: String(run.profileId || existing.profileId || "").slice(0, 64),
      firstSeen: Math.min(safeNumber(existing.firstSeen, run.endedUnix), safeNumber(run.endedUnix)),
      lastSeen: Math.max(safeNumber(existing.lastSeen), safeNumber(run.endedUnix)),
      bestScore: Math.max(safeNumber(existing.bestScore), run.rankEligible === false ? 0 : safeNumber(run.score)),
      runs: Math.max(0, Math.floor(safeNumber(existing.runs))) + 1
    };
  }
  store.profiles = profiles;
}

function canRepairBenignAuditedRun(run) {
  if (!run || run.rankEligible !== false) return false;
  if (Math.max(0, Math.floor(safeNumber(run.versionCode))) < RUN_REPORT_SESSION_MIN_VERSION_CODE) return false;
  const reasons = Array.isArray(run.suspicionReasons) ? run.suspicionReasons.map(String) : [];
  if (!reasons.length || hardRunAuditReasons(reasons).length) return false;
  const duration = Math.max(0, Math.floor(safeNumber(run.durationSeconds)));
  const kills = Math.max(0, Math.floor(safeNumber(run.kills)));
  const cardsTotal = Math.max(0, Math.floor(safeNumber(run.cardsTotal)));
  const pointsEarned = Math.max(0, Math.floor(safeNumber(run.pointsEarned)));
  const pointsSpent = Math.max(0, Math.floor(safeNumber(run.pointsSpent)));
  const bossDamage = Math.max(0, Math.floor(safeNumber(run.bossDamage)));
  if (duration < 3 || duration > 6 * 60 * 60) return false;
  if (kills > duration * 18 + 300) return false;
  if (bossDamage > duration * 7000 + 300000) return false;
  if (cardsTotal > Math.floor(pointsEarned / 80) + 80) return false;
  if (pointsSpent > pointsEarned + Math.max(2500, Math.floor(pointsEarned * 0.25))) return false;
  return true;
}

function repairBenignLeaderboardAudits() {
  const store = loadLeaderboardStore();
  let repaired = 0;
  for (const run of Array.isArray(store.runs) ? store.runs : []) {
    if (!canRepairBenignAuditedRun(run)) continue;
    const repairedScore = safeNumber(run.serverScore, computeStoredRunScore(run)) || computeStoredRunScore(run);
    run.score = Math.max(1, Math.floor(repairedScore));
    run.serverScore = run.score;
    run.rankEligible = true;
    run.suspicious = false;
    run.auditRepairedReasons = Array.isArray(run.suspicionReasons) ? run.suspicionReasons.map(String).slice(0, 12) : [];
    run.suspicionReasons = [];
    run.auditRepairedAt = new Date().toISOString();
    repaired += 1;
  }
  if (repaired <= 0) return 0;
  store.runs = store.runs
    .map(projectRun).sort(compareRuns)
    .slice(0, LEADERBOARD_MAX_RUNS);
  rebuildLeaderboardProfiles(store);
  saveLeaderboardStore(store);
  console.log(`leaderboard audit repair restored ${repaired} benign 2.0.30c run(s)`);
  return repaired;
}

function leaderboardSnapshot() {
  const store = loadLeaderboardStore();
  const auditedRuns = store.runs.map(projectRun).sort(compareRuns);
  const eligibleRuns = auditedRuns.filter((run) => run.rankEligible !== false && !run.rankingWithdrawn);
  const bestByProfile = new Map();
  for (const run of eligibleRuns) {
    const key = profileKeyForRun(run);
    const current = bestByProfile.get(key);
    if (!current || safeNumber(run.score) > safeNumber(current.score)) {
      bestByProfile.set(key, run);
    }
  }
  const players = Array.from(bestByProfile.values())
    .sort(compareRuns)
    .slice(0, 30);
  const profiles = Object.fromEntries(Object.entries(store.profiles).map(([key, value]) => [key, { ...value, bestScore: bestByProfile.get(key)?.score || 0 }]));
  return { players, recent: [...auditedRuns].sort((a,b) => safeNumber(b.endedUnix)-safeNumber(a.endedUnix)).slice(0,60), runs: eligibleRuns, auditedRuns, profiles,
    rankingPolicy, observatory: observeUmbra(auditedRuns), downloads: downloadCatalog() };
}

let cardCatalogIndex = null;

function normalizedCatalogKey(value) {
  return String(value || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]/g, "");
}

function loadCardCatalogIndex() {
  if (cardCatalogIndex) return cardCatalogIndex;
  cardCatalogIndex = new Map();
  const indexCard = (icon, values) => {
    if (!icon) return;
    for (const value of values) {
      const key = normalizedCatalogKey(value);
      if (key) cardCatalogIndex.set(key, icon);
    }
  };
  try {
    // Cartas viraram itens: o icone e a sprite do item (assets/sprites/items).
    const manifest = JSON.parse(fs.readFileSync(path.join(PROJECT_PATH, "assets", "sprites", "items", "manifest.json"), "utf8"));
    for (const [key, entry] of Object.entries(manifest || {})) {
      indexCard(`items/${key}.png`, [entry && entry.card, entry && entry.item]);
    }
    const cardSource = fs.readFileSync(path.join(PROJECT_PATH, "scripts", "main_runtime_state.gd"), "utf8");
    for (const line of cardSource.split(/\r?\n/)) {
      const name = line.match(/^\s*\{"name"\s*:\s*"([^"]+)"/);
      const nick = line.match(/"nick"\s*:\s*"([^"]+)"/);
      if (!name || !nick) continue;
      const icon = cardCatalogIndex.get(normalizedCatalogKey(name[1]));
      indexCard(icon, [nick[1]]);
    }
  } catch (error) {
    console.error(`failed to index card catalog: ${error.message}`);
  }
  return cardCatalogIndex;
}

function publicAssetUrl(rawPath) {
  const raw = String(rawPath || "").replace(/\\/g, "/").replace(/^res:\/\//, "");
  if (!raw || raw.includes("..")) return "";
  const relative = raw.startsWith("assets/sprites/") ? raw : `assets/sprites/${raw.replace(/^assets\//, "")}`;
  const absolute = path.resolve(PROJECT_PATH, relative);
  const root = path.resolve(PROJECT_PATH, "assets", "sprites");
  if (!absolute.startsWith(root) || !fs.existsSync(absolute) || !fs.statSync(absolute).isFile()) return "";
  return `/assets/${relative.split("/").map(encodeURIComponent).join("/")}`;
}

function cardAssetUrl(card) {
  const direct = publicAssetUrl(card.icon);
  if (direct) return direct;
  const catalog = loadCardCatalogIndex();
  for (const value of [card.id, card.name, card.nick]) {
    const catalogPath = catalog.get(normalizedCatalogKey(value));
    const resolved = publicAssetUrl(catalogPath);
    if (resolved) return resolved;
  }
  return "";
}

function leaderboardHtml() {
  const snapshot = leaderboardSnapshot();
  const best = snapshot.players[0] || null;
  const maxScore = Math.max(1, ...snapshot.players.map((run) => safeNumber(run.score)));
  const topRows = snapshot.players.map((run, index) => {
    const width = Math.max(4, Math.round((safeNumber(run.score) / maxScore) * 100));
    const deck = (run.cards || []).slice(0, 8).map((card) => {
      const src = cardAssetUrl(card);
      const label = `${escapeHtml(card.name)} x${card.count}`;
      return `<span class="card">${src ? `<img src="${escapeHtml(src)}" alt="">` : ""}<b>${label}</b></span>`;
    }).join("");
    return `<article class="runner ${index === 0 ? "winner" : ""}">
      <div class="rank">#${index + 1}</div>
      <div class="runner-main">
        <h2>${escapeHtml(run.player)}</h2>
        <p>${escapeHtml(run.manifestation)} + ${escapeHtml(run.spectrum)} | v${escapeHtml(run.version || "?")} | ${escapeHtml(run.result || "Run")}</p>
        <div class="bar"><i style="width:${width}%"></i></div>
        <div class="metrics">
          <span>Score <b>${Math.round(safeNumber(run.score))}</b></span>
          <span>Tempo <b>${escapeHtml(run.duration || `${run.durationSeconds}s`)}</b></span>
          <span>Abates <b>${Math.round(safeNumber(run.kills))}</b></span>
          <span>Boss <b>${Math.round(safeNumber(run.bossDamage))}</b></span>
          <span>Deck <b>${Math.round(safeNumber(run.cardsTotal))}</b></span>
        </div>
        <div class="deck">${deck || "<em>Sem cartas registradas</em>"}</div>
      </div>
    </article>`;
  }).join("");
  const recentRows = snapshot.recent.slice(0, 20).map((run) => `<tr><td>${escapeHtml(run.player)}</td><td>${escapeHtml(run.version || "?")}</td><td>${escapeHtml(run.duration || "")}</td><td>${Math.round(safeNumber(run.kills))}</td><td>${Math.round(safeNumber(run.bossDamage))}</td><td>${Math.round(safeNumber(run.score))}</td></tr>`).join("");
  return `<!doctype html>
<html lang="pt-BR">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Ruptura Temporal - Ranking QA</title>
  <style>
    :root{color-scheme:dark;--cyan:#00ffd5;--pink:#ff3df2;--bg:#05070d;--panel:#0d1524}
    *{box-sizing:border-box}body{margin:0;background:radial-gradient(circle at 50% -10%,#163445 0,#080b13 38%,#030409 100%);color:#eaffff;font-family:Inter,Segoe UI,Arial,sans-serif}
    header{padding:34px clamp(18px,4vw,58px);border-bottom:1px solid rgba(0,255,213,.24);background:linear-gradient(90deg,rgba(0,255,213,.08),rgba(255,61,242,.06))}
    h1{margin:0;font-size:clamp(26px,5vw,58px);letter-spacing:0;text-shadow:0 0 22px rgba(0,255,213,.28)}p{color:#aac4d8}
    main{display:grid;gap:22px;padding:24px clamp(14px,3vw,42px) 42px}.hero{display:grid;grid-template-columns:1.1fr .9fr;gap:18px}
    .panel,.runner{border:1px solid rgba(0,255,213,.30);background:linear-gradient(145deg,rgba(13,21,36,.92),rgba(5,7,13,.92));box-shadow:0 18px 54px rgba(0,0,0,.34),0 0 34px rgba(0,255,213,.08);border-radius:12px;padding:18px}
    .champ h2{font-size:clamp(24px,4vw,44px);margin:6px 0}.big{font-size:48px;color:var(--cyan);font-weight:800}.grid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px}
    .stat{padding:12px;border:1px solid rgba(255,255,255,.08);background:rgba(255,255,255,.035);border-radius:8px}.stat b{display:block;color:white;font-size:24px}
    .runner{display:grid;grid-template-columns:54px 1fr;gap:14px}.runner.winner{border-color:rgba(255,61,242,.72)}.rank{font-size:24px;color:var(--pink);font-weight:900}
    .runner h2{margin:0 0 4px}.runner p{margin:0 0 10px}.bar{height:10px;background:#172133;border-radius:999px;overflow:hidden}.bar i{display:block;height:100%;background:linear-gradient(90deg,var(--cyan),var(--pink));box-shadow:0 0 18px var(--cyan)}
    .metrics{display:flex;flex-wrap:wrap;gap:10px;margin:12px 0}.metrics span{padding:8px 10px;background:rgba(0,255,213,.07);border:1px solid rgba(0,255,213,.16);border-radius:8px}.metrics b{color:white}
    .deck{display:flex;gap:8px;flex-wrap:wrap}.card{display:flex;align-items:center;gap:6px;min-height:38px;padding:5px 8px;border:1px solid rgba(255,255,255,.10);border-radius:8px;background:rgba(255,255,255,.045)}.card img{width:28px;height:38px;object-fit:cover;border-radius:3px}
    table{width:100%;border-collapse:collapse}td,th{padding:10px;border-bottom:1px solid rgba(255,255,255,.08);text-align:left}th{color:var(--cyan)}
    @media(max-width:860px){.hero{grid-template-columns:1fr}.grid{grid-template-columns:repeat(2,minmax(0,1fr))}.runner{grid-template-columns:1fr}.rank{font-size:18px}}
  </style>
</head>
<body>
  <header><h1>Ranking Ruptura Temporal</h1><p>Comparativo vivo das runs enviadas pelo QA. A ficha preserva versao, deck, boss, tempo e sinais de balanceamento.</p></header>
  <main>
    <section class="hero">
      <div class="panel champ">
        <span>Melhor player atual</span>
        <h2>${best ? escapeHtml(best.player) : "Sem runs ainda"}</h2>
        <div class="big">${best ? Math.round(safeNumber(best.score)) : 0}</div>
        <p>${best ? `${escapeHtml(best.manifestation)} + ${escapeHtml(best.spectrum)} | v${escapeHtml(best.version || "?")}` : "Aguardando a primeira run."}</p>
      </div>
      <div class="panel">
        <div class="grid">
          <div class="stat"><span>Runs</span><b>${snapshot.recent.length}</b></div>
          <div class="stat"><span>Players</span><b>${snapshot.players.length}</b></div>
          <div class="stat"><span>Maior boss</span><b>${Math.max(0, ...snapshot.recent.map((run) => safeNumber(run.bossDamage))).toFixed(0)}</b></div>
          <div class="stat"><span>Maior tempo</span><b>${Math.max(0, ...snapshot.recent.map((run) => safeNumber(run.durationSeconds))).toFixed(0)}s</b></div>
        </div>
      </div>
    </section>
    <section>${topRows || '<div class="panel">Nenhuma run enviada ainda.</div>'}</section>
    <section class="panel"><h2>Historico recente</h2><table><thead><tr><th>Player</th><th>Versao</th><th>Tempo</th><th>Abates</th><th>Boss</th><th>Score</th></tr></thead><tbody>${recentRows}</tbody></table></section>
  </main>
</body>
</html>`;
}

function assetContentType(filePath) {
  const ext = path.extname(filePath).toLowerCase();
  if (ext === ".png") return "image/png";
  if (ext === ".jpg" || ext === ".jpeg") return "image/jpeg";
  if (ext === ".webp") return "image/webp";
  return "application/octet-stream";
}

function sendAsset(res, assetPath) {
  const clean = decodeURIComponent(assetPath).replace(/\\/g, "/");
  if (clean.includes("..") || !clean.startsWith("assets/sprites/")) {
    sendJson(res, 404, { error: "asset not found" });
    return;
  }
  const absolute = path.resolve(PROJECT_PATH, clean);
  const root = path.resolve(PROJECT_PATH, "assets", "sprites");
  if (!absolute.startsWith(root) || !fs.existsSync(absolute) || !fs.statSync(absolute).isFile()) {
    sendJson(res, 404, { error: "asset not found" });
    return;
  }
  const body = fs.readFileSync(absolute);
  res.writeHead(200, {
    "Access-Control-Allow-Origin": "*",
    "Cache-Control": "public, max-age=86400",
    "Content-Type": assetContentType(absolute),
    "Content-Length": body.length
  });
  res.end(body);
}

async function route(req, res) {
  if (req.method === "OPTIONS") {
    sendJson(res, 204, {});
    return;
  }

  const url = new URL(req.url, `http://${req.headers.host}`);

  if (req.method === "GET" && url.pathname === "/favicon.ico") {
    res.writeHead(204, {
      "Access-Control-Allow-Origin": "*",
      "Cache-Control": "public, max-age=86400"
    });
    res.end();
    return;
  }

  if (req.method === "GET" && url.pathname === "/health") {
    const readyStandby = warmStandbyRooms().length;
    sendJson(res, 200, {
      ok: true,
      rooms: activeRooms().length,
      standby: readyStandby,
      standbyStarting: Math.max(0, standbyRooms().length - readyStandby),
      streams: STREAMING_ENABLED ? streams.size : 0,
      runs: leaderboardSnapshot().recent.length,
      protocols: STREAMING_ENABLED ? ["rtmp-hls", "frame-mjpeg", "http-mjpeg"] : [],
      streaming: STREAMING_ENABLED,
      playerProgressStore: playerProgressStoreState.mode,
      project: projectIdentity()
    });
    return;
  }

  if (req.method === "POST" && url.pathname === "/players/identity/create") {
    let payload;
    try {
      payload = await readJson(req, 32 * 1024);
    } catch (_error) {
      sendJson(res, 400, { ok: false, error: "invalid identity payload" });
      return;
    }
    const ip = clientIp(req);
    const rate = progressRateAllowed(ip, "", "create");
    if (!rate.allowed) {
      res.setHeader("Retry-After", String(rate.retryAfterSeconds));
      sendJson(res, 429, { ok: false, error: "identity temporarily unavailable" });
      return;
    }
    const store = loadPlayerProgressStore();
    if (!store) {
      progressStoreUnavailable(res);
      return;
    }
    const identity = newPlayerProgressIdentity(payload);
    const authToken = issueIdentityToken(identity);
    const recovery = identity.recoveryCode;
    delete identity.recoveryCode;
    store.identities[identity.playerId] = identity;
    store.recoveryIndex[identity.recoveryHash] = identity.playerId;
    if (!savePlayerProgressStore(store)) {
      progressStoreUnavailable(res);
      return;
    }
    sendJson(res, 201, {
      ok: true,
      player_id: identity.playerId,
      auth_token: authToken,
      recovery_code: recovery,
      unlocks: defaultProgressSnapshot(identity)
    });
    return;
  }

  if (req.method === "POST" && url.pathname === "/players/identity/claim") {
    let payload;
    try {
      payload = await readJson(req, 32 * 1024);
    } catch (_error) {
      sendJson(res, 400, { ok: false, error: "invalid identity claim" });
      return;
    }
    const ip = clientIp(req);
    const rate = progressRateAllowed(ip, "", "claim");
    if (!rate.allowed) {
      res.setHeader("Retry-After", String(rate.retryAfterSeconds));
      sendJson(res, 429, { ok: false, error: "recovery temporarily unavailable" });
      return;
    }
    const store = loadPlayerProgressStore();
    if (!store) {
      progressStoreUnavailable(res);
      return;
    }
    const identity = findIdentityByRecovery(store, payload && payload.recovery_code);
    if (!identity) {
      sendJson(res, 401, { ok: false, error: "recovery unavailable" });
      return;
    }
    const authToken = issueIdentityToken(identity);
    const nickname = String(payload.nickname || "").trim().slice(0, 32);
    if (nickname) identity.nickname = nickname;
    if (!savePlayerProgressStore(store)) {
      progressStoreUnavailable(res);
      return;
    }
    sendJson(res, 200, {
      ok: true,
      player_id: identity.playerId,
      auth_token: authToken,
      unlocks: defaultProgressSnapshot(identity)
    });
    return;
  }

  if (req.method === "POST" && url.pathname === "/players/unlocks/events") {
    let payload;
    try {
      payload = await readJson(req, 128 * 1024);
    } catch (_error) {
      sendJson(res, 400, { ok: false, error: "invalid progress events" });
      return;
    }
    const ip = clientIp(req);
    const requestedEvents = Array.isArray(payload && payload.events) ? payload.events : [];
    const ipRate = progressRateAllowed(ip, "", "events_ip", requestedEvents.length);
    if (!ipRate.allowed) {
      res.setHeader("Retry-After", String(ipRate.retryAfterSeconds));
      sendJson(res, 429, { ok: false, error: "progress temporarily unavailable" });
      return;
    }
    const store = loadPlayerProgressStore();
    if (!store) {
      progressStoreUnavailable(res);
      return;
    }
    const identity = authenticatePlayerProgress(store, payload && payload.player_id, payload && payload.auth_token);
    if (!identity) {
      sendJson(res, 401, { ok: false, error: "invalid identity token" });
      return;
    }
    const identityRate = progressRateAllowed(ip, identity.playerId, "events_identity", requestedEvents.length);
    if (!identityRate.allowed) {
      res.setHeader("Retry-After", String(identityRate.retryAfterSeconds));
      sendJson(res, 429, { ok: false, error: "progress temporarily unavailable" });
      return;
    }
    const accepted = [];
    const duplicates = [];
    const rejected = [];
    const rejectedDetails = [];
    const events = requestedEvents.slice(0, PLAYER_PROGRESS_EVENT_LIMIT);
    for (const event of events) {
      const result = applyPlayerProgressEvent(identity, event);
      if (result.ok && result.duplicate) duplicates.push(result.eventId);
      else if (result.ok) accepted.push(result.eventId);
      else if (result.eventId) {
        rejected.push(result.eventId);
        rejectedDetails.push({ event_id: result.eventId, reason: String(result.reason || "rejected").slice(0, 48), permanent: result.permanent !== false });
      }
    }
    if (!savePlayerProgressStore(store)) {
      progressStoreUnavailable(res);
      return;
    }
    sendJson(res, 200, {
      ok: true,
      accepted_event_ids: accepted,
      duplicate_event_ids: duplicates,
      rejected_event_ids: rejected,
      rejected_events: rejectedDetails,
      unlocks: defaultProgressSnapshot(identity)
    });
    return;
  }

  if (req.method === "GET" && url.pathname === "/updates/android/latest") {
    const currentVersionCode = Math.max(0, Math.floor(Number(url.searchParams.get("version_code")) || 0));
    res.setHeader("Cache-Control", "no-store, max-age=0");
    sendJson(res, 200, androidUpdatePublic(currentVersionCode));
    return;
  }

  if (req.method === "GET" && url.pathname === "/updates/windows/latest") {
    const currentVersionCode = Math.max(0, Math.floor(Number(url.searchParams.get("version_code")) || 0));
    res.setHeader("Cache-Control", "no-store, max-age=0");
    sendJson(res, 200, updatePublic("windows", currentVersionCode));
    return;
  }

  if (req.method === "GET" && url.pathname === "/updates/linux/latest") {
    const currentVersionCode = Math.max(0, Math.floor(Number(url.searchParams.get("version_code")) || 0));
    res.setHeader("Cache-Control", "no-store, max-age=0");
    sendJson(res, 200, updatePublic("linux", currentVersionCode));
    return;
  }

  if (req.method === "GET" && url.pathname === "/updates/content/latest") {
    const currentContentVersionCode = Math.max(0, Math.floor(Number(url.searchParams.get("content_version_code")) || 0));
    const gameVersionCode = Math.max(0, Math.floor(Number(url.searchParams.get("version_code")) || 0));
    res.setHeader("Cache-Control", "no-store, max-age=0");
    sendJson(res, 200, contentUpdatePublic(currentContentVersionCode, gameVersionCode, url.searchParams.get("platform") || ""));
    return;
  }

  if (req.method === "GET" && url.pathname === "/updates/unlocks/veteran") {
    res.setHeader("Cache-Control", "no-store, max-age=0");
    sendJson(res, 200, veteranUnlockSnapshot(url.searchParams));
    return;
  }

  if (req.method === "GET" && url.pathname === "/umbra/mind/latest") {
    res.setHeader("Cache-Control", "no-store, max-age=0");
    sendJson(res, 200, buildUmbraMind(leaderboardSnapshot(), url.searchParams));
    return;
  }

  if (req.method === "GET" && url.pathname === "/umbra/observatory/latest") {
    res.setHeader("Cache-Control", "no-store, max-age=0");
    sendJson(res, 200, leaderboardSnapshot().observatory);
    return;
  }

  const androidApkMatch = url.pathname.match(/^\/updates\/android\/download\/([^/]+)$/);
  if ((req.method === "GET" || req.method === "HEAD") && androidApkMatch) {
    sendAndroidApk(req, res, androidApkMatch[1]);
    return;
  }

  const windowsExeMatch = url.pathname.match(/^\/updates\/windows\/download\/([^/]+)$/);
  if ((req.method === "GET" || req.method === "HEAD") && windowsExeMatch) {
    sendUpdateFile(req, res, "windows", windowsExeMatch[1]);
    return;
  }

  const linuxExeMatch = url.pathname.match(/^\/updates\/linux\/download\/([^/]+)$/);
  if ((req.method === "GET" || req.method === "HEAD") && linuxExeMatch) {
    sendUpdateFile(req, res, "linux", linuxExeMatch[1]);
    return;
  }

  const contentPackMatch = url.pathname.match(/^\/updates\/content\/download\/([^/]+)$/);
  if ((req.method === "GET" || req.method === "HEAD") && contentPackMatch) {
    sendContentPack(req, res, contentPackMatch[1]);
    return;
  }

  if (req.method === "POST" && url.pathname === "/runs/start") {
    const ip = clientIp(req);
    const blocked = isSecurityBlocked(ip);
    if (blocked.blocked) {
      res.setHeader("Retry-After", String(blocked.retryAfterSeconds));
      sendJson(res, 429, { ok: false, error: "ranking temporarily locked", retry_after_seconds: blocked.retryAfterSeconds });
      return;
    }
    let payload;
    try {
      payload = await readJson(req, 64 * 1024);
    } catch (_error) {
      recordSecurityStrike(ip, ["invalid_run_session_start"], { version: "unknown" });
      sendJson(res, 400, { ok: false, error: "invalid run session start" });
      return;
    }
    const session = createRunSession(ip, payload);
    sendJson(res, 201, {
      ok: true,
      session_id: session.sessionId,
      session_token: session.token,
      checkpoint_interval_seconds: session.checkpointIntervalSeconds
    });
    return;
  }

  if (req.method === "POST" && url.pathname === "/runs/checkpoint") {
    const ip = clientIp(req);
    const blocked = isSecurityBlocked(ip);
    if (blocked.blocked) {
      res.setHeader("Retry-After", String(blocked.retryAfterSeconds));
      sendJson(res, 429, { ok: false, error: "ranking temporarily locked", retry_after_seconds: blocked.retryAfterSeconds });
      return;
    }
    let payload;
    try {
      payload = await readJson(req, 128 * 1024);
    } catch (_error) {
      recordSecurityStrike(ip, ["invalid_run_checkpoint"], { version: "unknown" });
      sendJson(res, 400, { ok: false, error: "invalid run checkpoint" });
      return;
    }
    const result = updateRunSession(ip, payload);
    if (!result.ok && result.reasons.some((reason) => reason.includes("token") || reason.includes("session_not_found") || reason.includes("ip_mismatch"))) {
      recordSecurityStrike(ip, result.reasons, payload);
    }
    sendJson(res, result.reasons.length ? 202 : 200, {
      ok: result.reasons.length === 0,
      accepted: true,
      reasons: result.reasons,
      checkpoint_interval_seconds: RUN_SESSION_CHECKPOINT_INTERVAL_SECONDS
    });
    return;
  }

  if (req.method === "POST" && url.pathname === "/runs") {
    const ip = clientIp(req);
    const blocked = isSecurityBlocked(ip);
    if (blocked.blocked) {
      res.setHeader("Retry-After", String(blocked.retryAfterSeconds));
      sendJson(res, 429, { ok: false, error: "ranking temporarily locked", retry_after_seconds: blocked.retryAfterSeconds });
      return;
    }
    const rate = registerRunReportAttempt(ip);
    if (rate.limited) {
      res.setHeader("Retry-After", String(rate.retryAfterSeconds));
      sendJson(res, 429, { ok: false, error: "too many ranking reports", retry_after_seconds: rate.retryAfterSeconds });
      return;
    }
    let payload;
    try {
      payload = await readJson(req, RUN_REPORT_MAX_BYTES);
    } catch (error) {
      recordSecurityStrike(ip, ["invalid_or_oversized_payload"], { version: "unknown" });
      sendJson(res, 400, { ok: false, error: "invalid run report" });
      return;
    }
    const run = recordRun(payload, ip);
    if (run.suspicious) {
      recordSecurityStrike(ip, run.suspicionReasons, run);
    }
    sendJson(res, run.suspicious ? 202 : 201, {
      ok: true,
      accepted: true,
      rankEligible: run.rankEligible !== false,
      run,
      leaderboardUrl: `${STREAM_MANAGER_PUBLIC_BASE_URL}/leaderboard`,
      runUrl: leaderboardRunUrl(run)
    });
    return;
  }

  if (req.method === "GET" && url.pathname === "/runs") {
    sendJson(res, 200, leaderboardSnapshot());
    return;
  }

  if (req.method === "GET" && (url.pathname === "/leaderboard" || url.pathname.startsWith("/leaderboard/"))) {
    sendHtml(res, 200, renderLeaderboardSite({
      pathname: url.pathname,
      snapshot: leaderboardSnapshot(),
      cardAssetUrl,
      publicAssetUrl
    }));
    return;
  }

  const assetMatch = url.pathname.match(/^\/assets\/(.+)$/);
  if (req.method === "GET" && assetMatch) {
    sendAsset(res, assetMatch[1]);
    return;
  }

  if (req.method === "POST" && url.pathname === "/streams") {
    if (!STREAMING_ENABLED) {
      sendStreamingDisabled(res);
      return;
    }
    const payload = await readJson(req);
    if (streams.size >= STREAM_MAX_ACTIVE) {
      sendJson(res, 429, { ok: false, error: "stream capacity reached", active: streams.size, limit: STREAM_MAX_ACTIVE });
      return;
    }
    sendJson(res, 201, streamPublic(createStream(payload)));
    return;
  }

  const streamMatch = url.pathname.match(/^\/streams\/([a-zA-Z0-9_-]+)$/);
  if (req.method === "GET" && streamMatch) {
    if (!STREAMING_ENABLED) {
      sendStreamingDisabled(res);
      return;
    }
    const stream = streams.get(streamMatch[1]);
    if (!stream) {
      sendJson(res, 404, { error: "stream not found" });
      return;
    }
    if (url.searchParams.get("format") === "json") {
      sendJson(res, 200, streamPublic(stream));
    } else {
      sendHtml(res, 200, streamViewerHtml(stream));
    }
    return;
  }

  if (req.method === "DELETE" && streamMatch) {
    if (!STREAMING_ENABLED) {
      sendStreamingDisabled(res);
      return;
    }
    const stopped = closeStream(streamMatch[1]);
    sendJson(res, stopped ? 200 : 404, { stopped });
    return;
  }

  const streamMjpegPublishMatch = url.pathname.match(/^\/streams\/([a-zA-Z0-9_-]+)\/mjpeg-publish$/);
  if (streamMjpegPublishMatch) {
    if (!STREAMING_ENABLED) {
      sendStreamingDisabled(res);
      return;
    }
    const stream = streams.get(streamMjpegPublishMatch[1]);
    if (!stream) {
      sendJson(res, 404, { error: "stream not found" });
      return;
    }
    if (req.method !== "POST") {
      sendJson(res, 405, { error: "method not allowed" });
      return;
    }
    refreshStreamTtl(stream);
    res.writeHead(200, {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
      "Connection": "keep-alive"
    });
    let published = 0;
    req.on("data", (chunk) => {
      published += publishMjpegChunk(stream, chunk);
    });
    req.on("end", () => {
      if (!res.destroyed) {
        res.end(JSON.stringify({ ok: true, id: stream.id, published, frameCount: stream.frameCount }));
      }
    });
    req.on("error", () => {
      if (!res.destroyed) res.end();
    });
    return;
  }

  const streamFrameMatch = url.pathname.match(/^\/streams\/([a-zA-Z0-9_-]+)\/frame$/);
  if (streamFrameMatch) {
    if (!STREAMING_ENABLED) {
      sendStreamingDisabled(res);
      return;
    }
    const stream = streams.get(streamFrameMatch[1]);
    if (!stream) {
      sendJson(res, 404, { error: "stream not found" });
      return;
    }
    if (req.method === "POST") {
      let frame;
      try {
        frame = await readBinary(req);
      } catch (error) {
        const status = error && error.statusCode === 413 ? 413 : 400;
        sendJson(res, status, { ok: false, error: error.message || "invalid frame" });
        return;
      }
      if (!frame.length) {
        sendJson(res, 400, { error: "empty frame" });
        return;
      }
      const seq = Number(req.headers["x-frame-seq"]) || 0;
      const accepted = publishFrame(stream, frame, contentTypeForFrame(req), seq);
      sendJson(res, 202, { ok: true, accepted, id: stream.id, frameCount: stream.frameCount, framesPerSecond: stream.framesPerSecond, bytesReceived: stream.bytesReceived, lastFrameAt: stream.lastFrameAt, lastFrameSeq: stream.lastFrameSeq });
      return;
    }
    if (req.method === "GET") {
      sendLatestFrame(res, stream);
      return;
    }
  }

  const streamMjpegMatch = url.pathname.match(/^\/streams\/([a-zA-Z0-9_-]+)\/mjpeg$/);
  if (req.method === "GET" && streamMjpegMatch) {
    if (!STREAMING_ENABLED) {
      sendStreamingDisabled(res);
      return;
    }
    const stream = streams.get(streamMjpegMatch[1]);
    if (!stream) {
      sendJson(res, 404, { error: "stream not found" });
      return;
    }
    sendMjpegStream(req, res, stream);
    return;
  }

  if (req.method === "POST" && url.pathname === "/rooms") {
    const payload = await readJson(req);
    const ownerName = String(payload.name || "host");
    const options = {
      roomName: payload.roomName || payload.room_name || payload.title || "",
      password: payload.password || ""
    };
    const room = claimWarmStandby(ownerName, options) || startRoom(ownerName, options);
    await waitForRoomReady(room);
    sendJson(res, 201, roomPublic(room));
    return;
  }

  if (req.method === "GET" && url.pathname === "/rooms") {
    res.setHeader("Cache-Control", "no-store, max-age=0");
    sendJson(res, 200, { rooms: listAvailableRooms() });
    return;
  }

  if (req.method === "GET" && url.pathname === "/rooms/available") {
    const room = availableRoom();
    if (!room) {
      sendJson(res, 404, { error: "no available rooms" });
      return;
    }
    sendJson(res, 200, roomPublic(room));
    return;
  }

  const joinMatch = url.pathname.match(/^\/rooms\/([A-F0-9]{6})\/join$/);
  if (req.method === "POST" && joinMatch) {
    let payload = {};
    try {
      payload = await readJson(req);
    } catch (_error) {
      payload = {};
    }
    const candidate = roomByCode(joinMatch[1]);
    if (candidate && candidate.passwordHash && !roomPasswordMatches(candidate, payload.password || "")) {
      sendJson(res, 403, { error: "invalid password", locked: true });
      return;
    }
    const room = reserveRoom(candidate, payload);
    if (!room) {
      sendJson(res, 404, { error: "room not available" });
      return;
    }
    sendJson(res, 200, roomPublic(room));
    return;
  }

  const heartbeatMatch = url.pathname.match(/^\/rooms\/([A-F0-9]{6})\/heartbeat$/);
  if (req.method === "POST" && heartbeatMatch) {
    const room = roomByCode(heartbeatMatch[1]);
    if (!room || room.standby || room.stopping) {
      sendJson(res, 404, { error: "room not found" });
      return;
    }
    let payload = {};
    try {
      payload = await readJson(req, 8 * 1024);
    } catch (_error) {
      payload = {};
    }
    room.heartbeatCount = (room.heartbeatCount || 0) + 1;
    room.lastHeartbeatAt = Date.now();
    const role = String(payload.role || "unknown").slice(0, 24);
    const mode = String(payload.mode || "unknown").slice(0, 48);
    const peerId = Number.isFinite(Number(payload.peer_id)) ? Number(payload.peer_id) : 0;
    if (role.toLowerCase() === "owner") {
      room.ownerHeartbeatAt = Date.now();
      scheduleRoomOwnerWatchdog(room);
    }
    touchRoom(room, "heartbeat", {
      count: room.heartbeatCount,
      role,
      mode,
      peerId
    });
    sendJson(res, 200, { ok: true, room: roomPublic(room), expiresInMs: roomPublic(room).expiresInMs });
    return;
  }

  const getMatch = url.pathname.match(/^\/rooms\/([A-F0-9]{6})$/);
  if (req.method === "GET" && getMatch) {
    const room = roomByCode(getMatch[1]);
    if (!room) {
      sendJson(res, 404, { error: "room not found" });
      return;
    }
    sendJson(res, 200, roomPublic(room));
    return;
  }

  const deleteMatch = url.pathname.match(/^\/rooms\/([A-F0-9]{6})$/);
  if (req.method === "DELETE" && deleteMatch) {
    const stopped = stopRoom(deleteMatch[1], "delete request");
    sendJson(res, stopped ? 200 : 404, { stopped });
    scheduleWarmStandbyRefill();
    return;
  }

  sendJson(res, 404, { error: "not found" });
}

const server = http.createServer((req, res) => {
  route(req, res).catch((error) => {
    console.error(error);
    sendJson(res, 500, { error: error.message });
  });
});

server.listen(MANAGER_PORT, MANAGER_BIND, () => {
  console.log(`ruptura relay manager listening on :${MANAGER_PORT}`);
  console.log(`rooms will advertise ${ROOM_HOST}:${ROOM_PORT_START}-${ROOM_PORT_END}`);
  repairBenignLeaderboardAudits();
  leaderboardSnapshot(); // Fix the baseline before accepting new reports.
  ensureWarmStandby();
});
