import { useEffect, useState } from "react";
import { Moon, Sun } from "lucide-react";
import { useDarkMode } from "@/hooks/useDarkMode";

const HEADER_HEIGHT = 80;

/** Fixed site header. On the homepage it is see-through until the photo has scrolled away. */
export function Header() {
  const isLandingPage = window.location.pathname === "/";
  const [isOverPhoto, setIsOverPhoto] = useState(isLandingPage);
  const { isDark, toggle: toggleDarkMode } = useDarkMode();

  useEffect(() => {
    if (!isLandingPage) return;
    const update = () => {
      const hero = document.querySelector('[data-section="hero"]');
      setIsOverPhoto(!!hero && hero.getBoundingClientRect().bottom > HEADER_HEIGHT);
    };
    update();
    // The body scrolls, not the window, and its scroll events don't bubble.
    document.addEventListener("scroll", update, { passive: true, capture: true });
    window.addEventListener("resize", update);
    return () => {
      document.removeEventListener("scroll", update, { capture: true });
      window.removeEventListener("resize", update);
    };
  }, [isLandingPage]);

  const logoColor = isDark || isOverPhoto ? "white" : "black";
  const focusStyle = `focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 ${
    isOverPhoto ? "focus-visible:outline-white" : "focus-visible:outline-gray-900 dark:focus-visible:outline-white"
  }`;

  return (
    <>
      <a
        href="#main-content"
        className="sr-only focus:not-sr-only focus:fixed focus:left-4 focus:top-4 focus:z-[60] focus:rounded-lg focus:bg-black focus:px-4 focus:py-2 focus:text-white"
      >
        Skip to content
      </a>

      <header
        className={`fixed inset-x-0 top-0 z-50 border-b transition-colors ${
          isOverPhoto
            ? "border-transparent text-white"
            : "border-gray-200 bg-gray-50 text-gray-900 dark:border-gray-700 dark:bg-gray-900 dark:text-white"
        }`}
      >
        <div className="mx-auto flex h-20 max-w-6xl items-center justify-between px-6">
          <a href="/" aria-label="Displini home" className={`rounded-lg ${focusStyle}`}>
            <img src={`/logos/Displini_Icon_${logoColor}.svg`} alt="" width="48" height="48" className="h-12 w-auto md:hidden" />
            <img
              src={`/logos/Displini_Logo_text_${logoColor}.svg`}
              alt=""
              width="200"
              height="48"
              className="hidden h-12 w-auto md:block"
            />
          </a>
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={toggleDarkMode}
              className={`flex h-11 w-11 items-center justify-center rounded-full active:opacity-70 ${focusStyle}`}
              aria-label={isDark ? "Switch to light mode" : "Switch to dark mode"}
            >
              {isDark ? <Sun className="h-5 w-5" /> : <Moon className="h-5 w-5" />}
            </button>
            <a
              href="/app/todo"
              className={`inline-flex min-h-11 items-center rounded-full px-5 font-semibold transition-colors active:opacity-80 motion-reduce:transition-none ${focusStyle} ${
                isOverPhoto
                  ? "border border-white hover:bg-white hover:text-gray-900"
                  : "bg-gray-900 text-white hover:bg-gray-700 dark:bg-white dark:text-gray-900 dark:hover:bg-gray-200"
              }`}
            >
              Open planner
            </a>
          </div>
        </div>
      </header>
    </>
  );
}
