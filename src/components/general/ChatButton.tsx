import { useEffect, useState, useCallback } from "react";
import { MessageCircle } from "lucide-react";
import { useNavigate } from "react-router-dom";
import { cn } from "@/lib/utils";

interface ChatButtonProps {
  helpHint?: boolean;
}

const bubbleShadow =
  "0 8px 32px rgba(0, 0, 0, 0.3), 0 0 0 1px rgba(0, 0, 0, 0.1)";

export function ChatButton({ helpHint = false }: ChatButtonProps) {
  const navigate = useNavigate();
  const [showHelp, setShowHelp] = useState(false);
  const [canShowHelp, setCanShowHelp] = useState(false);

  useEffect(() => {
    const mq = window.matchMedia("(min-width: 768px)");
    const updateCanShow = () => setCanShowHelp(mq.matches);
    updateCanShow();
    mq.addEventListener("change", updateCanShow);
    return () => mq.removeEventListener("change", updateCanShow);
  }, []);

  const updateFaqVisibility = useCallback(() => {
    const faq = document.getElementById("faq");
    const scrollRoot = document.querySelector(
      "[data-scroll-container]",
    ) as HTMLElement | null;
    if (!faq || !scrollRoot) {
      setShowHelp(false);
      return;
    }

    const faqRect = faq.getBoundingClientRect();
    const rootRect = scrollRoot.getBoundingClientRect();
    const visibleHeight = rootRect.bottom - rootRect.top;
    const overlapTop = Math.max(faqRect.top, rootRect.top);
    const overlapBottom = Math.min(faqRect.bottom, rootRect.bottom);
    const overlap = Math.max(0, overlapBottom - overlapTop);

    const faqCenterY = (faqRect.top + faqRect.bottom) / 2;
    const inFaqZone =
      faqCenterY >= rootRect.top + 60 &&
      faqCenterY <= rootRect.bottom - 80 &&
      overlap >= Math.min(faqRect.height * 0.2, 120);

    setShowHelp(inFaqZone);
  }, []);

  useEffect(() => {
    if (!helpHint) return;

    let pollId: ReturnType<typeof setInterval> | null = null;
    const scrollRoot = document.querySelector(
      "[data-scroll-container]",
    ) as HTMLElement | null;

    const attach = () => {
      if (!document.getElementById("faq")) return false;
      updateFaqVisibility();
      return true;
    };

    scrollRoot?.addEventListener("scroll", updateFaqVisibility, { passive: true });
    window.addEventListener("resize", updateFaqVisibility, { passive: true });

    if (!attach()) {
      pollId = setInterval(() => {
        if (attach() && pollId) clearInterval(pollId);
      }, 250);
    }

    return () => {
      if (pollId) clearInterval(pollId);
      scrollRoot?.removeEventListener("scroll", updateFaqVisibility);
      window.removeEventListener("resize", updateFaqVisibility);
      setShowHelp(false);
    };
  }, [helpHint, updateFaqVisibility]);

  const handleChatClick = () => {
    navigate("/contact");
  };

  const showHint = helpHint && canShowHelp && showHelp;

  return (
    <div
      className="fixed z-[9999] flex flex-col items-start"
      style={{ bottom: "24px", left: "24px" }}
    >
      {showHint && (
        <div className="mb-1.5 flex flex-col items-start pointer-events-none max-w-[min(140px,calc(100vw-120px))] sm:max-w-[160px] lg:max-w-none">
          <span className="text-[10px] sm:text-[11px] lg:text-xs font-medium text-gray-900 dark:text-white whitespace-nowrap mb-1 sm:mb-1.5">
            we can help you
          </span>
          <img
            src="/images/arrow.svg"
            alt=""
            className="dark:invert w-12 sm:w-14 lg:w-[72px] h-auto ml-0.5 sm:ml-1"
            style={{
              display: "block",
              filter: "drop-shadow(0 2px 4px rgba(0,0,0,0.1))",
            }}
          />
        </div>
      )}
      <button
        type="button"
        onClick={handleChatClick}
        className={cn(
          "rounded-full p-4 bg-white dark:bg-gray-800",
          "hover:bg-gray-50 dark:hover:bg-gray-700 text-gray-900 dark:text-white",
          "shadow-2xl transition-all duration-300 hover:scale-105",
        )}
        style={{ boxShadow: bubbleShadow }}
        aria-label={showHint ? "Open chat — we can help you" : "Open chat"}
      >
        <MessageCircle className="w-6 h-6" />
      </button>
    </div>
  );
}
