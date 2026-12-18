const escapeHTML = (value: string) => value.replace(/[&<>"']/g, character => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[character]!);

export function publicSiteHTML(template: string, contact: string | undefined, appStoreURL: string | undefined): string | undefined {
  if (!contact || /[\u0000-\u0020\u007f<>"']/.test(contact)) return undefined;
  try {
    const target = new URL(contact);
    if (target.username || target.password) return undefined;
    if (target.protocol === "mailto:") {
      if (!/^[^@?]+@[^@?]+\.[^@?]+$/.test(target.pathname) || target.search) return undefined;
    } else if (target.protocol !== "https:" || !target.hostname) return undefined;
  } catch { return undefined; }
  let download = '<span class="coming-soon">Coming to the App Store</span>';
  let availability = '<p>The App Store release is being prepared. Check back here for the download link. CueFit will be free, with no purchases or subscriptions.</p>';
  if (appStoreURL) {
    try {
      const url = new URL(appStoreURL);
      if (/[\u0000-\u0020\u007f<>"']/.test(appStoreURL) || url.protocol !== "https:" || url.hostname !== "apps.apple.com" || url.port || url.username || url.password ||
          !/^\/(?:[a-z]{2}\/)?app\/(?:[^/]+\/)?id[1-9][0-9]*\/?$/i.test(url.pathname)) return undefined;
      download = `<a class="button" href="${escapeHTML(appStoreURL)}">Download on the App Store</a>`;
      availability = '<p>CueFit is free on the App Store, with no purchases or subscriptions.</p>';
    } catch { return undefined; }
  }
  return template.replaceAll("{{CONTACT}}", `<p><a class="contact" href="${escapeHTML(contact)}">Contact CueFit’s developer</a></p>`)
    .replaceAll("{{DOWNLOAD}}", download).replaceAll("{{AVAILABILITY}}", availability);
}

export const publicSiteFiles: Record<string, [string, string]> = {
  "/tempo/": ["public/index.html", "text/html; charset=utf-8"],
  "/tempo/index.html": ["public/index.html", "text/html; charset=utf-8"],
  "/tempo/privacy.html": ["public/privacy.html", "text/html; charset=utf-8"],
  "/tempo/support.html": ["public/support.html", "text/html; charset=utf-8"],
  "/tempo/style.css": ["public/style.css", "text/css; charset=utf-8"],
  "/tempo/assets/preview.js": ["public/assets/preview.js", "text/javascript; charset=utf-8"],
  "/tempo/assets/app-preview.mp4": ["public/assets/app-preview.mp4", "video/mp4"],
  ...Object.fromEntries(["icon", "store-01-library", "store-02-routine", "store-03-workout", "store-04-challenge", "store-05-history"]
    .map(name => [`/tempo/assets/${name}.png`, [`public/assets/${name}.png`, "image/png"]])),
};
