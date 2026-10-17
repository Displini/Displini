import { createHmac, timingSafeEqual } from "node:crypto";
import type { Request, Response } from "express";

const SESSION_COOKIE = "displini_session";
/** Browser session (until close) — validated up to 1 day */
const SESSION_TTL_MS = 24 * 60 * 60 * 1000;
/** Remember me — 30 days */
const REMEMBER_TTL_MS = 30 * 24 * 60 * 60 * 1000;

interface SessionPayload {
  email: string;
  exp: number;
}

function getSessionSecret(): string | null {
  const secret = process.env.SESSION_SECRET?.trim();
  if (secret && secret.length >= 32) {
    return secret;
  }
  if (process.env.NODE_ENV !== "production") {
    return "displini-dev-session-secret-change-in-production";
  }
  return null;
}

function sign(value: string, secret: string): string {
  return createHmac("sha256", secret).update(value).digest("base64url");
}

function encodeSession(payload: SessionPayload, secret: string): string {
  const body = Buffer.from(JSON.stringify(payload)).toString("base64url");
  const signature = sign(body, secret);
  return `${body}.${signature}`;
}

function decodeSession(
  token: string,
  secret: string,
): SessionPayload | null {
  const [body, signature] = token.split(".");
  if (!body || !signature) {
    return null;
  }

  const expected = sign(body, secret);
  const sigBuffer = Buffer.from(signature);
  const expectedBuffer = Buffer.from(expected);
  if (
    sigBuffer.length !== expectedBuffer.length ||
    !timingSafeEqual(sigBuffer, expectedBuffer)
  ) {
    return null;
  }

  try {
    const payload = JSON.parse(
      Buffer.from(body, "base64url").toString("utf8"),
    ) as SessionPayload;
    if (
      typeof payload.email !== "string" ||
      typeof payload.exp !== "number" ||
      payload.exp <= Date.now()
    ) {
      return null;
    }
    return payload;
  } catch {
    return null;
  }
}

function parseCookies(req: Request): Record<string, string> {
  const header = req.headers.cookie;
  if (!header) {
    return {};
  }

  const cookies: Record<string, string> = {};
  for (const part of header.split(";")) {
    const [rawKey, ...rawValue] = part.trim().split("=");
    if (!rawKey) continue;
    cookies[rawKey] = decodeURIComponent(rawValue.join("="));
  }
  return cookies;
}

export function isDemoAuthEnabled(): boolean {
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

export function validateDemoCredentials(
  email: string,
  password: string,
): boolean {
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
    Buffer.from(expectedEmail),
  );

  const passwordMatch = timingSafeEqual(
    Buffer.from(password),
    Buffer.from(expectedPassword),
  );

  return emailMatch && passwordMatch;
}

export function setSessionCookie(
  res: Response,
  email: string,
  remember = false,
): boolean {
  const secret = getSessionSecret();
  if (!secret) {
    return false;
  }

  const ttlMs = remember ? REMEMBER_TTL_MS : SESSION_TTL_MS;

  const token = encodeSession(
    { email, exp: Date.now() + ttlMs },
    secret,
  );

  res.cookie(SESSION_COOKIE, token, {
    httpOnly: true,
    secure: process.env.NODE_ENV === "production",
    sameSite: "lax",
    ...(remember ? { maxAge: REMEMBER_TTL_MS } : {}),
    path: "/",
  });

  return true;
}

export function clearSessionCookie(res: Response): void {
  res.clearCookie(SESSION_COOKIE, {
    httpOnly: true,
    secure: process.env.NODE_ENV === "production",
    sameSite: "lax",
    path: "/",
  });
}

export function getSessionEmail(req: Request): string | null {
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

export function isAuthConfigured(): boolean {
  return getSessionSecret() !== null;
}
