// Lightweight static server for Godot 4 Web exports with no-store caching
// so collaborators always receive fresh builds on F5 refresh.

const port = Number(process.env.PORT ?? 8765);
const rootDir = new URL("../builds/web/", import.meta.url);

const mimeTypes: Record<string, string> = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".wasm": "application/wasm",
  ".pck": "application/octet-stream",
  ".png": "image/png",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".json": "application/json; charset=utf-8",
  ".css": "text/css; charset=utf-8",
};

function getMime(pathname: string): string {
  const dot = pathname.lastIndexOf(".");
  if (dot === -1) {
    return "application/octet-stream";
  }
  return mimeTypes[pathname.slice(dot).toLowerCase()] ?? "application/octet-stream";
}

const server = Bun.serve({
  port,
  hostname: "0.0.0.0",
  async fetch(req) {
    const url = new URL(req.url);
    let rel = decodeURIComponent(url.pathname);
    if (rel === "/" || rel === "") {
      rel = "/index.html";
    }
    if (rel.includes("..")) {
      return new Response("Forbidden", { status: 403 });
    }

    const fileUrl = new URL("." + rel, rootDir);
    const file = Bun.file(fileUrl);
    if (!(await file.exists())) {
      return new Response("Not Found", { status: 404 });
    }

    return new Response(file, {
      headers: {
        "Content-Type": getMime(rel),
        "Cache-Control": "no-store, no-cache, must-revalidate",
        "Cross-Origin-Opener-Policy": "same-origin",
        "Cross-Origin-Embedder-Policy": "require-corp",
      },
    });
  },
});

console.log(`Upgrade City web server listening at http://localhost:${server.port}`);
