import { CheckSquare, RefreshCw, Instagram, Youtube, CheckCircle2, Loader2 } from "lucide-react";
import { colors } from "@/lib/designSystem";
import { useState, useEffect } from "react";
import { AnimatePresence, motion } from "framer-motion";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";

export function LandingDeviceSync() {
  const [isMobile, setIsMobile] = useState(false);
  const [email, setEmail] = useState("");
  const [isLoading, setIsLoading] = useState(false);
  const [isSuccess, setIsSuccess] = useState(false);

  useEffect(() => {
    const checkMobile = () => setIsMobile(window.innerWidth < 768);
    checkMobile();
    window.addEventListener("resize", checkMobile);
    return () => window.removeEventListener("resize", checkMobile);
  }, []);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setIsLoading(true);
    setIsSuccess(false);
    try {
      const res = await fetch("/api/newsletter/subscribe", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: email.trim() }),
      });
      const data = (await res.json()) as { success?: boolean };
      if (!res.ok || !data.success) throw new Error("Failed");
      setIsSuccess(true);
      setEmail("");
      setTimeout(() => setIsSuccess(false), 5000);
    } catch {
      /* ignore */
    } finally {
      setIsLoading(false);
    }
  };

  const ctaHeight = isMobile ? 380 : 400;
  const devicesClipHeight = 420;

  return (
    <section
      id="keep-track"
      data-section="device-sync"
      className="relative bg-gray-50 dark:bg-gray-900 transition-colors duration-300 overflow-hidden"
      style={{
        minHeight: "calc(100dvh - 80px)",
        paddingBottom: ctaHeight,
      }}
    >
      <style>{`
        @keyframes spin-smooth {
          from { transform: rotate(0deg); }
          to { transform: rotate(360deg); }
        }
        .spin-smooth-icon {
          animation: spin-smooth 4s linear infinite;
        }
        [data-device="smartwatch"] {
          right: calc(50% - 300px);
        }
        @media (max-width: 1024px) {
          [data-device="smartwatch"] {
            right: calc(50% - 250px) !important;
          }
        }
      `}</style>

      <div className="absolute top-[14%] md:top-[18%] left-1/2 -translate-x-1/2 z-40 w-full px-6 pointer-events-none">
        <div className="text-center max-w-2xl mx-auto">
          <h2 className="text-2xl md:text-3xl font-bold mb-4 text-gray-900 dark:text-white">
            Keep track where you left off on any device
          </h2>
          <div className="flex items-center justify-center gap-2">
            <RefreshCw
              className="w-5 h-5 spin-smooth-icon"
              style={{ color: colors.brand.primary }}
            />
            <p className="text-base font-semibold text-gray-900 dark:text-white">Sync</p>
          </div>
        </div>
      </div>

      {!isMobile && (
        <div
          className="absolute left-0 right-0 w-full pointer-events-none"
          style={{
            bottom: ctaHeight,
            height: devicesClipHeight,
            overflow: "hidden",
            zIndex: 20,
          }}
          aria-hidden
        >
          <div
            className="absolute left-1/2 -translate-x-1/2"
            style={{ top: "8px", width: "560px", maxWidth: "90vw", zIndex: 5 }}
          >
            <div className="flex flex-col items-center w-full">
              <div
                className="bg-gray-800 rounded-t-2xl shadow-2xl relative w-[93%]"
                style={{ aspectRatio: "520/320", padding: "8px 8px 0" }}
              >
                <div className="w-full h-full bg-white rounded-t-xl flex items-center justify-center bg-gradient-to-br from-gray-50 to-gray-100">
                  <CheckSquare className="w-16 h-16" style={{ color: colors.features.todo }} />
                </div>
              </div>
              <div
                className="bg-gradient-to-b from-gray-300 to-gray-400 w-full h-4 -mt-1"
                style={{ clipPath: "polygon(5% 0%, 95% 0%, 100% 100%, 0% 100%)" }}
              />
            </div>
          </div>

          <div
            className="absolute left-1/2 -translate-x-1/2 bg-gray-800 rounded-[2rem] shadow-2xl p-2.5"
            style={{ top: "58px", width: "288px", height: "384px", zIndex: 5 }}
          >
            <div className="w-full h-full bg-white rounded-[1.5rem] flex items-center justify-center bg-gradient-to-br from-gray-50 to-gray-100">
              <CheckSquare className="w-14 h-14" style={{ color: colors.features.todo }} />
            </div>
          </div>

          <div
            className="absolute left-1/2 -translate-x-1/2 bg-gray-900 rounded-[2.5rem] shadow-2xl p-2"
            style={{ top: "108px", width: "192px", height: "384px", zIndex: 5 }}
          >
            <div className="absolute top-0 left-1/2 -translate-x-1/2 w-20 h-5 bg-gray-900 rounded-b-2xl" />
            <div className="w-full h-full bg-white rounded-[2rem] flex items-center justify-center pt-8 bg-gradient-to-br from-gray-50 to-gray-100">
              <CheckSquare className="w-10 h-10" style={{ color: colors.features.todo }} />
            </div>
          </div>

          <div
            className="absolute"
            style={{ top: "356px", zIndex: 6 }}
            data-device="smartwatch"
          >
            <div
              className="bg-gray-800 rounded-[1.5rem] shadow-2xl p-2"
              style={{ width: "96px", height: "128px" }}
            >
              <div className="w-full h-full bg-white rounded-[1.1rem]" />
            </div>
          </div>
        </div>
      )}

      <div
        id="keep-in-touch"
        className="absolute left-0 right-0 bottom-0 flex flex-col items-center justify-center overflow-hidden"
        style={{
          zIndex: 50,
          height: ctaHeight,
          background:
            "linear-gradient(to bottom, rgb(139, 92, 246), rgb(59, 130, 246), rgb(34, 197, 94))",
          boxShadow:
            "inset 0 24px 48px rgba(0,0,0,0.45), inset 0 48px 96px rgba(0,0,0,0.25)",
        }}
      >
        <div className="absolute inset-0 bg-black/25 pointer-events-none" />
        <div className="relative z-10 flex flex-col items-center px-4 py-10 md:py-12 max-w-3xl mx-auto text-center w-full">
          <h2 className="text-2xl md:text-3xl font-bold mb-4 text-white">Keep in touch</h2>
          <p className="text-base md:text-lg mb-8 text-gray-100 max-w-xl">
            Get updates on new features and be the first to know when we launch.
          </p>

          <form onSubmit={handleSubmit} className="w-full max-w-md mb-8">
            <AnimatePresence mode="wait">
              {isSuccess ? (
                <motion.div
                  key="ok"
                  initial={{ opacity: 0 }}
                  animate={{ opacity: 1 }}
                  exit={{ opacity: 0 }}
                  className="flex items-center justify-center gap-2 rounded-full px-5 py-3 text-white bg-green-500/25 border border-green-400/40"
                >
                  <CheckCircle2 className="w-5 h-5" />
                  <span>Successfully subscribed!</span>
                </motion.div>
              ) : (
                <motion.div key="form" className="flex flex-col sm:flex-row gap-3">
                  <Input
                    type="email"
                    value={email}
                    onChange={(e) => setEmail(e.target.value)}
                    placeholder="Enter your email"
                    className="flex-1 rounded-full text-gray-900 bg-white/95 border-0 shadow-none outline-none focus-visible:ring-2 focus-visible:ring-white/50 focus-visible:ring-offset-0"
                    required
                    disabled={isLoading}
                  />
                  <Button
                    type="submit"
                    disabled={isLoading}
                    className="rounded-full bg-white/20 hover:bg-white/30 text-white border border-white/30"
                  >
                    {isLoading ? (
                      <span className="flex items-center gap-2">
                        <Loader2 className="w-4 h-4 animate-spin" />
                        Subscribing…
                      </span>
                    ) : (
                      "Subscribe"
                    )}
                  </Button>
                </motion.div>
              )}
            </AnimatePresence>
          </form>

          <div className="flex justify-center gap-3">
            <a
              href="https://www.instagram.com/displini/"
              target="_blank"
              rel="noopener noreferrer"
              className="text-white p-2 hover:bg-white/20 rounded-full"
              aria-label="Instagram"
            >
              <Instagram className="w-6 h-6" />
            </a>
            <a
              href="https://www.youtube.com/@Displini"
              target="_blank"
              rel="noopener noreferrer"
              className="text-white p-2 hover:bg-white/20 rounded-full"
              aria-label="YouTube"
            >
              <Youtube className="w-6 h-6" />
            </a>
          </div>
        </div>
      </div>
    </section>
  );
}
