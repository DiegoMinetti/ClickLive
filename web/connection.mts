// Treat a scan as an address, never as navigation or a command.
export function serverOrigin(input: string, scan = false) {
  const raw = input.trim();
  if (/^http:\/\//i.test(raw))
    throw Error(
      "Activá HTTPS en la computadora, reiniciá ClickLive y escaneá el nuevo QR.",
    );
  if (
    !raw ||
    raw.length > 512 ||
    /[\\?#@\s]/.test(raw) ||
    (scan && !/^https:\/\//i.test(raw))
  )
    throw Error();
  const explicit = raw.includes("://");
  const url = new URL(explicit ? raw : "https://" + raw);
  if (
    url.protocol !== "https:" ||
    url.pathname !== "/" ||
    url.username ||
    url.password ||
    !url.hostname
  )
    throw Error();
  if (
    scan &&
    !(
      /^(?:10\.|192\.168\.|172\.(?:1[6-9]|2\d|3[01])\.)/.test(url.hostname) &&
      /^\d+\.\d+\.\d+\.\d+$/.test(url.hostname)
    ) &&
    !url.hostname.endsWith(".local")
  )
    throw Error();
  if (!explicit && !url.port) url.port = "8080";
  return url.origin;
}
