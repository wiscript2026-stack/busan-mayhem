import { build } from "esbuild";
import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

process.chdir(fileURLToPath(new URL("..", import.meta.url)));
const read = path => readFileSync(path, "utf8");
const data = (path, mime = "font/woff2") =>
  "data:" + mime + ";base64," + readFileSync(path).toString("base64");

// Embed only the Korean font ranges used by the game. All resources must work on file://.
const kr = "node_modules/@fontsource-variable/noto-sans-kr";
const latin = "node_modules/@fontsource/barlow-condensed";
const bundle = (await build({
  entryPoints: ["src/main.js"], bundle: true, write: false, minify: true,
  charset: "utf8", format: "iife", target: "es2020", legalComments: "inline"
})).outputFiles[0].text;
const html = read("src/index.html");
const glyphs = new Set(Array.from(html + bundle, ch => ch.codePointAt(0)));
const fonts = read(kr + "/wght.css").match(/@font-face\s*{[^}]+}/g).filter(rule => {
  return rule.match(/U\+[\da-f-]+/gi).some(token => {
    const [a, b = a] = token.slice(2).split("-").map(hex => parseInt(hex, 16));
    if (b < 0x3000) return false;
    for (const code of glyphs) if (a <= code && code <= b) return true;
    return false;
  });
}).join("\n").replace(/url\(\.\/files\/([^)]+)\)/g, (_, file) => "url(" + data(kr + "/files/" + file) + ")");
const css = (read("src/style.css")+read("src/play.css")).replace(/BARLOW-(\d+)/g, (_, weight) =>
  data(latin + "/files/barlow-condensed-latin-" + weight + "-normal.woff2"))
  .replace("COVER_ART", data("assets/gwangalli.png", "image/png"));
const credits = ["node_modules/three", latin, kr].map(dir => dir.split("/").pop() + "\n" + read(dir + "/LICENSE")).join("\n\n");
const output = html
  .replace("<!-- STYLE -->", () => "<style>" + fonts + css + "</style>")
  .replace("<!-- GAME -->", () => "<script>" + bundle.replace(/<\/script/gi, "<\\/script") + "</script>")
  .replace("<!-- LICENSES -->", () => "<!--\n" + credits.replaceAll("--", "—") + "\n-->");
writeFileSync("index.html", output);
console.log("Built standalone index.html (" + (Buffer.byteLength(output)/1048576).toFixed(2) + " MiB)");
