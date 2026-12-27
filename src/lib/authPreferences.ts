const REMEMBER_KEY = "displini_remember_me";
const EMAIL_KEY = "displini_remembered_email";

export function getRememberMePreference(): boolean {
  if (typeof localStorage === "undefined") return false;
  return localStorage.getItem(REMEMBER_KEY) === "true";
}

export function getRememberedEmail(): string {
  if (typeof localStorage === "undefined") return "";
  if (!getRememberMePreference()) return "";
  return localStorage.getItem(EMAIL_KEY) ?? "";
}

export function saveRememberMePreference(remember: boolean, email: string): void {
  if (typeof localStorage === "undefined") return;

  if (remember) {
    localStorage.setItem(REMEMBER_KEY, "true");
    localStorage.setItem(EMAIL_KEY, email.trim().toLowerCase());
  } else {
    localStorage.removeItem(REMEMBER_KEY);
    localStorage.removeItem(EMAIL_KEY);
  }
}

export function clearRememberMePreference(): void {
  if (typeof localStorage === "undefined") return;
  localStorage.removeItem(REMEMBER_KEY);
  localStorage.removeItem(EMAIL_KEY);
}
