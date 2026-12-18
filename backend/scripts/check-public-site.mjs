// Read-only post-deployment checks. Never print HTML or the configured contact.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createHash } from "node:crypto";

const [siteURL, catalogURL] = process.argv.slice(2);
assert.ok(siteURL && catalogURL, "Usage: node scripts/check-public-site.mjs PUBLIC_SITE_URL CATALOG_URL");
const base = new URL(siteURL);
assert.equal(base.protocol, "https:");
assert.equal(base.pathname, "/tempo/index.html");
const checks = [];
const check = (condition, name) => { assert.ok(condition, name); checks.push(name); };
const get = path => fetch(new URL(path, base), { redirect: "manual", signal: AbortSignal.timeout(15_000) });
const escapeHTML = value => value.replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
const contact = (await readFile("../release/private/support-contact.txt", "utf8")).trim();
for (const page of ["", "privacy.html", "support.html"]) {
  const response = await get(page);
  check(response.status === 200, `GET /tempo/${page || 'index.html'}: 200`);
  check(response.headers.get("cache-control") === "no-store", `HTML caching: ${page || "home"}`);
  check(response.headers.get("content-security-policy")?.includes("default-src 'none'"), `CSP: ${page || "home"}`);
  const body = await response.text();
  check(body.includes("CueFit") && !/\bTempo\b/i.test(body), `CueFit branding: ${page || "home"}`);
  check(!/\{\{|Release preview/.test(body), `Complete static HTML: ${page || "home"}`);
  const scripts = body.match(/<script[^>]*>[\s\S]*?<\/script>/g) ?? [];
  check(scripts.length === (page ? 0 : 1) && scripts.every(script => /^<script src="assets\/preview\.js\?v=[a-f0-9]{12}" defer><\/script>$/.test(script)), `Only the local preview controller: ${page || "home"}`);
  if (page) check(body.includes(`href="${escapeHTML(contact)}"`), `Configured contact: ${page}`);
  else check(body.includes("Coming to the App Store") && !body.includes("Download on the App Store"), "Honest prelaunch availability");
}
for (const asset of ["style.css", "assets/preview.js", "assets/app-preview.mp4", ...["icon", "store-01-library", "store-02-routine", "store-03-workout", "store-04-challenge", "store-05-history"].map(name => `assets/${name}.png`)]) {
  const response = await get(asset);
  check(response.status === 200, `GET /tempo/${asset}: 200`);
  const remote = Buffer.from(await response.arrayBuffer());
  const local = await readFile(`dist/site-lambda/public/${asset}`);
  check(createHash("sha256").update(remote).digest("hex") === createHash("sha256").update(local).digest("hex"), `Deployed asset matches bundle: ${asset}`);
  if (asset.endsWith(".png")) check(response.headers.get("content-type") === "image/png", `Binary PNG: ${asset}`);
}
const probe = await fetch(new URL('assets/app-preview.mp4', base), { headers: { range: 'bytes=0-1' }, signal: AbortSignal.timeout(15_000) });
check(probe.status === 206 && probe.headers.get('content-type') === 'video/mp4', 'Safari media probe returns partial MP4');
check(probe.headers.get('content-range')?.startsWith('bytes 0-1/'), 'Media probe declares the correct byte range');
check((await probe.arrayBuffer()).byteLength === 2, 'Media probe delivers exactly two binary bytes');
const redirect = await get("/tempo");
check(redirect.status === 302 && redirect.headers.get("location") === "/tempo/index.html", "Canonical public path redirect");
check((await get("assets/unknown.png")).status === 404, "Unknown asset rejected");
check((await get("/")).status === 200, "Owner dashboard still available");
const config = await (await get("/config.json")).json();
check(config.demo === false && config.challengesEnabled === true && config.reportingEnabled === true, "Production owner feature configuration preserved");
for (const path of ["/admin/requests", "/admin/challenges", "/admin/challenge-reports"]) check((await get(path)).status === 401, `Anonymous admin rejected: ${path}`);
const catalogResponse = await fetch(catalogURL, { signal: AbortSignal.timeout(15_000) });
check(catalogResponse.status === 200, "Public challenge catalog available");
const catalog = await catalogResponse.json();
check(catalog.challenges?.length === 2, "Two starter challenges remain published");
console.log(JSON.stringify({ passed: checks.length, checks }, null, 2));
