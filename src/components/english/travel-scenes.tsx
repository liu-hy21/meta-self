"use client";

import { useState } from "react";

import { travelScenes } from "@/lib/english-travel";

export function TravelScenes() {
  const [sceneId, setSceneId] = useState(travelScenes[0].id);
  const scene = travelScenes.find((s) => s.id === sceneId) ?? travelScenes[0];
  const [topicId, setTopicId] = useState(scene.topics[0].id);
  const topic = scene.topics.find((t) => t.id === topicId) ?? scene.topics[0];

  function pickScene(id: string) {
    const next = travelScenes.find((s) => s.id === id);
    if (!next) return;
    setSceneId(id);
    setTopicId(next.topics[0].id);
  }

  return (
    <div className="grid gap-6 lg:grid-cols-[17rem_minmax(0,1fr)]">
      <nav aria-label="旅行场景" className="flex flex-col gap-3">
        {travelScenes.map((s) => {
          const active = s.id === scene.id;
          return (
            <button
              key={s.id}
              type="button"
              onClick={() => pickScene(s.id)}
              aria-pressed={active}
              className="section-inset-card section-scene-option text-left transition-colors"
            >
              <div className="flex items-start gap-3">
                <div className="min-w-0">
                  <p className="text-sm font-semibold">{s.title}</p>
                  <p className="mt-1 text-xs leading-5 text-[var(--muted)]">{s.subtitle}</p>
                </div>
              </div>
            </button>
          );
        })}
      </nav>

      <section className="section-card section-english-content min-w-0 overflow-hidden">
        <header className="section-english-header bg-[var(--ink)] text-[var(--panel)]">
          <h3 className="section-module-title">{scene.title}</h3>
          <p className="mt-0.5 text-xs opacity-80">{scene.subtitle}</p>
        </header>

        {scene.topics.length > 1 ? (
          <div role="group" aria-label="话题" className="section-english-tabs flex flex-wrap gap-3">
            {scene.topics.map((t) => {
              const active = t.id === topic.id;
              return (
                <button
                  key={t.id}
                  type="button"
                  aria-pressed={active}
                  onClick={() => setTopicId(t.id)}
                  className="section-button section-tab"
                >
                  {t.title}
                </button>
              );
            })}
          </div>
        ) : null}

        <div className="p-6">
          <h4 className="section-module-title mb-6 flex items-center gap-2">
            <span aria-hidden className="size-2 bg-[var(--gold-deep)]" />
            {topic.title}
          </h4>
          <ol className="space-y-3">
            {topic.phrases.map((p, i) => {
              const staff = p.role === "staff";
              return (
                <li key={i} className={`flex ${staff ? "justify-start" : "justify-end"}`}>
                  <div
                    className={`section-inset-card max-w-[34rem] ${staff ? "" : "section-english-self"}`}
                  >
                    <p className="mb-1 text-xs text-[var(--muted)]">
                      {staff ? "对方" : "我"}
                    </p>
                    <p className="text-[15px] font-medium leading-6">{p.en}</p>
                    <p className="mt-1 text-xs leading-5 text-[var(--muted)]">{p.zh}</p>
                  </div>
                </li>
              );
            })}
          </ol>
        </div>
      </section>
    </div>
  );
}
