import { Ratelimit } from "@upstash/ratelimit";
import { Redis } from "@upstash/redis";

let ratelimitInstance: Ratelimit | null = null;

function getRatelimit(): Ratelimit | null {
  if (ratelimitInstance) return ratelimitInstance;
  const url = process.env.UPSTASH_REDIS_REST_URL;
  const token = process.env.UPSTASH_REDIS_REST_TOKEN;
  if (!url || !token) return null;

  ratelimitInstance = new Ratelimit({
    redis: new Redis({ url, token }),
    limiter: Ratelimit.slidingWindow(20, "1 m"),
    prefix: "attendance:lookup",
  });
  return ratelimitInstance;
}

export async function checkLookupRateLimit(ip: string): Promise<{
  allowed: boolean;
}> {
  const rl = getRatelimit();
  if (!rl) {
    // Allow in local dev when Upstash is not configured
    return { allowed: true };
  }
  const res = await rl.limit(ip);
  return { allowed: res.success };
}
