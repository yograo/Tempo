import { readFileSync } from "node:fs";
import { join } from "node:path";
import { exerciseIcons } from "./exercise-icons.js";
import { publicSiteFiles, publicSiteHTML } from "./public-site.js";
import type { APIGatewayProxyEventV2, APIGatewayProxyStructuredResultV2 } from "aws-lambda";
const files: Record<string, [string, string]> = {
  "/": ["index.html", "text/html; charset=utf-8"],
  "/app.js": ["app.js", "text/javascript; charset=utf-8"],
  "/auth.js": ["auth.js", "text/javascript; charset=utf-8"],
  "/model.js": ["model.js", "text/javascript; charset=utf-8"],
  "/reports.js": ["reports.js", "text/javascript; charset=utf-8"],
  "/challenges.js": ["challenges.js", "text/javascript; charset=utf-8"],
  "/challenge-model.js": ["challenge-model.js", "text/javascript; charset=utf-8"],
  "/routines.js": ["routines.js", "text/javascript; charset=utf-8"],
  "/routine-model.js": ["routine-model.js", "text/javascript; charset=utf-8"],
  "/style.css": ["style.css", "text/css; charset=utf-8"],
  "/exercise-icons.svg": ["exercise-icons.svg", "image/svg+xml"],
  ...Object.fromEntries(exerciseIcons.map(icon => [`/icons/${icon.id}.svg`, [`icons/${icon.id}.svg`, "image/svg+xml"] as [string, string]])),
};
export async function handler(event: APIGatewayProxyEventV2): Promise<APIGatewayProxyStructuredResultV2> {
  const authOrigin = process.env.AUTH_ORIGIN;
  const clientId = process.env.CLIENT_ID;
  if (!authOrigin || !/^https:\/\/[a-z0-9-]+\.auth\.[a-z0-9-]+\.amazoncognito\.com$/.test(authOrigin) || !clientId) throw new Error("Invalid dashboard configuration.");
  const headers = {
    "cache-control": "no-store", "x-content-type-options": "nosniff", "referrer-policy": "no-referrer",
    "strict-transport-security": "max-age=31536000; includeSubDomains", "x-frame-options": "DENY",
    "permissions-policy": "camera=(), microphone=(), geolocation=()",
    "content-security-policy": `default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self' ${authOrigin}; base-uri 'none'; form-action 'self'; frame-ancestors 'none'`,
  };
  if (event.requestContext.http.method !== "GET") return { statusCode: 404, headers, body: "Not found" };
  if (event.rawPath === "/tempo") return { statusCode: 302, headers: { ...headers, location: "/tempo/index.html" }, body: "" };
  const publicFile = publicSiteFiles[event.rawPath];
  if (publicFile) {
    const publicHeaders = { ...headers, "content-type": publicFile[1],
      "content-security-policy": "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; media-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'" };
    if (publicFile[1] === "image/png" || publicFile[1] === "video/mp4") {
      const data = readFileSync(join(__dirname, publicFile[0]));
      const binaryHeaders = { ...publicHeaders, "cache-control": "public, max-age=3600" };
      if (publicFile[1] === "video/mp4") {
        // Safari probes media with byte ranges. Bound every response to the
        // allowlisted local file; never interpret a range as a filesystem path.
        const mediaHeaders = { ...binaryHeaders, "accept-ranges": "bytes" };
        const range = event.headers?.range ?? event.headers?.Range;
        if (range) {
          const match = /^bytes=(\d*)-(\d*)$/.exec(range);
          let start = 0, end = data.length - 1;
          if (match?.[1]) { start = Number(match[1]); if (match[2]) end = Math.min(Number(match[2]), end); }
          else if (match?.[2]) start = Math.max(0, data.length - Number(match[2]));
          if (!match || (!match[1] && !match[2]) || !Number.isSafeInteger(start) || !Number.isSafeInteger(end) || start >= data.length || end < start) {
            return { statusCode: 416, headers: { ...mediaHeaders, "content-range": `bytes */${data.length}` }, body: "" };
          }
          const part = data.subarray(start, end + 1);
          return { statusCode: 206, headers: { ...mediaHeaders, "content-range": `bytes ${start}-${end}/${data.length}`, "content-length": String(part.length) }, isBase64Encoded: true, body: part.toString("base64") };
        }
        return { statusCode: 200, headers: { ...mediaHeaders, "content-length": String(data.length) }, isBase64Encoded: true, body: data.toString("base64") };
      }
      return { statusCode: 200, headers: binaryHeaders, isBase64Encoded: true, body: data.toString("base64") };
    }
    const content = readFileSync(join(__dirname, publicFile[0]), "utf8");
    if (publicFile[1].startsWith("text/html")) {
      const body = publicSiteHTML(content, process.env.PUBLIC_SUPPORT_CONTACT, process.env.PUBLIC_APP_STORE_URL);
      if (!body) return { statusCode: 503, headers: publicHeaders, body: "Public website configuration unavailable." };
      return { statusCode: 200, headers: publicHeaders, body };
    }
    return { statusCode: 200, headers: { ...publicHeaders, "cache-control": "public, max-age=3600" }, body: content };
  }
  if (event.rawPath === "/config.json") return { statusCode: 200, headers: { ...headers, "content-type": "application/json" }, body: JSON.stringify({ authOrigin, clientId, demo: false, challengesEnabled: process.env.CHALLENGES_ENABLED === "true", reportingEnabled: process.env.REPORTING_ENABLED === "true" }) };
  const file = files[event.rawPath];
  if (!file) return { statusCode: 404, headers, body: "Not found" };
  return { statusCode: 200, headers: { ...headers, "content-type": file[1] }, body: readFileSync(join(__dirname, file[0]), "utf8") };
}
