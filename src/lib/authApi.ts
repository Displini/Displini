import { apiRequest } from "@/lib/queryClient";

export interface AuthUser {
  email: string;
}

export async function fetchCurrentUser(): Promise<AuthUser | null> {
  const res = await fetch("/api/auth/me", { credentials: "include" });
  if (res.status === 401) {
    return null;
  }
  if (!res.ok) {
    throw new Error("Failed to verify session");
  }
  const data = (await res.json()) as { user: AuthUser | null };
  return data.user;
}

export async function loginWithCredentials(
  email: string,
  password: string,
  rememberMe = false,
): Promise<AuthUser> {
  const res = await fetch("/api/auth/login", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    credentials: "include",
    body: JSON.stringify({ email, password, rememberMe }),
  });

  const data = (await res.json()) as {
    success?: boolean;
    user?: AuthUser;
    message?: string;
  };

  if (!res.ok || !data.success || !data.user) {
    throw new Error(data.message || `Login failed (${res.status})`);
  }

  return data.user;
}

export async function logoutSession(): Promise<void> {
  await apiRequest("POST", "/api/auth/logout");
}
