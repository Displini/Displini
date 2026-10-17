import { useState, useEffect, useRef, useCallback, memo } from "react";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { CarouselScrollIndicator } from "@/components/general/CarouselScrollIndicator";
import { CAROUSEL_FEATURES, CAROUSEL } from "../constants";
import { useWindowSize } from "../hooks";
import { colors } from "@/lib/designSystem";
import styles from "../landing.module.css";
import { LandingGlassCard } from "./LandingGlassCard";
import type { CarouselFeature } from "../constants";

function getCardWidth(isMobile: boolean) {
  return isMobile
    ? CAROUSEL.CARD_WIDTH_MOBILE + CAROUSEL.CARD_GAP
    : CAROUSEL.CARD_WIDTH_DESKTOP + CAROUSEL.CARD_GAP;
}

function LandingCarousel() {
  const { isMobile } = useWindowSize();

  if (!CAROUSEL_FEATURES?.length) {
    return (
      <section
        data-section="carousel"
        className={`flex items-center bg-gray-50 dark:bg-gray-900 px-6 ${styles.sectionViewport}`}
      >
        <p className="text-gray-600 dark:text-gray-300 w-full text-center">Loading carousel…</p>
      </section>
    );
  }

  const [currentIndex, setCurrentIndex] = useState(0);
  const middleSetStart =
    Math.floor(CAROUSEL.TOTAL_COPIES / 2) * CAROUSEL_FEATURES.length;
  const [scrollIndex, setScrollIndex] = useState(middleSetStart);

  const carouselRef = useRef<HTMLDivElement>(null);
  const mobileCarouselRef = useRef<HTMLDivElement>(null);
  const isDraggingRef = useRef(false);
  const dragMovedRef = useRef(false);
  const dragStartXRef = useRef(0);
  const dragScrollLeftRef = useRef(0);
  const scrollTimeoutRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const sectionRef = useRef<HTMLElement>(null);
  const cursorTimeoutRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const lastMousePositionRef = useRef({ x: 0, y: 0 });
  const [cursorPosition, setCursorPosition] = useState({ x: 0, y: 0, show: false });
  const [cursorDirection, setCursorDirection] = useState<"left" | "right">("right");

  const HEADER_HEIGHT = 80;

  const shouldShowCursor = useCallback((x: number, y: number): boolean => {
    if (y < HEADER_HEIGHT) return false;
    if (x < 0 || x > window.innerWidth || y < 0 || y > window.innerHeight) return false;
    if (sectionRef.current) {
      const rect = sectionRef.current.getBoundingClientRect();
      if (x < rect.left || x > rect.right || y < rect.top || y > rect.bottom) return false;
    }
    return true;
  }, []);

  const handleMouseMove = useCallback(
    (e: React.MouseEvent<HTMLElement>) => {
      const rect = e.currentTarget.getBoundingClientRect();
      const x = e.clientX - rect.left;
      const direction = x < rect.width / 2 ? "left" : "right";
      if (direction !== cursorDirection) {
        if (cursorTimeoutRef.current) clearTimeout(cursorTimeoutRef.current);
        setCursorDirection(direction);
      }
      lastMousePositionRef.current = { x: e.clientX, y: e.clientY };
      setCursorPosition({
        x: e.clientX,
        y: e.clientY,
        show: shouldShowCursor(e.clientX, e.clientY),
      });
    },
    [cursorDirection, shouldShowCursor],
  );

  const handleMouseLeave = useCallback(() => {
    setCursorPosition((prev) => ({ ...prev, show: false }));
  }, []);

  useEffect(() => {
    if (isMobile) return;

    const handleGlobalMouseMove = (e: MouseEvent) => {
      lastMousePositionRef.current = { x: e.clientX, y: e.clientY };
      if (!sectionRef.current) return;
      const rect = sectionRef.current.getBoundingClientRect();
      const isInSection =
        e.clientX >= rect.left &&
        e.clientX <= rect.right &&
        e.clientY >= rect.top &&
        e.clientY <= rect.bottom;
      if (!isInSection) {
        setCursorPosition({
          x: e.clientX,
          y: e.clientY,
          show: shouldShowCursor(e.clientX, e.clientY),
        });
      }
    };

    window.addEventListener("mousemove", handleGlobalMouseMove);
    return () => window.removeEventListener("mousemove", handleGlobalMouseMove);
  }, [isMobile, shouldShowCursor]);

  useEffect(() => {
    if (isMobile) return;

    const checkCursorVisibility = () => {
      if (!sectionRef.current) return;
      const rect = sectionRef.current.getBoundingClientRect();
      const { x: mouseX, y: mouseY } = lastMousePositionRef.current;
      const isInSection =
        mouseX >= rect.left &&
        mouseX <= rect.right &&
        mouseY >= rect.top &&
        mouseY <= rect.bottom;
      if (isInSection) {
        setCursorPosition({
          x: mouseX,
          y: mouseY,
          show: shouldShowCursor(mouseX, mouseY),
        });
      }
    };

    window.addEventListener("scroll", checkCursorVisibility, { passive: true });
    const scrollContainer = document.querySelector("[data-scroll-container]");
    scrollContainer?.addEventListener("scroll", checkCursorVisibility, { passive: true });

    return () => {
      window.removeEventListener("scroll", checkCursorVisibility);
      scrollContainer?.removeEventListener("scroll", checkCursorVisibility);
    };
  }, [isMobile, shouldShowCursor]);

  const scrollToIndex = useCallback(
    (index: number, behavior: ScrollBehavior = "smooth") => {
      const container = carouselRef.current;
      if (!container || isMobile) return;

      const cardWidth = getCardWidth(false);
      const containerWidth = container.offsetWidth;
      const left = index * cardWidth - containerWidth / 2 + cardWidth / 2;

      container.scrollTo({ left: Math.max(0, left), behavior });
    },
    [isMobile],
  );

  const snapDesktopToNearest = useCallback(() => {
    const container = carouselRef.current;
    if (!container) return;

    const cardWidth = getCardWidth(false);
    const rawIndex = Math.round(container.scrollLeft / cardWidth);
    const featureIndex =
      ((rawIndex % CAROUSEL_FEATURES.length) + CAROUSEL_FEATURES.length) %
      CAROUSEL_FEATURES.length;

    setScrollIndex(rawIndex);
    setCurrentIndex(featureIndex);
    scrollToIndex(rawIndex, "smooth");

    const totalCards = CAROUSEL.TOTAL_COPIES * CAROUSEL_FEATURES.length;
    if (rawIndex < 8 || rawIndex > totalCards - 8) {
      if (scrollTimeoutRef.current) clearTimeout(scrollTimeoutRef.current);
      scrollTimeoutRef.current = setTimeout(() => {
        const resetIndex = middleSetStart + featureIndex;
        setScrollIndex(resetIndex);
        scrollToIndex(resetIndex, "auto");
      }, 400);
    }
  }, [middleSetStart, scrollToIndex]);

  useEffect(() => {
    if (isMobile || !carouselRef.current) return;
    scrollToIndex(scrollIndex, "auto");
  }, []);

  useEffect(() => {
    if (isMobile || isDraggingRef.current) return;
    scrollToIndex(scrollIndex, "smooth");
  }, [scrollIndex, isMobile, scrollToIndex]);

  useEffect(() => {
    if (!mobileCarouselRef.current || !isMobile) return;

    const container = mobileCarouselRef.current;
    const cardWidth = getCardWidth(true);
    const totalCards = 10 * CAROUSEL_FEATURES.length;
    const middle = (totalCards / 2) * cardWidth;
    container.scrollLeft = middle;

    const onScroll = () => {
      if (scrollTimeoutRef.current) clearTimeout(scrollTimeoutRef.current);
      scrollTimeoutRef.current = setTimeout(() => {
        const maxScroll = container.scrollWidth - container.clientWidth;
        if (container.scrollLeft < cardWidth * 4) {
          container.scrollLeft = middle;
        } else if (container.scrollLeft > maxScroll - cardWidth * 4) {
          container.scrollLeft = middle;
        }
      }, 120);
    };

    container.addEventListener("scroll", onScroll, { passive: true });
    return () => {
      container.removeEventListener("scroll", onScroll);
      if (scrollTimeoutRef.current) clearTimeout(scrollTimeoutRef.current);
    };
  }, [isMobile]);

  const goTo = useCallback((direction: -1 | 1) => {
    setScrollIndex((prev) => prev + direction);
    setCurrentIndex(
      (prev) =>
        (prev + direction + CAROUSEL_FEATURES.length) % CAROUSEL_FEATURES.length,
    );
  }, []);

  const handleCarouselAreaClick = useCallback(
    (e: React.MouseEvent<HTMLElement>) => {
      if (isMobile || dragMovedRef.current) return;
      const rect = e.currentTarget.getBoundingClientRect();
      const x = e.clientX - rect.left;
      goTo(x < rect.width / 2 ? -1 : 1);
    },
    [isMobile, goTo],
  );

  const getActiveCarousel = useCallback(() => {
    if (typeof window !== "undefined" && window.innerWidth >= 768) {
      return carouselRef.current;
    }
    return mobileCarouselRef.current;
  }, []);

  const snapActiveToNearest = useCallback(() => {
    if (typeof window !== "undefined" && window.innerWidth >= 768) {
      snapDesktopToNearest();
      return;
    }
    const container = mobileCarouselRef.current;
    if (!container) return;
    const cardWidth = getCardWidth(true);
    const rawIndex = Math.round(container.scrollLeft / cardWidth);
    const left = rawIndex * cardWidth - container.clientWidth / 2 + cardWidth / 2;
    container.scrollTo({ left: Math.max(0, left), behavior: "smooth" });
  }, [snapDesktopToNearest]);

  const onPointerDown = (e: React.PointerEvent<HTMLDivElement>) => {
    const container = getActiveCarousel();
    if (!container) return;
    isDraggingRef.current = true;
    dragMovedRef.current = false;
    dragStartXRef.current = e.clientX;
    dragScrollLeftRef.current = container.scrollLeft;
    container.style.touchAction = "none";
    container.setPointerCapture(e.pointerId);
  };

  const onPointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (!isDraggingRef.current) return;
    const container = getActiveCarousel();
    if (!container) return;
    const walk = e.clientX - dragStartXRef.current;
    if (Math.abs(walk) > 4) {
      dragMovedRef.current = true;
      e.preventDefault();
    }
    container.scrollLeft = dragScrollLeftRef.current - walk;
  };

  const onPointerUp = (e: React.PointerEvent<HTMLDivElement>) => {
    const container = getActiveCarousel();
    if (!container) return;
    container.style.touchAction = "";
    try {
      container.releasePointerCapture(e.pointerId);
    } catch {
      /* already released */
    }
    const didDrag = dragMovedRef.current;
    isDraggingRef.current = false;
    dragMovedRef.current = false;
    if (didDrag) {
      snapActiveToNearest();
    }
  };

  const renderCard = (feature: CarouselFeature, idx: number, mobile: boolean) => {
    const IconComponent = feature.icon;
    return (
      <LandingGlassCard
        key={`${feature.title}-${idx}-${mobile ? "m" : "d"}`}
        size="lg"
        float={false}
        className={`landing-glass-panel--carousel flex-shrink-0 ${styles.carouselCard} select-none flex flex-col items-center justify-center text-center !overflow-visible ${
          mobile ? "w-[280px] min-h-[300px]" : "w-[400px] min-h-[360px]"
        }`}
      >
        <div
          className={`${mobile ? "w-20 h-20 mb-5" : "w-24 h-24 mb-6"} rounded-2xl flex items-center justify-center`}
          style={{ backgroundColor: `${feature.color}20` }}
        >
          <IconComponent
            className={mobile ? "w-10 h-10" : "w-12 h-12"}
            style={{ color: feature.color }}
          />
        </div>
        <h3
          className={`${mobile ? "text-2xl" : "text-3xl"} font-bold text-gray-900 dark:text-white mb-4`}
        >
          {feature.title}
        </h3>
        <p className="text-gray-600 dark:text-gray-300 text-base leading-relaxed max-w-[90%]">
          {feature.description}
        </p>
      </LandingGlassCard>
    );
  };

  return (
    <section
      ref={sectionRef}
      data-section="carousel"
      className={`flex items-center justify-center bg-gray-50 dark:bg-gray-900 px-6 py-12 ${styles.sectionViewport} relative ${!isMobile ? "cursor-none" : ""}`}
      onMouseMove={!isMobile ? handleMouseMove : undefined}
      onMouseLeave={!isMobile ? handleMouseLeave : undefined}
    >
      {!isMobile && (
        <div
          className="fixed pointer-events-none z-[9999]"
          style={{
            left: `${cursorPosition.x}px`,
            top: `${cursorPosition.y}px`,
            transform: "translate(-50%, -50%)",
            opacity: cursorPosition.show ? 1 : 0,
            transition: "opacity 0.2s ease-in-out",
          }}
        >
          <div
            className="w-12 h-12 rounded-full flex items-center justify-center"
            style={{
              backgroundColor: colors.neutral.charcoal,
              boxShadow: "0 0 0 2px rgba(255, 255, 255, 0.35)",
            }}
          >
            {cursorDirection === "left" ? (
              <ChevronLeft className="w-7 h-7 text-white" strokeWidth={3} />
            ) : (
              <ChevronRight className="w-7 h-7 text-white" strokeWidth={3} />
            )}
          </div>
        </div>
      )}

      <div className="w-full flex flex-col items-center relative z-10">
        <h2 className="text-2xl md:text-3xl font-bold text-gray-900 dark:text-white mb-10 text-center">
          Not just a generic Timeline!
        </h2>

        {/* Desktop */}
        <div
          className={`relative hidden md:block w-full max-w-[100vw] cursor-none min-h-[400px] ${styles.carouselViewport}`}
          onClick={handleCarouselAreaClick}
        >
          <div
            ref={carouselRef}
            className={`relative z-10 flex gap-6 overflow-x-auto scrollbar-hide py-10 cursor-none ${styles.carouselTrack}`}
            style={{
              paddingLeft: "calc(50vw - 200px)",
              paddingRight: "calc(50vw - 200px)",
            }}
            onPointerDown={onPointerDown}
            onPointerMove={onPointerMove}
            onPointerUp={onPointerUp}
            onPointerCancel={onPointerUp}
          >
            {Array.from({ length: CAROUSEL.TOTAL_COPIES })
              .flatMap(() => CAROUSEL_FEATURES)
              .map((feature, idx) => renderCard(feature, idx, false))}
          </div>
          <div onClick={(e) => e.stopPropagation()} className="relative z-20">
            <CarouselScrollIndicator label="Click the sides" />
          </div>
        </div>

        {/* Mobile */}
        <div className={`md:hidden relative w-full ${styles.carouselViewport}`}>
          <div
            ref={mobileCarouselRef}
            className={`overflow-x-auto scrollbar-hide w-full py-8 ${styles.carouselTrack}`}
            style={{
              WebkitOverflowScrolling: "touch",
              touchAction: "pan-x",
              overscrollBehaviorX: "contain",
            }}
            onPointerDown={onPointerDown}
            onPointerMove={onPointerMove}
            onPointerUp={onPointerUp}
            onPointerCancel={onPointerUp}
          >
            <div
              className="flex gap-6 pb-6"
              style={{
                paddingLeft: "calc(50vw - 140px)",
                paddingRight: "calc(50vw - 140px)",
                width: "max-content",
              }}
            >
              {Array.from({ length: 10 })
                .flatMap(() => CAROUSEL_FEATURES)
                .map((feature, idx) => renderCard(feature, idx, true))}
            </div>
          </div>
          <div className="w-full flex justify-center mt-4">
            <CarouselScrollIndicator label="Drag" />
          </div>
        </div>
      </div>

      <style>{`
        .scrollbar-hide::-webkit-scrollbar { display: none; }
        .scrollbar-hide { -ms-overflow-style: none; scrollbar-width: none; }
      `}</style>
    </section>
  );
}

export const LandingCarouselMemo = memo(LandingCarousel);
export { LandingCarouselMemo as LandingCarousel };
