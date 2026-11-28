"use client";

import { useEffect, useRef, useState, type FormEvent } from "react";
import type { PlayRhythmEntry } from "@prisma/client";
import { savePlayRhythmEntry } from "@/app/actions/play-rhythm";
import { PLAY_RHYTHM_CATEGORIES, isPlayRhythmCategory, playRhythmCategoryLabel, type PlayRhythmCategory } from "@/lib/play-rhythm";

type Editor = { category: PlayRhythmCategory; entry?: PlayRhythmEntry };

export function PlayRhythmView({ entries, editingId, addingCategory }: {
  entries: PlayRhythmEntry[]; editingId?: string; addingCategory?: string; error?: string;
}) {
  const [editor, setEditor] = useState<Editor | null>(() => {
    const entry = entries.find(item => item.id === editingId);
    if (entry && isPlayRhythmCategory(entry.category)) return { category: entry.category, entry };
    return addingCategory && isPlayRhythmCategory(addingCategory) ? { category: addingCategory } : null;
  });
  const [savedCategory, setSavedCategory] = useState<string | null>(null);
  return (
    <div className="play-rhythm">
      <div className="play-rhythm-grid">
        {PLAY_RHYTHM_CATEGORIES.map(category => {
          const items = entries.filter(entry => entry.category === category.key);
          return (
            <section key={category.key} className="section-surface rhythm-card" aria-labelledby={"rhythm-" + category.key}>
              <header className="rhythm-card-header">
                <h2 id={"rhythm-" + category.key} className="section-module-title">{category.label}</h2>
                <div className="rhythm-card-actions">
                  {savedCategory === category.key && <span role="status" className="rhythm-saved">已保存</span>}
                  <button type="button" className="rhythm-add" onClick={() => { setSavedCategory(null); setEditor({ category: category.key }); }} aria-label={"新增" + category.label + "内容"}><span aria-hidden>＋</span>新增</button>
                </div>
              </header>
              <div className="rhythm-card-body">
                {items.length ? items.map(entry => (
                  <RhythmEntry key={entry.id} entry={entry} onEdit={() => { setSavedCategory(null); setEditor({ category: category.key, entry }); }} />
                )) : <p className="rhythm-empty">暂无内容</p>}
              </div>
            </section>
          );
        })}
      </div>
      {editor && <RhythmEditor key={editor.entry?.id ?? editor.category} editor={editor} onClose={() => setEditor(null)} onSaved={() => { setSavedCategory(editor.category); setEditor(null); }} />}
    </div>
  );
}

function RhythmEntry({ entry, onEdit }: { entry: PlayRhythmEntry; onEdit: () => void }) {
  const [expanded, setExpanded] = useState(false);
  const [overflows, setOverflows] = useState(false);
  const contentRef = useRef<HTMLParagraphElement>(null);
  useEffect(() => {
    const element = contentRef.current;
    if (!element || expanded) return;
    const measure = () => setOverflows(element.scrollHeight > element.clientHeight + 1);
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(element);
    return () => observer.disconnect();
  }, [entry.content, expanded]);
  return (
    <article className="rhythm-entry">
      <div className="rhythm-entry-heading">
        <h3>{entry.title}</h3>
        <button type="button" className="rhythm-icon-button" onClick={onEdit} aria-label={"编辑" + entry.title} title="编辑">
          <svg aria-hidden viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round"><path d="m13.8 3.2 3 3M4 16l1-3.8 8.8-9a2.1 2.1 0 0 1 3 3L8 14.9 4 16Z" /></svg>
        </button>
      </div>
      <p ref={contentRef} id={"rhythm-content-" + entry.id} className={"rhythm-entry-content " + (expanded ? "is-expanded" : "")}>{entry.content}</p>
      {(overflows || expanded) && <button type="button" className="rhythm-expand" aria-expanded={expanded} aria-controls={"rhythm-content-" + entry.id} onClick={() => setExpanded(!expanded)}>{expanded ? "收起" : "展开全文"}<span aria-hidden>{expanded ? "⌃" : "⌄"}</span></button>}
    </article>
  );
}

function RhythmEditor({ editor, onClose, onSaved }: { editor: Editor; onClose: () => void; onSaved: () => void }) {
  const dialogRef = useRef<HTMLDialogElement>(null);
  const savingRef = useRef(false);
  const [title, setTitle] = useState(editor.entry?.title ?? "");
  const [content, setContent] = useState(editor.entry?.content ?? "");
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(false);
  const [confirmClose, setConfirmClose] = useState(false);
  useEffect(() => {
    const dialog = dialogRef.current;
    const trigger = document.activeElement as HTMLElement | null;
    const scroll = document.querySelector<HTMLElement>("[data-main-scroll]");
    const top = scroll?.scrollTop ?? 0;
    const overflow = scroll?.style.overflowY ?? "";
    dialog?.showModal();
    if (scroll) scroll.style.overflowY = "hidden";
    return () => {
      dialog?.close();
      if (scroll) { scroll.style.overflowY = overflow; scroll.scrollTop = top; }
      trigger?.focus({ preventScroll: true });
    };
  }, []);
  function close() {
    if (savingRef.current) return;
    if (title !== (editor.entry?.title ?? "") || content !== (editor.entry?.content ?? "")) setConfirmClose(true);
    else onClose();
  }
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (savingRef.current) return;
    savingRef.current = true;
    setSaving(true); setError(""); setConfirmClose(false);
    const data = new FormData(event.currentTarget);
    try {
      const result = await savePlayRhythmEntry(data);
      if (result.ok) onSaved();
      else setError(result.error ?? "保存失败，请重试");
    } catch { setError("连接中断，内容已保留，请重试"); }
    finally { savingRef.current = false; setSaving(false); }
  }
  return (
    <dialog ref={dialogRef} className="rhythm-editor" aria-labelledby="rhythm-editor-title" onCancel={event => { event.preventDefault(); close(); }}>
      <form onSubmit={submit} aria-busy={saving}>
        <header className="rhythm-editor-header">
          <h2 id="rhythm-editor-title">{editor.entry ? "编辑" : "新增"} · {playRhythmCategoryLabel(editor.category)}</h2>
          <button type="button" className="rhythm-icon-button" onClick={close} disabled={saving} aria-label="关闭编辑窗">×</button>
        </header>
        <input type="hidden" name="category" value={editor.category} />
        {editor.entry && <input type="hidden" name="id" value={editor.entry.id} />}
        <div className="rhythm-editor-fields">
          <label htmlFor="rhythm-title">标题</label>
          <input id="rhythm-title" className="section-field" name="title" value={title} onChange={event => setTitle(event.target.value)} maxLength={160} required readOnly={saving} autoFocus />
          <label htmlFor="rhythm-body">正文</label>
          <textarea id="rhythm-body" className="section-field" name="content" value={content} onChange={event => setContent(event.target.value)} required readOnly={saving} />
        </div>
        <footer className="rhythm-editor-footer">
          <div className="rhythm-editor-feedback" aria-live="polite">{error && <p role="alert">{error}</p>}{confirmClose && <span>放弃未保存的修改？</span>}</div>
          {confirmClose ? <><button type="button" className="section-button" onClick={() => setConfirmClose(false)}>继续编辑</button><button type="button" className="section-button" onClick={onClose}>放弃修改</button></> : <><button type="button" className="section-button" onClick={close} disabled={saving}>取消</button><button type="submit" className="section-button section-button--primary" disabled={saving}>{saving ? "保存中…" : "保存"}</button></>}
        </footer>
      </form>
    </dialog>
  );
}
