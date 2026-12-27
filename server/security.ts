import { isIPv6 } from "node:net";
import type { Request, Response, NextFunction } from "express";

const WINDOW_MS = 15 * 60 * 1000;
/** Keeps an attacker with many addresses from filling the memory. */
const MAX_TRACKED_KEYS = 10_000;

const ANALYTICS_HOSTS =
  "https://www.googletagmanager.com https://*.google-analytics.com https://*.analytics.google.com";

/**
 * Vercel serves the pages without this server, so `vercel.json` repeats these headers. A test compares them.
 *
 * Styles stay inline because the animation and component libraries set them on elements.
 */
const CONTENT_SECURITY_POLICY = [
  "default-src 'self'",
  "script-src 'self' https://www.googletagmanager.com",
  "style-src 'self' 'unsafe-inline'",
  `img-src 'self' data: https://api.dicebear.com ${ANALYTICS_HOSTS}`,
  `connect-src 'self' ${ANALYTICS_HOSTS}`,
  "object-src 'none'",
  "frame-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
  "frame-ancestors 'none'",
].join("; ");

export function applySecurityHeaders(
  req: Request,
  res: Response,
  next: NextFunction,
): void {
  res.setHeader("X-Content-Type-Options", "nosniff");
  res.setHeader("X-Frame-Options", "DENY");
  res.setHeader("Referrer-Policy", "strict-origin-when-cross-origin");
  res.setHeader("X-DNS-Prefetch-Control", "off");
  res.setHeader("Cross-Origin-Opener-Policy", "same-origin");
  res.setHeader("Cross-Origin-Resource-Policy", "same-origin");
  // The journal can be dictated, so this site itself may ask for the microphone.
  res.setHeader(
    "Permissions-Policy",
    "camera=(), microphone=(self), geolocation=()",
  );
  if (process.env.NODE_ENV === "production") {
    res.setHeader(
      "Strict-Transport-Security",
      "max-age=31536000; includeSubDomains",
    );
    // Not in development, where Vite puts its own scripts in the page.
    res.setHeader("Content-Security-Policy", CONTENT_SECURITY_POLICY);
  }
  if (req.path.startsWith("/api")) {
    res.setHeader("Cache-Control", "no-store");
  }
  next();
}

/** Refuses changes that another website asks this visitor's browser to make (CSRF). */
export function rejectCrossSiteWrites(
  req: Request,
  res: Response,
  next: NextFunction,
): void {
  if (["GET", "HEAD", "OPTIONS"].includes(req.method) || isSameOrigin(req)) {
    next();
    return;
  }
  res.status(403).json({ success: false, message: "Request refused." });
}

function isSameOrigin(req: Request): boolean {
  const site = req.get("sec-fetch-site");
  if (site) {
    return site === "same-origin" || site === "none";
  }
  const origin = req.get("origin");
  // Browsers always send one of the two with a write. Without either, it is not a browser.
  if (!origin) {
    return true;
  }
  return URL.canParse(origin) && new URL(origin).host === req.get("host");
}

/** Counts attempts per key, each in a window of 15 minutes. */
export class AttemptCounter {
  private readonly entries = new Map<
    string,
    { count: number; resetAt: number }
  >();

  constructor(private readonly max: number) {}

  isBlocked(key: string): boolean {
    return (this.current(key)?.count ?? 0) >= this.max;
  }

  add(key: string): void {
    const entry = this.current(key);
    if (entry) {
      entry.count += 1;
      return;
    }
    if (this.entries.size >= MAX_TRACKED_KEYS) {
      const oldest = this.entries.keys().next().value;
      if (oldest !== undefined) this.entries.delete(oldest);
    }
    this.entries.set(key, { count: 1, resetAt: Date.now() + WINDOW_MS });
  }

  private current(key: string) {
    const entry = this.entries.get(key);
    if (entry && Date.now() >= entry.resetAt) {
      this.entries.delete(key);
      return undefined;
    }
    return entry;
  }
}

export function sendTooManyRequests(res: Response): void {
  res.status(429).json({
    success: false,
    message: "Too many requests. Please try again later.",
  });
}

/** Limits requests per visitor. Each limiter keeps its own count. */
export function createRateLimiter(maxRequests: number) {
  const attempts = new AttemptCounter(maxRequests);
  return (req: Request, res: Response, next: NextFunction): void => {
    const key = getNetwork(req.ip ?? "unknown");
    if (attempts.isBlocked(key)) {
      sendTooManyRequests(res);
      return;
    }
    attempts.add(key);
    next();
  };
}

/** One IPv6 customer owns a whole /64, so those addresses count as one visitor. */
function getNetwork(ip: string): string {
  if (!isIPv6(ip) || ip.includes(".")) {
    return ip;
  }
  const [head, tail] = ip.split("::");
  const groups = head ? head.split(":") : [];
  if (tail !== undefined) {
    const end = tail ? tail.split(":") : [];
    while (groups.length + end.length < 8) groups.push("0");
    groups.push(...end);
  }
  return groups.slice(0, 4).join(":");
}
