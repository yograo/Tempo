import assert from "node:assert/strict";
import { createRequire } from "node:module";
import { test } from "node:test";
import { publicSiteHTML } from "../src/public-site.js";

const template = "{{CONTACT}} {{DOWNLOAD}} {{AVAILABILITY}}";
test("public site uses coming-soon copy until an App Store listing is configured", () => {
  const html = publicSiteHTML(template, "mailto:support@example.com", "")!;
  assert.match(html, /Coming to the App Store/);
  assert.match(html, /no purchases or subscriptions/);
  assert.match(html, /href="mailto:support@example.com"/);
  assert.doesNotMatch(html, /Download on the App Store|\{\{/);
  const live = publicSiteHTML(template, "https://example.com/contact?a=1&b=2", "https://apps.apple.com/us/app/tempo/id123456789")!;
  assert.match(live, /Download on the App Store/);
  assert.match(live, /a=1&amp;b=2/);
  assert.doesNotMatch(live, /Coming to the App Store/);
});

test("public site rejects unsafe contact and fabricated download destinations", () => {
  for (const contact of [undefined, "", "javascript:alert(1)", "http://example.com", "https://user:pass@example.com", "mailto:invalid", "mailto:a@example.com?bcc=b@example.com", 'mailto:a@example.com\"', "mailto:a@example.com\n"]) {
    assert.equal(publicSiteHTML(template, contact, ""), undefined);
  }
  for (const url of ["https://example.com/app/id123", "https://apps.apple.com", "https://apps.apple.com/app/tempo", "https://apps.apple.com.evil.example/app/id123", "http://apps.apple.com/app/id123", "https://apps.apple.com:444/app/id123", "https://user@apps.apple.com/app/id123", "https://apps.apple.com/app/id0"]) {
    assert.equal(publicSiteHTML(template, "mailto:support@example.com", url), undefined);
  }
});

test("public website bundle serves complete HTML, images, and allowlisted paths without exposing owner configuration", async () => {
  process.env.AUTH_ORIGIN = "https://tempo-test.auth.us-east-2.amazoncognito.com";
  process.env.CLIENT_ID = "test-client";
  process.env.PUBLIC_SUPPORT_CONTACT = "mailto:support@example.com";
  process.env.PUBLIC_APP_STORE_URL = "";
  const site = createRequire(import.meta.url)("../site-lambda/index.js");
  const get = (rawPath: string, method = "GET") => site.handler({ rawPath, requestContext: { http: { method } } });
  assert.equal((await get("/tempo")).headers.location, "/tempo/index.html");
  for (const path of ["/tempo/", "/tempo/index.html", "/tempo/privacy.html", "/tempo/support.html"]) {
    const response = await get(path);
    assert.equal(response.statusCode, 200, path);
    assert.equal(response.headers["cache-control"], "no-store");
    assert.match(response.headers["content-security-policy"], /default-src 'none'/);
    assert.doesNotMatch(response.body, /\{\{|test-client|amazoncognito/);
    const scripts = response.body.match(/<script[^>]*>[\s\S]*?<\/script>/g) ?? [];
    assert.equal(scripts.length, /privacy|support/.test(path) ? 0 : 1);
    for (const script of scripts) assert.match(script, /^<script src="assets\/preview\.js\?v=[a-f0-9]{12}" defer><\/script>$/);
  }
  assert.match((await get("/tempo/")).body, /Coming to the App Store/);
  assert.match((await get("/tempo/index.html")).body, /<video id="app-preview" muted loop playsinline preload="none"/);
  assert.match((await get("/tempo/support.html")).body, /mailto:support@example.com/);
  const css = await get("/tempo/style.css");
  assert.equal(css.statusCode, 200);
  assert.equal(css.headers["content-type"], "text/css; charset=utf-8");
  for (const asset of ["icon", "store-01-library", "store-02-routine", "store-03-workout", "store-04-challenge", "store-05-history"]) {
    const response = await get(`/tempo/assets/${asset}.png`);
    assert.equal(response.statusCode, 200);
    assert.equal(response.isBase64Encoded, true);
    assert.equal(response.headers["content-type"], "image/png");
    assert.equal(Buffer.from(response.body, "base64").subarray(0, 8).toString("hex"), "89504e470d0a1a0a");
    assert.ok(response.body.length < 5_900_000, "Must fit Lambda's synchronous response limit including base64");
  }
  for (const path of ["/tempo/assets/unknown.png", "/tempo/assets/../../index.js", "/tempo/config.json", "/tempo/private/support-contact.txt"]) assert.equal((await get(path)).statusCode, 404);
  assert.equal((await get("/tempo/", "POST")).statusCode, 404);
  delete process.env.PUBLIC_SUPPORT_CONTACT;
  assert.equal((await get("/tempo/")).statusCode, 503);
  assert.equal((await get("/")).statusCode, 200, "Owner dashboard remains available without public-site contact configuration");
});

test("recorded app preview supports Safari byte probes and bounded media ranges", async () => {
  process.env.AUTH_ORIGIN = "https://tempo-test.auth.us-east-2.amazoncognito.com";
  process.env.CLIENT_ID = "test-client";
  const site = createRequire(import.meta.url)("../site-lambda/index.js");
  const get = (range?: string) => site.handler({ rawPath: "/tempo/assets/app-preview.mp4", headers: range ? { range } : {}, requestContext: { http: { method: "GET" } } });
  const full = await get();
  assert.equal(full.statusCode, 200);
  assert.equal(full.isBase64Encoded, true);
  assert.equal(full.headers["content-type"], "video/mp4");
  assert.equal(full.headers["accept-ranges"], "bytes");
  assert.ok(full.body.length < 5_900_000, "Video must fit Lambda's response limit including base64");
  const bytes = Buffer.from(full.body, "base64");
  assert.equal(bytes.subarray(4, 8).toString(), "ftyp");
  for (const [range, start, end] of [["bytes=0-1", 0, 1], ["bytes=10-", 10, bytes.length - 1], ["bytes=-10", bytes.length - 10, bytes.length - 1], ["bytes=0-999999999", 0, bytes.length - 1]] as const) {
    const response = await get(range);
    assert.equal(response.statusCode, 206);
    assert.equal(response.headers["content-range"], `bytes ${start}-${end}/${bytes.length}`);
    assert.equal(Number(response.headers["content-length"]), end - start + 1);
    assert.deepEqual(Buffer.from(response.body, "base64"), bytes.subarray(start, end + 1));
  }
  for (const range of ["bytes=-", "bytes=-0", "bytes=9-2", `bytes=${bytes.length}-`, "bytes=0-1,3-5", "bytes=oops", "bytes=99999999999999999999999-"]) {
    const response = await get(range);
    assert.equal(response.statusCode, 416, range);
    assert.equal(response.headers["content-range"], `bytes */${bytes.length}`);
    assert.equal(response.body, "");
  }
});
