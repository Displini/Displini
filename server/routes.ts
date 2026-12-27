import type { Express, Request, Response } from "express";
import { z } from "zod";
import {
  endSession,
  getSessionEmail,
  isDemoAuthEnabled,
  startSession,
  validateDemoCredentials,
} from "./auth";
import {
  AttemptCounter,
  createRateLimiter,
  sendTooManyRequests,
} from "./security";

const emailSchema = z
  .string()
  .trim()
  .toLowerCase()
  .email()
  .max(254);

const loginSchema = z.object({
  email: emailSchema,
  password: z.string().min(1).max(128),
  rememberMe: z.boolean().optional().default(false),
});

export function registerRoutes(app: Express): void {
  /** Wrong passwords for one account, from every address together. */
  const failedLogins = new AttemptCounter(30);

  app.post(
    "/api/auth/login",
    createRateLimiter(20),
    (req: Request, res: Response) => {
      if (!isDemoAuthEnabled()) {
        return res.status(503).json({
          success: false,
          message: "Sign-in is not available yet.",
        });
      }

      const parsed = loginSchema.safeParse(req.body);
      if (!parsed.success) {
        return res.status(400).json({
          success: false,
          message: "Invalid email or password.",
        });
      }

      const { email, password, rememberMe } = parsed.data;

      if (failedLogins.isBlocked(email)) {
        return sendTooManyRequests(res);
      }

      if (!validateDemoCredentials(email, password)) {
        failedLogins.add(email);
        return res.status(401).json({
          success: false,
          message: "Invalid email or password.",
        });
      }

      startSession(req, res, email, rememberMe);
      return res.json({
        success: true,
        user: { email },
      });
    },
  );

  app.get("/api/auth/me", (req: Request, res: Response) => {
    const email = getSessionEmail(req);
    res.json({ user: email ? { email } : null });
  });

  app.post("/api/auth/logout", (req: Request, res: Response) => {
    endSession(req, res);
    res.json({ success: true });
  });

  app.post(
    "/api/newsletter/subscribe",
    createRateLimiter(10),
    (req: Request, res: Response) => {
      if (!emailSchema.safeParse(req.body?.email).success) {
        return res.status(400).json({
          success: false,
          message: "Invalid email address",
        });
      }

      return res.json({
        success: true,
        message: "Successfully subscribed to newsletter",
      });
    },
  );
}
