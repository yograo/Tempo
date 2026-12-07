import { build } from "esbuild-wasm";
import { writeFile, cp } from "node:fs/promises";

for (const [entry, folder] of [["handler", "lambda"], ["admin-handler", "admin-lambda"], ["site-handler", "site-lambda"], ["challenge-handler", "challenges-lambda"], ["challenge-admin-handler", "challenge-admin-lambda"], ["challenge-event-handler", "challenge-event-lambda"], ["challenge-report-handler", "challenge-report-lambda"]]) {
  await build({
    entryPoints: [`src/${entry}.ts`],
    outfile: `dist/${folder}/index.js`,
    bundle: true,
    platform: "node",
    target: "node24",
    format: "cjs",
    minify: true,
    sourcemap: false,
    logLevel: "warning",
  });
  await writeFile(`dist/${folder}/package.json`, JSON.stringify({ type: "commonjs" }));
}
await cp("dashboard", "dist/site-lambda", { recursive: true });

await build({ entryPoints: ["src/challenge-model.ts"], outfile: "dist/site-lambda/challenge-model.js", bundle: true,
  platform: "browser", target: "es2022", format: "esm", logLevel: "warning" });
