import { createHash, randomBytes, timingSafeEqual } from "node:crypto";
import type { CookieOptions, Request, Response } from "express";

/** Browser session (until close), valid for at most 1 day. */
const SESSION_TTL_MS = 24 * 60 * 60 * 1000;
/** Remember me: 30 days. */
const REMEMBER_TTL_MS = 30 * 24 * 60 * 60 * 1000;

interface Session {
  email: string;
  expiresAt: number;
}

/**
 * Sessions live on the server, so signing out ends one for good. The cookie holds only a random id.
 * They are kept in memory: a restart signs everyone out. Move them to the database once there is one.
 */
const sessions = new Map<string, Session>();

function isProduction(): boolean {
  return process.env.NODE_ENV === "production";
}

/** Browsers accept the `__Host-` prefix only over HTTPS and only from this exact host. */
function cookieName(): string {
  return isProduction() ? "__Host-displini_session" : "displini_session";
}

function cookieOptions(): CookieOptions {
  return {
    httpOnly: true,
    secure: isProduction(),
    sameSite: "strict",
    path: "/",
  };
}

function getSessionId(req: Request): string | null {
  const prefix = `${cookieName()}=`;
  const cookie = req.headers.cookie
    ?.split(";")
    .map((part) => part.trim())
    .find((part) => part.startsWith(prefix));
  return cookie?.slice(prefix.length) || null;
}

/** Compares without revealing, through timing, how much of the text or its length was right. */
function isSameText(given: string, expected: string): boolean {
  const digest = (text: string) => createHash("sha256").update(text).digest();
  return timingSafeEqual(digest(given), digest(expected));
}

export function isDemoAuthEnabled(): boolean {
  if (!process.env.DEMO_AUTH_EMAIL?.trim() || !process.env.DEMO_AUTH_PASSWORD) {
    return false;
  }
  return !isProduction() || process.env.ALLOW_DEMO_AUTH === "true";
}

export function validateDemoCredentials(
  email: string,
  password: string,
): boolean {
  if (!isDemoAuthEnabled()) {
    return false;
  }

  const expectedEmail = process.env.DEMO_AUTH_EMAIL?.trim().toLowerCase() ?? "";
  const emailMatch = isSameText(email.trim().toLowerCase(), expectedEmail);
  const passwordMatch = isSameText(
    password,
    process.env.DEMO_AUTH_PASSWORD ?? "",
  );
  return emailMatch && passwordMatch;
}

/** Starts a session with a new id, and ends the one this browser had. */
export function startSession(
  req: Request,
  res: Response,
  email: string,
  remember = false,
): void {
  const now = Date.now();
  sessions.forEach((session, id) => {
    if (session.expiresAt <= now) sessions.delete(id);
  });
  const previous = getSessionId(req);
  if (previous) {
    sessions.delete(previous);
  }

  const id = randomBytes(32).toString("base64url");
  const ttl = remember ? REMEMBER_TTL_MS : SESSION_TTL_MS;
  sessions.set(id, { email, expiresAt: now + ttl });
  res.cookie(cookieName(), id, {
    ...cookieOptions(),
    ...(remember ? { maxAge: REMEMBER_TTL_MS } : {}),
  });
}

export function endSession(req: Request, res: Response): void {
  const id = getSessionId(req);
  if (id) {
    sessions.delete(id);
  }
  res.clearCookie(cookieName(), cookieOptions());
}

export function getSessionEmail(req: Request): string | null {
  const id = getSessionId(req);
  const session = id ? sessions.get(id) : undefined;
  return session && session.expiresAt > Date.now() ? session.email : null;
}
