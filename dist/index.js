// server/index.ts
import "dotenv/config";
import express2 from "express";

// server/routes.ts
import { createServer } from "http";
import { z } from "zod";

// server/auth.ts
import { createHmac, timingSafeEqual } from "node:crypto";
var SESSION_COOKIE = "displini_session";
var SESSION_TTL_MS = 24 * 60 * 60 * 1e3;
var REMEMBER_TTL_MS = 30 * 24 * 60 * 60 * 1e3;
function getSessionSecret() {
  const secret = process.env.SESSION_SECRET?.trim();
  if (secret && secret.length >= 32) {
    return secret;
  }
  if (process.env.NODE_ENV !== "production") {
    return "displini-dev-session-secret-change-in-production";
  }
  return null;
}
function sign(value, secret) {
  return createHmac("sha256", secret).update(value).digest("base64url");
}
function encodeSession(payload, secret) {
  const body = Buffer.from(JSON.stringify(payload)).toString("base64url");
  const signature = sign(body, secret);
  return `${body}.${signature}`;
}
function decodeSession(token, secret) {
  const [body, signature] = token.split(".");
  if (!body || !signature) {
    return null;
  }
  const expected = sign(body, secret);
  const sigBuffer = Buffer.from(signature);
  const expectedBuffer = Buffer.from(expected);
  if (sigBuffer.length !== expectedBuffer.length || !timingSafeEqual(sigBuffer, expectedBuffer)) {
    return null;
  }
  try {
    const payload = JSON.parse(
      Buffer.from(body, "base64url").toString("utf8")
    );
    if (typeof payload.email !== "string" || typeof payload.exp !== "number" || payload.exp <= Date.now()) {
      return null;
    }
    return payload;
  } catch {
    return null;
  }
}
function parseCookies(req) {
  const header = req.headers.cookie;
  if (!header) {
    return {};
  }
  const cookies = {};
  for (const part of header.split(";")) {
    const [rawKey, ...rawValue] = part.trim().split("=");
    if (!rawKey) continue;
    cookies[rawKey] = decodeURIComponent(rawValue.join("="));
  }
  return cookies;
}
function isDemoAuthEnabled() {
  const email = process.env.DEMO_AUTH_EMAIL?.trim();
  const password = process.env.DEMO_AUTH_PASSWORD;
  if (!email || !password) {
    return false;
  }
  if (process.env.NODE_ENV === "production") {
    return process.env.ALLOW_DEMO_AUTH === "true";
  }
  return true;
}
function validateDemoCredentials(email, password) {
  if (!isDemoAuthEnabled()) {
    return false;
  }
  const expectedEmail = process.env.DEMO_AUTH_EMAIL?.trim().toLowerCase() ?? "";
  const expectedPassword = process.env.DEMO_AUTH_PASSWORD ?? "";
  const normalizedEmail = email.trim().toLowerCase();
  if (normalizedEmail.length !== expectedEmail.length) {
    return false;
  }
  if (password.length !== expectedPassword.length) {
    return false;
  }
  const emailMatch = timingSafeEqual(
    Buffer.from(normalizedEmail),
    Buffer.from(expectedEmail)
  );
  const passwordMatch = timingSafeEqual(
    Buffer.from(password),
    Buffer.from(expectedPassword)
  );
  return emailMatch && passwordMatch;
}
function setSessionCookie(res, email, remember = false) {
  const secret = getSessionSecret();
  if (!secret) {
    return false;
  }
  const ttlMs = remember ? REMEMBER_TTL_MS : SESSION_TTL_MS;
  const token = encodeSession(
    { email, exp: Date.now() + ttlMs },
    secret
  );
  res.cookie(SESSION_COOKIE, token, {
    httpOnly: true,
    secure: process.env.NODE_ENV === "production",
    sameSite: "lax",
    ...remember ? { maxAge: REMEMBER_TTL_MS } : {},
    path: "/"
  });
  return true;
}
function clearSessionCookie(res) {
  res.clearCookie(SESSION_COOKIE, {
    httpOnly: true,
    secure: process.env.NODE_ENV === "production",
    sameSite: "lax",
    path: "/"
  });
}
function getSessionEmail(req) {
  const secret = getSessionSecret();
  if (!secret) {
    return null;
  }
  const token = parseCookies(req)[SESSION_COOKIE];
  if (!token) {
    return null;
  }
  const payload = decodeSession(token, secret);
  return payload?.email ?? null;
}
function isAuthConfigured() {
  return getSessionSecret() !== null;
}

// server/security.ts
var WINDOW_MS = 15 * 60 * 1e3;
var MAX_REQUESTS = 30;
var rateLimitStore = /* @__PURE__ */ new Map();
function getClientIp(req) {
  const forwarded = req.headers["x-forwarded-for"];
  if (typeof forwarded === "string" && forwarded.length > 0) {
    return forwarded.split(",")[0]?.trim() || "unknown";
  }
  return req.socket.remoteAddress || "unknown";
}
function applySecurityHeaders(_req, res, next) {
  res.setHeader("X-Content-Type-Options", "nosniff");
  res.setHeader("X-Frame-Options", "DENY");
  res.setHeader("Referrer-Policy", "strict-origin-when-cross-origin");
  res.setHeader("X-DNS-Prefetch-Control", "off");
  res.setHeader(
    "Permissions-Policy",
    "camera=(), microphone=(), geolocation=()"
  );
  if (process.env.NODE_ENV === "production") {
    res.setHeader(
      "Strict-Transport-Security",
      "max-age=31536000; includeSubDomains"
    );
  }
  next();
}
function createRateLimiter(maxRequests = MAX_REQUESTS) {
  return (req, res, next) => {
    const key = getClientIp(req);
    const now = Date.now();
    const entry = rateLimitStore.get(key);
    if (!entry || now >= entry.resetAt) {
      rateLimitStore.set(key, { count: 1, resetAt: now + WINDOW_MS });
      next();
      return;
    }
    if (entry.count >= maxRequests) {
      res.status(429).json({
        success: false,
        message: "Too many requests. Please try again later."
      });
      return;
    }
    entry.count += 1;
    next();
  };
}
setInterval(() => {
  const now = Date.now();
  for (const [key, entry] of Array.from(rateLimitStore.entries())) {
    if (now >= entry.resetAt) {
      rateLimitStore.delete(key);
    }
  }
}, WINDOW_MS).unref();

// server/routes.ts
var newsletterRateLimit = createRateLimiter(10);
var authRateLimit = createRateLimiter(20);
var emailSchema = z.string().trim().toLowerCase().email().max(254);
var loginSchema = z.object({
  email: emailSchema,
  password: z.string().min(1).max(128),
  rememberMe: z.boolean().optional().default(false)
});
function genericErrorMessage() {
  return process.env.NODE_ENV === "production" ? "Something went wrong. Please try again later." : "Request failed";
}
async function registerRoutes(app2) {
  app2.post(
    "/api/auth/login",
    authRateLimit,
    (req, res) => {
      if (!isAuthConfigured()) {
        return res.status(503).json({
          success: false,
          message: "Authentication is not configured on the server."
        });
      }
      if (!isDemoAuthEnabled()) {
        return res.status(503).json({
          success: false,
          message: "Sign-in is not available yet."
        });
      }
      const parsed = loginSchema.safeParse(req.body);
      if (!parsed.success) {
        return res.status(400).json({
          success: false,
          message: "Invalid email or password."
        });
      }
      const { email, password, rememberMe } = parsed.data;
      if (!validateDemoCredentials(email, password)) {
        return res.status(401).json({
          success: false,
          message: "Invalid email or password."
        });
      }
      if (!setSessionCookie(res, email, rememberMe)) {
        return res.status(503).json({
          success: false,
          message: "Authentication is not configured on the server."
        });
      }
      return res.json({
        success: true,
        user: { email }
      });
    }
  );
  app2.get("/api/auth/me", (req, res) => {
    const email = getSessionEmail(req);
    res.json({ user: email ? { email } : null });
  });
  app2.post("/api/auth/logout", (_req, res) => {
    clearSessionCookie(res);
    res.json({ success: true });
  });
  app2.post(
    "/api/newsletter/subscribe",
    newsletterRateLimit,
    async (req, res) => {
      try {
        const parsed = emailSchema.safeParse(req.body?.email);
        if (!parsed.success) {
          return res.status(400).json({
            success: false,
            message: "Invalid email address"
          });
        }
        const email = parsed.data;
        if (process.env.NODE_ENV !== "production") {
          console.log("Newsletter subscription received");
        }
        res.json({
          success: true,
          message: "Successfully subscribed to newsletter"
        });
      } catch (error) {
        console.error("Error subscribing to newsletter:", error);
        res.status(500).json({
          success: false,
          message: genericErrorMessage()
        });
      }
    }
  );
  const httpServer = createServer(app2);
  return httpServer;
}

// server/vite.ts
import express from "express";
import fs from "fs";
import path from "path";
import { createServer as createViteServer, createLogger } from "vite";
import { nanoid } from "nanoid";
var viteLogger = createLogger();
function log(message, source = "express") {
  const formattedTime = (/* @__PURE__ */ new Date()).toLocaleTimeString("en-US", {
    hour: "numeric",
    minute: "2-digit",
    second: "2-digit",
    hour12: true
  });
  console.log(`${formattedTime} [${source}] ${message}`);
}
async function setupVite(app2, server) {
  const httpPort = Number(process.env.PORT) || 4e3;
  const serverOptions = {
    middlewareMode: true,
    // Use the existing HTTP server for HMR; align clientPort with HTTP port
    hmr: { server, clientPort: httpPort },
    allowedHosts: true
  };
  const enforcedRoot = path.resolve(import.meta.dirname, "..");
  log(`Using Vite root: ${enforcedRoot}`);
  const vite = await createViteServer({
    root: enforcedRoot,
    configFile: path.resolve(enforcedRoot, "vite.config.ts"),
    customLogger: {
      ...viteLogger,
      error: (msg, options) => {
        viteLogger.error(msg, options);
        process.exit(1);
      }
    },
    server: serverOptions,
    appType: "custom"
  });
  app2.use(vite.middlewares);
  app2.use("*", async (req, res, next) => {
    const url = req.originalUrl;
    if (url.startsWith("/api")) {
      return next();
    }
    if (res.headersSent || res.writableEnded) {
      return;
    }
    if (url.includes(".") && !url.endsWith("/")) {
      return next();
    }
    try {
      const clientTemplate = path.resolve(
        import.meta.dirname,
        "..",
        "index.html"
      );
      let template = await fs.promises.readFile(clientTemplate, "utf-8");
      template = template.replace(
        `src="/src/main.tsx"`,
        `src="/src/main.tsx?v=${nanoid()}"`
      );
      const page = await vite.transformIndexHtml(url, template);
      res.status(200).set({ "Content-Type": "text/html" }).end(page);
    } catch (e) {
      vite.ssrFixStacktrace(e);
      next(e);
    }
  });
}
function serveStatic(app2) {
  const distPath = path.resolve(import.meta.dirname, "..", "dist", "public");
  if (!fs.existsSync(distPath)) {
    throw new Error(
      `Could not find the build directory: ${distPath}, make sure to build the client first`
    );
  }
  app2.use(express.static(distPath));
  app2.use("*", (_req, res) => {
    res.sendFile(path.resolve(distPath, "index.html"));
  });
}

// server/index.ts
var app = express2();
app.set("trust proxy", 1);
app.disable("x-powered-by");
app.use(applySecurityHeaders);
app.use(express2.json({ limit: "16kb" }));
app.use(express2.urlencoded({ extended: false, limit: "16kb" }));
app.use((req, res, next) => {
  const start = Date.now();
  const path2 = req.path;
  let capturedJsonResponse = void 0;
  const originalResJson = res.json;
  res.json = function(bodyJson, ...args) {
    capturedJsonResponse = bodyJson;
    return originalResJson.apply(res, [bodyJson, ...args]);
  };
  res.on("finish", () => {
    const duration = Date.now() - start;
    if (path2.startsWith("/api")) {
      let logLine = `${req.method} ${path2} ${res.statusCode} in ${duration}ms`;
      if (capturedJsonResponse) {
        logLine += ` :: ${JSON.stringify(capturedJsonResponse)}`;
      }
      if (logLine.length > 80) {
        logLine = logLine.slice(0, 79) + "\u2026";
      }
      log(logLine);
    }
  });
  next();
});
(async () => {
  const server = await registerRoutes(app);
  app.use((err, _req, res, _next) => {
    const status = err.status || err.statusCode || 500;
    const message = process.env.NODE_ENV === "production" ? "Internal Server Error" : err.message || "Internal Server Error";
    console.error(err);
    if (!res.headersSent) {
      res.status(status).json({ message });
    }
  });
  if (app.get("env") === "development") {
    await setupVite(app, server);
  } else {
    serveStatic(app);
  }
  const port = Number(process.env.PORT) || 4e3;
  const host = process.env.HOST || "127.0.0.1";
  server.listen(
    {
      port,
      host,
      // reusePort can fail in constrained environments; leave undefined unless explicitly enabled
      reusePort: process.env.REUSE_PORT === "true" ? true : void 0
    },
    () => {
      log(`serving on http://${host}:${port}`);
    }
  );
})();
