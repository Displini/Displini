import { forwardRef } from "react";
import { motion, type HTMLMotionProps } from "framer-motion";
import { cn } from "@/lib/utils";

type LandingGlassSize = "lg" | "md" | "sm";

const sizeLayoutClasses: Record<LandingGlassSize, string> = {
  lg: "relative rounded-3xl p-8 md:p-12 overflow-hidden",
  md: "relative rounded-2xl p-6 md:p-8 overflow-hidden",
  sm: "relative rounded-2xl p-4 sm:p-5 overflow-hidden",
};

export interface LandingGlassCardProps extends HTMLMotionProps<"motion.div"> {
  size?: LandingGlassSize;
  float?: boolean;
  hoverLift?: boolean;
  isHovered?: boolean;
}

export const LandingGlassCard = forwardRef<HTMLDivElement, LandingGlassCardProps>(
  function LandingGlassCard(
    {
      size = "lg",
      float = true,
      hoverLift = false,
      isHovered = false,
      className,
      children,
      ...props
    },
    ref,
  ) {
    const yFloat = size === "lg" ? [0, -10, 0] : [0, -8, 0];

    return (
      <motion.div
        ref={ref}
        className={cn("landing-glass-panel", sizeLayoutClasses[size], className)}
        data-lift-hover={hoverLift ? "true" : undefined}
        data-hovered={hoverLift && isHovered ? "true" : undefined}
        animate={{
          ...(float ? { y: yFloat } : {}),
          ...(hoverLift ? { scale: isHovered ? 1.02 : 1 } : {}),
        }}
        transition={{
          y: float
            ? {
                duration: size === "lg" ? 4 : 3.5,
                repeat: Infinity,
                ease: "easeInOut",
              }
            : undefined,
          scale: { duration: 0.3 },
        }}
        {...props}
      >
        {children}
      </motion.div>
    );
  },
);
