import { isOAuthToken } from "./oauth.ts";

const jwt = (claims: object) =>
  "Bearer x." + btoa(JSON.stringify(claims)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "") + ".y";

Deno.test("only tokens with client_id are OAuth tokens", () => {
  if (!isOAuthToken(jwt({ sub: "u", client_id: "c" }))) throw new Error("missed");
  if (isOAuthToken(jwt({ sub: "u" }))) throw new Error("app session flagged");
  if (isOAuthToken(null) || isOAuthToken("Bearer junk")) throw new Error("junk flagged");
});
