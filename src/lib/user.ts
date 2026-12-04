import { cache } from "react";
import { redirect } from "next/navigation";
import { readWebSessionUser } from "@/lib/web-session";

export const getWebUser = cache(readWebSessionUser);

export async function getAppUser() {
  const user = await getWebUser();
  if (!user) redirect("/login");
  return user;
}

export async function getAppUserId() {
  return (await getAppUser()).id;
}
