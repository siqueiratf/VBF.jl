// Bundle the member view and the sqlite-wasm-http workers into ../assets/js/ (ignored by git).
import * as esbuild from "esbuild";
import fs from "node:fs";
import path from "node:path";

const out = "../assets/js";
fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });
// The library takes the file size from the Content-Length of a HEAD request. GitHub Pages
// compresses that response (Content-Encoding: gzip), and Content-Length is then the size of the
// compressed file. With a Content-Encoding, the patch reads the size from the Content-Range of a
// one-byte Range request. A Range response is not compressed. The build stops if the library
// code changes and a patch does not apply.
const sizeHelpers = `
async function vbfFileSize(url, head, headers) {
  const length = BigInt(head.headers.get("Content-Length") ?? 0);
  if (!head.headers.get("Content-Encoding")) return length;
  const r = await fetch(url, { headers: Object.assign({}, headers, { Range: "bytes=0-0" }) });
  const total = /\\/(\\d+)$/.exec(r.headers.get("Content-Range") ?? "");
  await r.arrayBuffer();
  return total ? BigInt(total[1]) : length;
}
function vbfFileSizeSync(url, xhr, headers) {
  const length = BigInt(xhr.getResponseHeader("Content-Length") ?? 0);
  if (!xhr.getResponseHeader("Content-Encoding")) return length;
  const r = new XMLHttpRequest();
  r.open("GET", url, false);
  for (const [k, v] of Object.entries(Object.assign({}, headers, { Range: "bytes=0-0" }))) r.setRequestHeader(k, v);
  r.send();
  const total = /\\/(\\d+)$/.exec(r.getResponseHeader("Content-Range") ?? "");
  return total ? BigInt(total[1]) : length;
}
`;
const sizePatches = {
  "vfs-http-worker.js": [
    [".then((head) => {", ".then(async (head) => {"],
    ["size: BigInt((_a = head.headers.get('Content-Length')) !== null && _a !== void 0 ? _a : 0),",
     "size: await vbfFileSize(msg.url, head, options === null || options === void 0 ? void 0 : options.headers),"],
  ],
  "vfs-sync-http.js": [
    ["fh.size = BigInt((_a = xhr.getResponseHeader('Content-Length')) !== null && _a !== void 0 ? _a : 0);",
     "fh.size = vbfFileSizeSync(url, xhr, (_a = options === null || options === void 0 ? void 0 : options.headers) !== null && _a !== void 0 ? _a : VFSHTTP.defaultOptions.headers);"],
  ],
};
const trueFileSize = {
  name: "true-file-size",
  setup(build) {
    build.onLoad({ filter: /sqlite-wasm-http[\\/]dist[\\/](vfs-http-worker|vfs-sync-http)\.js$/ }, (args) => {
      let code = fs.readFileSync(args.path, "utf8");
      for (const [from, to] of sizePatches[path.basename(args.path)]) {
        if (code.split(from).length !== 2) throw new Error(`size patch does not apply to ${args.path}: ${from}`);
        code = code.replace(from, to);
      }
      return { contents: sizeHelpers + code, loader: "js" };
    });
  },
};
const shared = { bundle: true, platform: "browser", outdir: out, logLevel: "warning", minify: true };
await esbuild.build({ ...shared, format: "esm", entryPoints: ["members.js"] });
// The library starts classic workers: IIFE bundles, with import.meta.url = the worker address.
await esbuild.build({ ...shared, format: "iife", define: { "import.meta.url": "self.location.href" },
  plugins: [trueFileSize],
  entryPoints: ["node_modules/sqlite-wasm-http/dist/sqlite-worker.js",
                "node_modules/sqlite-wasm-http/dist/vfs-http-worker.js"] });
fs.copyFileSync("node_modules/sqlite-wasm-http/deps/dist/sqlite3.wasm", `${out}/sqlite3.wasm`);
// KaTeX (math in $...$): the distribution files, unchanged.
fs.mkdirSync(`${out}/katex/contrib`, { recursive: true });
for (const f of ["katex.min.css", "katex.min.js", "contrib/auto-render.min.js"]) {
  fs.copyFileSync(`node_modules/katex/dist/${f}`, `${out}/katex/${f}`);
}
fs.cpSync("node_modules/katex/dist/fonts", `${out}/katex/fonts`, { recursive: true });
console.log("built", fs.readdirSync(out).join(" "));
