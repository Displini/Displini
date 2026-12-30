import { useEffect, useRef } from "react";
import { ArrowDown } from "lucide-react";

/** Full-screen photo with the tagline in the empty sky. Its lower corners get rounder while it scrolls away. */
export function LandingHero() {
  const photo = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const update = () => {
      const element = photo.current;
      if (!element) return;
      const { top, width } = element.getBoundingClientRect();
      const progress = Math.min(Math.max(-top / (window.innerHeight * 0.6), 0), 1);
      const radius = progress * Math.min(160, width * 0.16);
      element.style.borderRadius = `0 0 ${radius}px ${radius}px`;
    };
    update();
    // The body scrolls, not the window, and its scroll events don't bubble.
    document.addEventListener("scroll", update, { passive: true, capture: true });
    window.addEventListener("resize", update);
    return () => {
      document.removeEventListener("scroll", update, { capture: true });
      window.removeEventListener("resize", update);
    };
  }, []);

  return (
    <section
      data-section="hero"
      className="relative h-[100svh] min-h-[760px] overflow-hidden text-white md:min-h-[600px]"
    >
      <div ref={photo} className="absolute inset-0 overflow-hidden bg-gray-900">
        <picture>
          <source media="(max-aspect-ratio: 3/4)" srcSet="/images/hero-walk-portrait.webp" width="710" height="941" />
          <img
            src="/images/hero-walk.webp"
            alt="Someone walking towards a city at sunrise, checking their watch"
            width="1672"
            height="941"
            {...{ fetchpriority: "high" }}
            className="absolute inset-0 h-full w-full object-cover object-[47%_60%]"
          />
        </picture>
        {/* Darkens only the sky, so the text on it stays readable. */}
        <div
          aria-hidden="true"
          className="absolute inset-0 bg-gradient-to-b from-gray-950/30 from-10% via-gray-950/30 via-45% to-transparent to-65%"
        />
      </div>

      <div className="relative mx-auto max-w-6xl px-6 pt-24 md:pt-[max(7rem,16svh)]">
        <h1 className="text-4xl font-medium leading-tight tracking-tight md:text-6xl lg:text-7xl lg:leading-none">
          Stay focused.
          <br />
          Stay Displini.
        </h1>
        <p className="mt-4 max-w-[26ch] text-base font-medium leading-relaxed md:mt-6 md:max-w-none md:text-xl">
          Your tasks, appointments and health on one timeline.
        </p>
        <a
          href="/app/todo"
          className="mt-6 inline-flex min-h-12 items-center self-start rounded-full bg-white px-6 font-semibold text-gray-900 transition-colors hover:bg-gray-200 active:bg-gray-300 motion-reduce:transition-none focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-white md:mt-8"
        >
          Open the web planner
        </a>
      </div>
      {/* Placed from the top, because on a low phone the photo is taller than the screen. */}
      <a
        href="#features"
        aria-label="Scroll down"
        onClick={(event) => {
          event.preventDefault();
          const isCalm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
          document.getElementById("features")?.scrollIntoView({ behavior: isCalm ? "auto" : "smooth" });
        }}
        className="absolute left-1/2 top-[calc(100svh-4.5rem)] flex h-14 w-14 -translate-x-1/2 items-center justify-center rounded-full focus-visible:outline focus-visible:outline-2 focus-visible:outline-white active:opacity-70"
      >
        <ArrowDown
          aria-hidden="true"
          strokeWidth={2.5}
          className="h-10 w-10 animate-nudge-down drop-shadow-[0_1px_2px_rgb(0_0_0/0.6)] motion-reduce:animate-none"
        />
      </a>
    </section>
  );
}
