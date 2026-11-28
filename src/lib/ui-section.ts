export type UiSection = "family" | "play" | "personal";

const within = (pathname: string, prefix: string) => pathname === prefix || pathname.startsWith(`${prefix}/`);

export function resolveUiSection(pathname: string): UiSection | null {
  if (within(pathname, "/library/family")) return "family";
  if (["/finance", "/play", "/library/video", "/english"].some((prefix) => within(pathname, prefix))) return "play";
  if (["/body", "/mind", "/work", "/relation"].some((prefix) => within(pathname, prefix))) return "personal";
  return null;
}
