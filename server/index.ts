import "dotenv/config";

import { createServer } from "http";
import { createApp, handleErrors } from "./app";
import { setupVite, serveStatic, log } from "./vite";

(async () => {
  const app = createApp(log);
  const server = createServer(app);

  // only setup Vite in development
  if (app.get("env") === "development") {
    await setupVite(app, server);
  } else {
    serveStatic(app);
  }
  app.use(handleErrors);

  // Use HOST/PORT from env when provided; default to 127.0.0.1:4000 to avoid sandbox bind issues
  const port = Number(process.env.PORT) || 4000;
  const host = process.env.HOST || "127.0.0.1";
  server.listen(
    {
      port,
      host,
      // reusePort can fail in constrained environments; leave undefined unless explicitly enabled
      reusePort: process.env.REUSE_PORT === "true" ? true : undefined,
    },
    () => {
      log(`serving on http://${host}:${port}`);
    }
  );
})();
