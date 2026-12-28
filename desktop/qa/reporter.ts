import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import type { FullConfig, Reporter, Suite, TestCase, TestResult } from '@playwright/test/reporter';
import type { Table } from './fixtures';

const output = path.join(path.dirname(path.dirname(fileURLToPath(import.meta.url))), 'qa-report');

const escape = (text: string | number) =>
  String(text).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]!);
/** Without the terminal colors. */
const plain = (text: string) => text.replace(/\u001b\[\d+m/g, '');
const statuses = { passed: 'Passou', failed: 'Falhou', timedOut: 'Falhou (tempo esgotado)', skipped: 'Não executado', interrupted: 'Interrompido' };

/** Writes qa-report/index.html, with the screenshots inside it, and qa-report/prints/. */
export default class QaReporter implements Reporter {
  private readonly results = new Map<TestCase, TestResult>();
  private suite: Suite | undefined;

  onBegin(_config: FullConfig, suite: Suite): void {
    this.suite = suite;
  }

  onTestEnd(test: TestCase, result: TestResult): void {
    this.results.set(test, result);
  }

  onEnd(): void {
    if (this.results.size === 0) return;
    rmSync(output, { recursive: true, force: true });
    mkdirSync(path.join(output, 'prints'), { recursive: true });
    const groups = new Map<string, string[]>();
    const totals = { passed: 0, failed: 0, skipped: 0 };
    const failures: string[] = [];
    let shots = 0;

    for (const test of this.suite?.allTests() ?? []) {
      const result = this.results.get(test);
      if (!result) continue;
      const kind = result.status === 'passed' || result.status === 'skipped' ? result.status : 'failed';
      totals[kind]++;
      const id = `t${test.id}`;
      if (kind === 'failed') failures.push(`<li><a href="#${id}">${escape(test.title)}</a></li>`);

      let body = '';
      for (const { message } of result.errors) body += `<pre>${escape(plain(message ?? '').slice(0, 1500))}</pre>`;
      for (const { type, description } of result.annotations) {
        if (type === 'skip' || type === 'note') body += `<p class="note">${escape(description ?? '')}</p>`;
      }
      for (const { contentType, body: content } of result.attachments) {
        if (contentType === 'application/json' && content) body += renderTable(JSON.parse(content.toString()) as Table);
      }
      const images = result.attachments.filter(({ contentType, body: content }) => contentType === 'image/png' && content);
      if (images.length > 0) {
        body += '<div class="shots">';
        for (const { name, body: content } of images) {
          const number = String(++shots).padStart(2, '0');
          const slug = name.normalize('NFD').replace(/\p{M}/gu, '').replace(/[^a-zA-Z0-9]+/g, '-').replace(/^-|-$/g, '').toLowerCase().slice(0, 60);
          writeFileSync(path.join(output, 'prints', `${number}-${slug}.png`), content!);
          const source = `data:image/png;base64,${content!.toString('base64')}`;
          body += `<figure><a href="#p${number}"><img id="p${number}" src="${source}" alt="${escape(name)}"></a><figcaption>${number}. ${escape(name)}</figcaption></figure>`;
        }
        body += '</div>';
      }
      const group = test.parent.title;
      const seconds = (result.duration / 1000).toLocaleString('pt-BR', { maximumFractionDigits: 1 });
      groups.set(group, [
        ...(groups.get(group) ?? []),
        `<section id="${id}" class="${kind}"><h3>${escape(test.title)}</h3><p class="meta"><b>${statuses[result.status]}</b> · ${seconds} s</p>${body}</section>`,
      ]);
    }

    const when = new Date().toLocaleString('pt-BR', { dateStyle: 'long', timeStyle: 'short' });
    writeFileSync(
      path.join(output, 'index.html'),
      `<!DOCTYPE html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Relatório de testes do Cadastro Local</title><style>${css}</style></head><body><main>
<h1>Relatório de testes do Cadastro Local</h1>
<p class="meta">${when} · ${escape(`${os.type()} ${os.arch()}, ${os.cpus().length} núcleos`)} · ${shots} prints</p>
<p class="summary"><b>${totals.passed}</b> passaram · <b class="bad">${totals.failed}</b> falharam · <b>${totals.skipped}</b> não executados</p>
${failures.length > 0 ? `<h2>O que falhou</h2><ul>${failures.join('')}</ul>` : ''}
${[...groups].map(([title, sections]) => `<h2>${escape(title)}</h2>${sections.join('')}`).join('')}
</main></body></html>`,
    );
    console.log(`\n  Relatório: ${path.join(output, 'index.html')}\n`);
  }
}

function renderTable({ title, columns, rows }: Table): string {
  const cells = (tag: string, values: (string | number)[]) => values.map((value) => `<${tag}>${escape(value)}</${tag}>`).join('');
  return `<h4>${escape(title)}</h4><div class="scroll"><table><thead><tr>${cells('th', columns)}</tr></thead><tbody>${rows
    .map((row) => `<tr${row.at(-1) === 'ERRO' ? ' class="bad"' : ''}>${cells('td', row)}</tr>`)
    .join('')}</tbody></table></div>`;
}

const css = `
:root{color-scheme:light dark;--line:light-dark(#d5d9df,#363c45);--soft:light-dark(#5a6472,#a3adba);--bad:light-dark(#b3261e,#ff8a80);--good:light-dark(#1b7a43,#6fd397)}
body{font:16px/1.5 system-ui,sans-serif;margin:0;background:light-dark(#fff,#14171b)}
main{max-width:1000px;margin:auto;padding:32px 20px}
h1{font-size:28px;margin:0}h2{margin:40px 0 8px}h3{font-size:18px;margin:0}h4{margin:16px 0 4px}
.meta{color:var(--soft);margin:4px 0}.summary{font-size:20px}.bad{color:var(--bad)}
section{border-top:1px solid var(--line);padding:20px 0}
.passed .meta b{color:var(--good)}.failed .meta b{color:var(--bad)}
.note{margin:8px 0}pre{white-space:pre-wrap;overflow-wrap:anywhere;font-size:13px;border:1px solid var(--line);padding:12px}
.scroll{overflow-x:auto}table{border-collapse:collapse;font-size:14px;width:100%}
th,td{text-align:left;padding:6px 10px 6px 0;border-bottom:1px solid var(--line);overflow-wrap:anywhere;vertical-align:top}
.shots{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,420px),1fr));gap:16px;margin-top:16px}
figure{margin:0}img{width:100%;border:1px solid var(--line);display:block}figcaption{color:var(--soft);font-size:14px;padding-top:4px}
img:target{position:fixed;inset:0;margin:auto;width:auto;max-width:98vw;max-height:98vh;z-index:1}`;
