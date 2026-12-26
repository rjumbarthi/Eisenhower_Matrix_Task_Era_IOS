/** True for a token issued to a connected app. Decodes only; callers still verify the token. */
export function isOAuthToken(authorization: string | null): boolean {
  try {
    const part = (authorization ?? "").split(".")[1].replaceAll("-", "+").replaceAll("_", "/");
    return !!JSON.parse(atob(part)).client_id;
  } catch {
    return false;
  }
}
