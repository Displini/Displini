import { useEffect } from "react";
import { Button } from "@/app/components/ui/button";
import {
  loadAnalytics,
  saveAnalyticsConsent,
  useAnalyticsConsent,
} from "@/lib/analytics";

/** Asks once whether Google Analytics may be used. Nothing is loaded before the answer. */
export function AnalyticsConsent() {
  const consent = useAnalyticsConsent();
  useEffect(loadAnalytics, []);
  if (consent) return null;

  return (
    <section
      aria-label="Analytics cookies"
      className="fixed inset-x-4 bottom-24 z-[200] mx-auto max-w-md rounded-xl border bg-background p-4 text-foreground shadow-lg md:bottom-4"
    >
      <p className="mb-3 text-sm">
        May we use Google Analytics cookies to see how Displini is used? See our{" "}
        <a href="/privacy" className="underline">
          privacy policy
        </a>
        .
      </p>
      <div className="grid grid-cols-2 gap-2">
        <Button variant="outline" onClick={() => saveAnalyticsConsent("denied")}>
          Decline
        </Button>
        <Button variant="outline" onClick={() => saveAnalyticsConsent("granted")}>
          Accept
        </Button>
      </div>
    </section>
  );
}

/** Lets someone take back or change their answer. */
export function AnalyticsChoice() {
  const consent = useAnalyticsConsent();
  if (!consent) return null;
  const isGranted = consent === "granted";

  return (
    <p className="mt-3 text-sm sm:text-base text-gray-600 dark:text-gray-300">
      Analytics cookies are {isGranted ? "on" : "off"}.{" "}
      <button
        type="button"
        className="underline"
        onClick={() => saveAnalyticsConsent(isGranted ? "denied" : "granted")}
      >
        Turn them {isGranted ? "off" : "on"}
      </button>
    </p>
  );
}
