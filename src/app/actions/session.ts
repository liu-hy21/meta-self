"use server";

import { redirect } from "next/navigation";
import { loginInput, verifyAccountPassword } from "@/lib/account-credentials";
import { getWebUser } from "@/lib/user";
import { endWebSession, startWebSession } from "@/lib/web-session";

export async function signIn(formData: FormData) {
  if (await getWebUser()) redirect("/");

  const input = loginInput.safeParse({
    email: formData.get("email"),
    password: formData.get("password"),
  });
  const userId = input.success ? await verifyAccountPassword(input.data) : null;
  if (!userId) redirect("/login?error=credentials");

  await startWebSession(userId);
  redirect("/");
}

export async function signOut() {
  await endWebSession();
  redirect("/login");
}
