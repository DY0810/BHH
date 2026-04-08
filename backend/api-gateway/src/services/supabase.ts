import { config } from "../config.js";

interface SupabaseRequestOptions {
  path: string;
  method?: string;
  body?: unknown;
  token?: string;
  headers?: Record<string, string>;
}

export async function supabaseRequest<T>(
  opts: SupabaseRequestOptions,
): Promise<T> {
  const url = `${config.supabaseUrl}${opts.path}`;
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
    apikey: config.supabaseAnonKey,
    Authorization: `Bearer ${opts.token || config.supabaseAnonKey}`,
    ...opts.headers,
  };

  const res = await fetch(url, {
    method: opts.method || "GET",
    headers,
    body: opts.body ? JSON.stringify(opts.body) : undefined,
  });

  if (!res.ok) {
    const text = await res.text();
    throw new Error(`Supabase ${res.status}: ${text}`);
  }

  const text = await res.text();
  if (!text) return undefined as T;
  return JSON.parse(text) as T;
}

export async function supabaseRPC<T>(
  functionName: string,
  params: Record<string, unknown> = {},
  token?: string,
  extraHeaders?: Record<string, string>,
): Promise<T> {
  return supabaseRequest<T>({
    path: `/rest/v1/rpc/${functionName}`,
    method: "POST",
    body: params,
    token,
    headers: extraHeaders,
  });
}
