import express, {
  type ErrorRequestHandler,
  type Express,
  type Request,
  type Response,
} from "express";
import { registerRoutes } from "./routes";
import { applySecurityHeaders, rejectCrossSiteWrites } from "./security";

/**
 * The server without the pages. Add those, and then `handleErrors`, after it.
 */
export function createApp(log: (line: string) => void): Express {
  const app = express();
  app.set("trust proxy", readTrustProxy());
  app.disable("x-powered-by");
  app.use(applySecurityHeaders);

  // Never log bodies: they hold email addresses and passwords.
  app.use((req, res, next) => {
    const start = Date.now();
    const path = req.path;
    res.on("finish", () => {
      if (path.startsWith("/api")) {
        log(`${req.method} ${path} ${res.statusCode} in ${Date.now() - start}ms`);
      }
    });
    next();
  });

  app.use("/api", rejectCrossSiteWrites);
  // Only JSON. A form on another website can't send that without this server's permission.
  app.use(express.json({ limit: "16kb" }));

  registerRoutes(app);
  app.use("/api", (_req: Request, res: Response) => {
    res.status(404).json({ success: false, message: "Not found" });
  });
  return app;
}

/** Which proxies may say who the visitor is. By default only one on this machine. */
function readTrustProxy(): number | string {
  const hops = Number(process.env.TRUST_PROXY);
  return Number.isInteger(hops) && hops > 0 ? hops : "loopback";
}

export const handleErrors: ErrorRequestHandler = (err, _req, res, next) => {
  const status = Number(err?.status ?? err?.statusCode) || 500;
  // Never log the whole error: one about an unreadable request carries its body.
  if (status >= 500) {
    console.error(err instanceof Error ? err.stack : "Unknown error");
  }
  if (res.headersSent) {
    next(err);
    return;
  }
  res.status(status).json({
    success: false,
    message:
      status >= 500
        ? "Something went wrong. Please try again later."
        : "The request could not be read.",
  });
};
