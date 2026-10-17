import type { Express, Request, Response } from "express";
import { createServer, type Server } from "http";
import { z } from "zod";
import {
  clearSessionCookie,
  getSessionEmail,
  isAuthConfigured,
  isDemoAuthEnabled,
  setSessionCookie,
  validateDemoCredentials,
} from "./auth";
import { createRateLimiter } from "./security";

const newsletterRateLimit = createRateLimiter(10);
const authRateLimit = createRateLimiter(20);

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

interface ApiResponse<T = unknown> {
  success?: boolean;
  message?: string;
  data?: T;
}

interface NewsletterResponse extends ApiResponse {
  success: boolean;
  message: string;
}

interface AuthUserResponse extends ApiResponse {
  user: { email: string } | null;
}

function genericErrorMessage(): string {
  return process.env.NODE_ENV === "production"
    ? "Something went wrong. Please try again later."
    : "Request failed";
}

export async function registerRoutes(app: Express): Promise<Server> {
  app.post(
    "/api/auth/login",
    authRateLimit,
    (req: Request, res: Response) => {
      if (!isAuthConfigured()) {
        return res.status(503).json({
          success: false,
          message: "Authentication is not configured on the server.",
        });
      }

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

      if (!validateDemoCredentials(email, password)) {
        return res.status(401).json({
          success: false,
          message: "Invalid email or password.",
        });
      }

      if (!setSessionCookie(res, email, rememberMe)) {
        return res.status(503).json({
          success: false,
          message: "Authentication is not configured on the server.",
        });
      }

      return res.json({
        success: true,
        user: { email },
      });
    },
  );

  app.get("/api/auth/me", (req: Request, res: Response<AuthUserResponse>) => {
    const email = getSessionEmail(req);
    res.json({ user: email ? { email } : null });
  });

  app.post("/api/auth/logout", (_req: Request, res: Response) => {
    clearSessionCookie(res);
    res.json({ success: true });
  });

  app.post(
    "/api/newsletter/subscribe",
    newsletterRateLimit,
    async (req: Request, res: Response<NewsletterResponse>) => {
      try {
        const parsed = emailSchema.safeParse(req.body?.email);
        if (!parsed.success) {
          return res.status(400).json({
            success: false,
            message: "Invalid email address",
          });
        }

        const email = parsed.data;

        if (process.env.NODE_ENV !== "production") {
          console.log("Newsletter subscription received");
        }

        res.json({
          success: true,
          message: "Successfully subscribed to newsletter",
        });
      } catch (error) {
        console.error("Error subscribing to newsletter:", error);
        res.status(500).json({
          success: false,
          message: genericErrorMessage(),
        });
      }
    },
  );

  const httpServer = createServer(app);

  return httpServer;
}
