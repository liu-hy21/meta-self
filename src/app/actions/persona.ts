"use server";

import { getAppUser } from "@/lib/user";
import { savePersonaNotesForUser, chatPersonaForUser, evaluatePersonaForUser } from "@/lib/relation/persona-workspace";

export async function savePersonaNotes(id: string, notes: string) {
  return savePersonaNotesForUser((await getAppUser()).id, id, notes);
}

export async function chatPersona(id: string, history: { role: "user" | "assistant"; content: string }[]) {
  return chatPersonaForUser((await getAppUser()).id, id, history);
}

export async function evaluatePersona(id: string, index: number) {
  return evaluatePersonaForUser((await getAppUser()).id, id, index);
}
