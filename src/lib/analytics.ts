import { useSyncExternalStore } from "react";

const CONSENT_KEY = "analyticsConsent";
const CONSENT_CHANGED = "analyticsConsentChanged";
const TAG_MANAGER_ID = "GTM-K3NM436V";
const ANALYTICS_ID = "G-TJMTZHQZR5";

export type AnalyticsConsent = "granted" | "denied";

let isLoaded = false;

function getConsent(): AnalyticsConsent | null {
  const saved = localStorage.getItem(CONSENT_KEY);
  return saved === "granted" || saved === "denied" ? saved : null;
}

function subscribe(onChange: () => void): () => void {
  window.addEventListener(CONSENT_CHANGED, onChange);
  return () => window.removeEventListener(CONSENT_CHANGED, onChange);
}

/** The visitor's choice, or null when they haven't made one. */
export function useAnalyticsConsent(): AnalyticsConsent | null {
  return useSyncExternalStore(subscribe, getConsent);
}

export function saveAnalyticsConsent(consent: AnalyticsConsent): void {
  localStorage.setItem(CONSENT_KEY, consent);
  window.dispatchEvent(new Event(CONSENT_CHANGED));
  if (consent === "granted") {
    loadAnalytics();
  } else {
    removeAnalyticsCookies();
    // Scripts that already run can only be stopped by loading the page again.
    if (isLoaded) window.location.reload();
  }
}

/** Loads Google's scripts, but only for someone who agreed to it. */
export function loadAnalytics(): void {
  if (isLoaded || getConsent() !== "granted") return;
  isLoaded = true;

  const layer: unknown[] = ((window as { dataLayer?: unknown[] }).dataLayer ??= []);
  // Google reads the `arguments` object itself; a plain array is ignored.
  function gtag(..._args: unknown[]) {
    layer.push(arguments);
  }
  layer.push({ "gtm.start": Date.now(), event: "gtm.js" });
  gtag("js", new Date());
  gtag("config", ANALYTICS_ID);
  addScript(`https://www.googletagmanager.com/gtm.js?id=${TAG_MANAGER_ID}`);
  addScript(`https://www.googletagmanager.com/gtag/js?id=${ANALYTICS_ID}`);
}

function addScript(address: string): void {
  const script = document.createElement("script");
  script.async = true;
  script.src = address;
  document.head.appendChild(script);
}

function removeAnalyticsCookies(): void {
  const domain = window.location.hostname.split(".").slice(-2).join(".");
  for (const cookie of document.cookie.split(";")) {
    const name = cookie.split("=")[0].trim();
    if (!name.startsWith("_ga")) continue;
    document.cookie = `${name}=; path=/; max-age=0`;
    document.cookie = `${name}=; path=/; max-age=0; domain=.${domain}`;
  }
}
