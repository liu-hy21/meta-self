"use client";

/* eslint-disable @next/next/no-img-element -- Private local images are served by the person-scoped API. */
import { useEffect, useRef, useState } from "react";
import "./relation-photo-wall.css";
import { PhotoKeepsakeOrnament } from "./photo-keepsake-ornament";

type Photo = { id: string; caption: string };
const source = (photo: Photo) => `/api/relation/photo/${photo.id}`;

function Heart() {
  return <svg viewBox="0 0 48 48" fill="none" aria-hidden="true"><path d="M24 39S7 28 7 16a9 9 0 0 1 17-4 9 9 0 0 1 17 4c0 12-17 23-17 23Z" stroke="currentColor" strokeWidth="1.3" /></svg>;
}

export function RelationPhotoWall({ personId, personName, initialPhotos }: { personId: string; personName: string; initialPhotos: Photo[] }) {
  const [photos, setPhotos] = useState(initialPhotos);
  const [composing, setComposing] = useState(false);
  const [files, setFiles] = useState<File[]>([]);
  const [caption, setCaption] = useState("");
  const [progress, setProgress] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [selected, setSelected] = useState<string | null>(null);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const dialog = useRef<HTMLDialogElement>(null);
  const fileInput = useRef<HTMLInputElement>(null);
  const lastFocus = useRef<HTMLElement | null>(null);
  const activeIndex = photos.findIndex((photo) => photo.id === selected);
  const active = photos[activeIndex];

  useEffect(() => {
    if (selected && !dialog.current?.open) dialog.current?.showModal();
    if (!selected && dialog.current?.open) dialog.current?.close();
  }, [selected]);

  function open(photo: Photo) {
    lastFocus.current = document.activeElement as HTMLElement;
    setConfirmDelete(false);
    setError("");
    setSelected(photo.id);
  }
  function close() {
    if (busy) return;
    setSelected(null);
    setConfirmDelete(false);
    lastFocus.current?.focus();
  }
  function move(step: number) {
    if (busy) return;
    setSelected(photos[(activeIndex + step + photos.length) % photos.length].id);
    setConfirmDelete(false);
  }
  async function upload() {
    if (!files.length || busy) return;
    setBusy(true);
    setError("");
    const failed: File[] = [];
    for (const [index, file] of files.entries()) {
      setProgress(`正在保存 ${index + 1} / ${files.length}`);
      try {
        if (file.size > 20 * 1024 * 1024) throw new Error(`${file.name} 超过 20MB`);
        const form = new FormData();
        form.set("file", file);
        form.set("caption", caption);
        const response = await fetch(`/api/relation/photos/${personId}`, { method: "POST", body: form });
        const result = await response.json();
        if (!response.ok) throw new Error(result.error || "上传失败");
        setPhotos((current) => [result.photo, ...current]);
      } catch (failure) {
        failed.push(file);
        setError(failure instanceof Error ? failure.message : "上传失败，请重试");
      }
    }
    setFiles(failed);
    setBusy(false);
    setProgress(failed.length ? `${failed.length} 张未保存，可重试` : `已保存 ${files.length} 张照片`);
    if (!failed.length) {
      setComposing(false);
      setCaption("");
      if (fileInput.current) fileInput.current.value = "";
    }
  }
  async function remove() {
    if (!active || busy) return;
    setBusy(true);
    try {
      const response = await fetch(source(active), { method: "DELETE" });
      if (!response.ok) throw new Error("删除失败，请重试");
      setPhotos((current) => current.filter((photo) => photo.id !== active.id));
      setSelected(null);
      setConfirmDelete(false);
      setProgress("照片已删除");
    } catch (failure) {
      setError(failure instanceof Error ? failure.message : "删除失败");
    } finally { setBusy(false); }
  }

  return <section className={"relation-photo-album"} aria-label={`${personName}的照片墙`}>
    <PhotoKeepsakeOrnament className="relation-photo-albumFloral" />
    <PhotoKeepsakeOrnament variant="moon" className="relation-photo-albumMoon" />
    <header className={"relation-photo-header"}>
      <div className={"relation-photo-identity"}><span className={"relation-photo-heart"}><Heart /></span><div><h1>与{personName}的光影</h1><span>{photos.length ? `${photos.length} 张珍藏` : "照片墙"}</span></div></div>
      <button className={"relation-photo-primary"} disabled={busy} onClick={() => setComposing(!composing)} aria-expanded={composing}>{composing ? "收起" : "＋ 上传照片"}</button>
    </header>

    {composing && <form className={"relation-photo-upload"} onSubmit={(event) => { event.preventDefault(); void upload(); }}>
      <label className={"relation-photo-fileLabel"}>选择照片<input ref={fileInput} type="file" multiple accept="image/jpeg,image/png,image/webp,image/gif" disabled={busy} onChange={(event) => { setFiles(Array.from(event.target.files ?? [])); setError(""); }} /></label>
      <label className={"relation-photo-captionField"}>留下这一刻<input autoFocus value={caption} maxLength={160} placeholder="写一句想记住的话（选填）" disabled={busy} onChange={(event) => setCaption(event.target.value)} /></label>
      <div className={"relation-photo-uploadFooter"}><span>{files.length ? `已选 ${files.length} 张 · ` : ""}JPG / PNG / WebP / GIF · 每张 20MB 以内</span><button className={"relation-photo-primary"} disabled={busy || !files.length}>{busy ? "保存中…" : "保存照片"}</button></div>
    </form>}
    <div role="status" aria-live="polite" className={"relation-photo-status"}>{progress}</div>
    {error && !selected && <p role="alert" className={"relation-photo-error"}>{error}</p>}

    {photos.length ? <>
      <div className="relation-photo-dedication"><span>把心动，留在此刻。</span><i aria-hidden="true" /><span>我 · {personName}</span></div>
      <div className="relation-photo-wall">{photos.map((photo, index) => (
        <button className="relation-photo-print" key={photo.id} onClick={() => open(photo)} style={{ animationDelay: `${Math.min(index, 8) * 35}ms` }} aria-label={`放大照片 ${index + 1}${photo.caption ? `：${photo.caption}` : ""}`}>
          <img src={source(photo)} alt={photo.caption || `与${personName}的照片 ${index + 1}`} loading={index < 12 ? "eager" : "lazy"} />
          {photo.caption && <span className="relation-photo-printCaption">{photo.caption}</span>}
          {index % 8 === 0 ? <PhotoKeepsakeOrnament className="relation-photo-cornerFlower" /> : index % 8 === 4 ? <PhotoKeepsakeOrnament variant="moon" className="relation-photo-cornerMoon" /> : null}
          {index % 8 === 2 && <PhotoKeepsakeOrnament variant="ice" className="relation-photo-cornerIce" />}
          {index % 8 === 6 && <PhotoKeepsakeOrnament variant="crown" className="relation-photo-cornerCrown" />}
        </button>
      ))}</div>
    </> : <div className={"relation-photo-empty"}>
      <div className={"relation-photo-emptyArtwork"} aria-hidden="true"><div className={"relation-photo-paperBack"} /><div className={"relation-photo-paperFront"}><div className={"relation-photo-paperWindow"}><Heart /></div><span>我 · {personName}</span></div></div>
      <div className={"relation-photo-emptyText"}><span className={"relation-photo-fineLine"} /><h2>把心动，<br />留在此刻。</h2><button className={"relation-photo-textButton"} onClick={() => setComposing(true)}>放入第一张照片 <span aria-hidden="true">↗</span></button></div>
    </div>}

    <dialog ref={dialog} className={"relation-photo-lightbox"} aria-label="照片预览" onCancel={(event) => { event.preventDefault(); close(); }} onClose={() => { setSelected(null); lastFocus.current?.focus(); }} onKeyDown={(event) => { if (event.key === "ArrowLeft") move(-1); if (event.key === "ArrowRight") move(1); }}>
      {active && <><div className={"relation-photo-viewerToolbar"}><span>{activeIndex + 1} / {photos.length}</span><button autoFocus onClick={close} disabled={busy} aria-label="关闭照片预览">×</button></div><div className={"relation-photo-viewerImage"}><button onClick={() => move(-1)} disabled={photos.length < 2 || busy} aria-label="上一张照片">‹</button><img src={source(active)} alt={active.caption || "珍藏照片"} /><button onClick={() => move(1)} disabled={photos.length < 2 || busy} aria-label="下一张照片">›</button></div><footer className={"relation-photo-viewerFooter"}><p>{active.caption}</p>{confirmDelete ? <div><span>确定删除这张照片？</span><button disabled={busy} onClick={() => void remove()}>确认删除</button><button disabled={busy} onClick={() => setConfirmDelete(false)}>取消</button></div> : <button onClick={() => setConfirmDelete(true)} disabled={busy}>删除照片</button>}</footer>{error && <p role="alert" className={"relation-photo-error"}>{error}</p>}</>}
    </dialog>
  </section>;
}
