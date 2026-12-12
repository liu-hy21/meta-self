import { execFile } from "node:child_process";
import { copyFile, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

export interface ParseDocumentResult {
  markdown: string;
  parserEngine: string;
}

const DIRECT_MARKDOWN_EXTS = new Set(["md", "markdown", "mdx"]);
const PLAIN_TEXT_EXTS = new Set(["txt", "log", "json", "yaml", "yml", "xml", "csv", "ts", "tsx", "js", "py", "swift", "sql", "sh"]);

/**
 * Multi-tier 2026 SOTA document-to-Markdown & OCR pipeline:
 * 1. Direct passthrough for .md / .markdown
 * 2. IBM Docling (DS4SD/docling) — MIT, SOTA layout + table + OCR for PDF/PPTX/DOCX/XLSX/HTML/Images
 * 3. Microsoft MarkItDown (microsoft/markitdown) — MIT, fast Office/HTML/CSV/PDF converter
 * 4. OpenDataLab MinerU (opendatalab/MinerU) — SOTA CJK/academic PDF OCR
 * 5. Built-in zero-dependency Python stdlib Office XML (PPTX/XLSX/DOCX) + HTML/Text extractor
 */
export async function parseDocumentToMarkdown(
  sourceFile: string,
  originalName: string,
): Promise<ParseDocumentResult> {
  const ext = path.extname(originalName).replace(/^\./, "").toLowerCase();

  // 1. Already Markdown
  if (DIRECT_MARKDOWN_EXTS.has(ext)) {
    const text = await readFile(sourceFile, "utf8");
    return { markdown: text, parserEngine: "native-markdown" };
  }

  // Stage with original extension so external parsers detect format accurately
  const tempDir = await mkdtemp(path.join(os.tmpdir(), "metaself-parse-"));
  const safeBase = `input.${ext || "bin"}`;
  const stagedFile = path.join(tempDir, safeBase);

  try {
    await copyFile(sourceFile, stagedFile);

    const preferred = process.env.METASELF_PARSER_ENGINE?.trim().toLowerCase();
    const engines = preferred ? [preferred, "docling", "markitdown", "mineru", "builtin"] : ["docling", "markitdown", "mineru", "builtin"];
    const tried = new Set<string>();

    for (const engine of engines) {
      if (tried.has(engine)) continue;
      tried.add(engine);

      if (engine === "docling") {
        const md = await tryDocling(stagedFile, tempDir);
        if (md) return { markdown: md, parserEngine: "docling" };
      } else if (engine === "markitdown") {
        const md = await tryMarkItDown(stagedFile);
        if (md) return { markdown: md, parserEngine: "markitdown" };
      } else if (engine === "mineru" && ext === "pdf") {
        const md = await tryMinerU(stagedFile, tempDir);
        if (md) return { markdown: md, parserEngine: "mineru" };
      } else if (engine === "builtin") {
        const md = await runBuiltinFallback(stagedFile, originalName, ext);
        return { markdown: md, parserEngine: "builtin-extractor" };
      }
    }

    const fallback = await runBuiltinFallback(stagedFile, originalName, ext);
    return { markdown: fallback, parserEngine: "builtin-extractor" };
  } finally {
    await rm(tempDir, { recursive: true, force: true }).catch(() => undefined);
  }
}

async function tryDocling(stagedFile: string, tempDir: string): Promise<string | null> {
  const outDir = path.join(tempDir, "docling-out");
  try {
    await execFileAsync(
      "docling",
      [stagedFile, "--to", "md", "--output", outDir],
      { timeout: 180_000, maxBuffer: 25 * 1024 * 1024 },
    );
    const stem = path.basename(stagedFile, path.extname(stagedFile));
    const mdPath = path.join(outDir, `${stem}.md`);
    const content = await readFile(mdPath, "utf8");
    return content.trim() ? content : null;
  } catch {
    return null;
  }
}

async function tryMarkItDown(stagedFile: string): Promise<string | null> {
  try {
    const { stdout } = await execFileAsync(
      "markitdown",
      [stagedFile],
      { timeout: 120_000, maxBuffer: 25 * 1024 * 1024 },
    );
    return stdout.trim() ? stdout : null;
  } catch {
    return null;
  }
}

async function tryMinerU(stagedFile: string, tempDir: string): Promise<string | null> {
  const outDir = path.join(tempDir, "mineru-out");
  try {
    await execFileAsync(
      "mineru",
      ["-p", stagedFile, "-o", outDir],
      { timeout: 240_000, maxBuffer: 25 * 1024 * 1024 },
    );
    const stem = path.basename(stagedFile, path.extname(stagedFile));
    const candidates = [
      path.join(outDir, stem, "auto", `${stem}.md`),
      path.join(outDir, stem, `${stem}.md`),
      path.join(outDir, `${stem}.md`),
    ];
    for (const candidate of candidates) {
      const content = await readFile(candidate, "utf8").catch(() => null);
      if (content && content.trim()) return content;
    }
    return null;
  } catch {
    return null;
  }
}

async function runBuiltinFallback(stagedFile: string, originalName: string, ext: string): Promise<string> {
  if (PLAIN_TEXT_EXTS.has(ext)) {
    const raw = await readFile(stagedFile, "utf8");
    if (ext === "csv") {
      return csvToMarkdown(originalName, raw);
    }
    if (ext === "json" || ext === "yaml" || ext === "yml" || ext === "xml" || ext === "sql") {
      return `# ${originalName}\n\n\`\`\`${ext}\n${raw.trim()}\n\`\`\`\n`;
    }
    return `# ${originalName}\n\n${raw.trim()}\n`;
  }

  if (ext === "html" || ext === "htm") {
    const raw = await readFile(stagedFile, "utf8");
    const stripped = raw
      .replace(/<script[\s\S]*?<\/script>/gi, "")
      .replace(/<style[\s\S]*?<\/style>/gi, "")
      .replace(/<\/(p|div|h[1-6]|li|tr|br)>/gi, "\n")
      .replace(/<[^>]+>/g, " ")
      .replace(/[ \t]+/g, " ")
      .replace(/\n{3,}/g, "\n\n")
      .trim();
    return `# ${originalName}\n\n${stripped}\n`;
  }

  if (ext === "pptx" || ext === "xlsx" || ext === "docx") {
    const script = `
import sys, zipfile, xml.etree.ElementTree as ET, re

path, ext, title = sys.argv[1], sys.argv[2], sys.argv[3]
out = [f"# {title}", ""]

with zipfile.ZipFile(path, "r") as zf:
    names = zf.namelist()
    if ext == "pptx":
        slides = sorted(
            [n for n in names if re.match(r"^ppt/slides/slide\\d+\\.xml$", n)],
            key=lambda s: int(re.search(r"(\\d+)", s).group(1))
        )
        for idx, s in enumerate(slides, 1):
            root = ET.fromstring(zf.read(s))
            texts = [t.text.strip() for t in root.iter() if t.tag.endswith("}t") and t.text and t.text.strip()]
            out.append(f"## 第 {idx} 页")
            out.append("")
            out.append("\\n".join(texts) if texts else "_(本页无文本)_")
            out.append("")
    elif ext == "docx":
        if "word/document.xml" in names:
            root = ET.fromstring(zf.read("word/document.xml"))
            for p in root.iter():
                if p.tag.endswith("}p"):
                    line = "".join(t.text or "" for t in p.iter() if t.tag.endswith("}t")).strip()
                    if line:
                        out.append(line)
                        out.append("")
    elif ext == "xlsx":
        shared = []
        if "xl/sharedStrings.xml" in names:
            sroot = ET.fromstring(zf.read("xl/sharedStrings.xml"))
            for si in sroot.iter():
                if si.tag.endswith("}si"):
                    shared.append("".join(t.text or "" for t in si.iter() if t.tag.endswith("}t")))
        sheets = sorted([n for n in names if re.match(r"^xl/worksheets/sheet\\d+\\.xml$", n)])
        for idx, sh in enumerate(sheets, 1):
            out.append(f"## 工作表 {idx}")
            out.append("")
            root = ET.fromstring(zf.read(sh))
            rows = []
            for row in root.iter():
                if row.tag.endswith("}row"):
                    vals = []
                    for c in row:
                        if not c.tag.endswith("}c"):
                            continue
                        ctype = c.attrib.get("t")
                        v = next((ch.text for ch in c if ch.tag.endswith("}v")), None)
                        if ctype == "s" and v is not None and v.isdigit() and int(v) < len(shared):
                            vals.append(shared[int(v)].replace("|", "\\\\|").replace("\\n", " "))
                        elif ctype == "inlineStr":
                            vals.append("".join(t.text or "" for t in c.iter() if t.tag.endswith("}t")).replace("|", "\\\\|"))
                        else:
                            vals.append((v or "").replace("|", "\\\\|"))
                    if any(vals):
                        rows.append(vals)
            if rows:
                cols = max(len(r) for r in rows)
                norm = [r + [""] * (cols - len(r)) for r in rows]
                out.append("| " + " | ".join(norm[0]) + " |")
                out.append("| " + " | ".join(["---"] * cols) + " |")
                for r in norm[1:]:
                    out.append("| " + " | ".join(r) + " |")
                out.append("")

print("\\n".join(out).strip())
`;
    const scriptPath = path.join(path.dirname(stagedFile), "extract.py");
    await writeFile(scriptPath, script, "utf8");
    const { stdout } = await execFileAsync("python3", [scriptPath, stagedFile, ext, originalName], {
      timeout: 60_000,
      maxBuffer: 20 * 1024 * 1024,
    });
    if (stdout.trim()) return stdout.trim() + "\n";
  }

  throw new Error(
    `当前服务器未安装 Docling / MarkItDown / MinerU 解析器，暂不支持直接解析 .${ext || "unknown"} 文件。请安装 pip install docling markitdown 后重试。`,
  );
}

function csvToMarkdown(title: string, raw: string): string {
  const lines = raw.split(/\r?\n/).filter((l) => l.trim().length > 0);
  if (lines.length === 0) return `# ${title}\n`;
  const rows = lines.map((l) => l.split(",").map((cell) => cell.trim().replace(/\|/g, "\\|")));
  const cols = Math.max(...rows.map((r) => r.length));
  const norm = rows.map((r) => [...r, ...Array(Math.max(0, cols - r.length)).fill("")]);
  return [
    `# ${title}`,
    "",
    `| ${norm[0].join(" | ")} |`,
    `| ${Array(cols).fill("---").join(" | ")} |`,
    ...norm.slice(1).map((r) => `| ${r.join(" | ")} |`),
    "",
  ].join("\n");
}
