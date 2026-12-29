// The build includes the HTML fingerprint so each bundle gets a matching shell.
const cacheName = "clicklive-7-__BUILD__";
const files = [
  "/logo.svg",
  "/personal-click.js",
  "/icon.svg",
  "/manifest.webmanifest",
  "/192.png",
  "/512.png",
];
self.oninstall = (event) =>
  event.waitUntil(
    (async () => {
      const cache = await caches.open(cacheName);
      const page = await fetch("/", { cache: "reload" });
      if (!page.ok) throw Error("No se pudo instalar ClickLive");
      const html = await page.clone().text();
      const assets = [...html.matchAll(/"(\/assets\/[^"]+)"/g)].map(
        (m) => m[1],
      );
      if (!assets.length) throw Error("Falta la interfaz");
      await cache.addAll(
        [...files, ...assets].map(
          (path) => new Request(path, { cache: "reload" }),
        ),
      );
      await cache.put("/", page);
      // Legacy shells have no action to activate a waiting update. Switch
      // caches once, after a complete install, without navigating open tabs.
      const keys=await caches.keys();
      if(keys.some(k=>/^clicklive-[1-6](?:-|$)/.test(k))&&!keys.some(k=>k!==cacheName&&k.startsWith("clicklive-7-")))
        await self.skipWaiting();
    })(),
  );
self.onactivate = (event) =>
  event.waitUntil(
    (async () => {
      for (const key of await caches.keys())
        if (key.startsWith("clicklive-") && key !== cacheName)
          await caches.delete(key);
      await self.clients.claim();
    })(),
  );
self.onfetch = (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== "GET" || url.origin !== location.origin) return;
  const path = url.pathname;
  if (path !== "/" && !files.includes(path) && !path.startsWith("/assets/"))
    return;
  event.respondWith(
    (async () => {
      const cache = await caches.open(cacheName);
      return (await cache.match(path)) || fetch(event.request);
    })(),
  );
};

// Explicit update only. Other tabs may still be playing or editing.
self.onmessage = (event) => {
  if (event.data === "recover" && event.source && new URL(event.source.url).pathname==="/actualizar.html"){
    event.waitUntil(self.skipWaiting());
    return;
  }
  if (event.data !== "activate" || !event.ports[0]) return;
  event.waitUntil(
    (async () => {
      const pages = await self.clients.matchAll({
        type: "window",
        includeUncontrolled: true,
      });
      if (pages.length > 1) {
        event.ports[0].postMessage("busy");
        return;
      }
      event.ports[0].postMessage("ok");
      await self.skipWaiting();
    })(),
  );
};
