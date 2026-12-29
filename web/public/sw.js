const cacheName = "clicklive-5";
self.oninstall = (e) =>
  e.waitUntil(
    (async () => {
      const c = await caches.open(cacheName);
      const page = await fetch("/", { cache: "reload" });
      const html = await page.clone().text();
      await c.addAll(
        [...html.matchAll(/"(\/assets\/[^"]+)"/g)].map((x) => x[1]),
      );
      await c.addAll(["/logo.svg", "/icon.svg"]);
      await c.put("/", page);
    })(),
  );
self.onactivate = (e) =>
  e.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((k) => k.startsWith("clicklive-") && k !== cacheName)
            .map((k) => caches.delete(k)),
        ),
      ),
  );
self.onfetch = (e) => {
  const url = new URL(e.request.url);
  if (
    url.origin === location.origin &&
    (["/", "/logo.svg", "/icon.svg"].includes(url.pathname) ||
      url.pathname.startsWith("/assets/"))
  )
    e.respondWith(fetch(e.request).catch(() => caches.match(e.request)));
};
