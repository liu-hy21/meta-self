import { redirect } from "next/navigation";
import { signIn } from "@/app/actions/session";
import { SaveButton } from "@/components/body/save-button";
import { fieldClass, labelClass, submitClass } from "@/components/ui/form-shell";
import { getWebUser } from "@/lib/user";

export default async function LoginPage({ searchParams }: {
  searchParams: Promise<{ error?: string }>;
}) {
  if (await getWebUser()) redirect("/");
  const { error } = await searchParams;

  return (
    <main className="grid h-full min-h-0 place-items-center overflow-y-auto p-5">
      <section className="pixel-box w-full max-w-sm p-6" aria-labelledby="login-title">
        <h1 id="login-title" className="text-xl font-semibold">登录 MetaSelf</h1>
        <form action={signIn} className="mt-6 space-y-4">
          <label className={labelClass()}>
            邮箱
            <input className={fieldClass()} type="email" name="email" autoComplete="username" maxLength={191} required />
          </label>
          <label className={labelClass()}>
            密码
            <input className={fieldClass()} type="password" name="password" autoComplete="current-password" maxLength={72} required />
          </label>
          {error === "credentials" && <p role="alert" className="text-sm text-[var(--color-destructive)]">邮箱或密码不正确。</p>}
          <SaveButton label="登录" className={`${submitClass()} min-h-11 w-full`} />
        </form>
      </section>
    </main>
  );
}
