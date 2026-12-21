// What Yamagi Quake II's libraries import from the program, for components/ossys-games/ports/yquake2/build.sh (OSSys's own,
// BSD-3-Clause; a tool of the build, nothing of it in the program).
//
//   node imports.ts <library.so> <pattern>          the functions it imports from "env" whose names match
//   node imports.ts --check <program> <library>...  fails, naming them, if a library imports a function from "env"
//                                                   that the program does not export (it could not be loaded)
import { readFileSync } from "node:fs";

const imported = (file: string) =>
  WebAssembly.Module.imports(new WebAssembly.Module(readFileSync(file))).filter((i) => i.module === "env" && i.kind === "function").map((i) => i.name);

const [first, ...rest] = process.argv.slice(2);
if (first === "--check") {
  const [program, ...libraries] = rest;
  if (!program || libraries.length === 0) throw new Error("usage: imports.ts --check <program> <library>...");
  const exported = new Set(WebAssembly.Module.exports(new WebAssembly.Module(readFileSync(program))).map((e) => e.name));
  // (A library's own functions it also imports, as clang does for those of default visibility, are its own.)
  const missing = libraries.flatMap((l) => {
    const own = new Set(WebAssembly.Module.exports(new WebAssembly.Module(readFileSync(l))).map((e) => e.name));
    return imported(l).filter((n) => !exported.has(n) && !own.has(n)).map((n) => `${l}: ${n}`);
  });
  if (missing.length) {
    console.error(`imports.ts: not exported by ${program}:\n  ${missing.join("\n  ")}`);
    process.exit(1);
  }
} else {
  if (!first || rest.length !== 1) throw new Error("usage: imports.ts <library.so> <pattern>");
  const re = new RegExp(rest[0]!);
  console.log(imported(first).filter((n) => re.test(n)).join("\n"));
}
