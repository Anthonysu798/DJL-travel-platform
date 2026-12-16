import { describe, expect, it } from "vitest";
import { NextRequest } from "next/server";
import { proxy } from "./proxy";

const forwarded = (response: Response, name: string) => response.headers.get(`x-middleware-request-${name}`);
const rewrite = (response: Response) => response.headers.get("x-middleware-rewrite");

describe("language URLs (proxy)", () => {
  it("serves a language folder from the bare route and saves the language cookie", () => {
    const response = proxy(new NextRequest("https://travel.example.test/fr/hotels?destination=Toronto"));
    expect(rewrite(response)).toBe("https://travel.example.test/hotels?destination=Toronto");
    expect(forwarded(response, "x-djl-locale")).toBe("fr");
    expect(response.cookies.get("djl_language")).toMatchObject({ value: "fr", path: "/", secure: true, sameSite: "lax" });
  });

  it("serves a language's home page and the Chinese folders", () => {
    expect(rewrite(proxy(new NextRequest("http://localhost:3000/es")))).toBe("http://localhost:3000/");
    const response = proxy(new NextRequest("http://localhost:3000/zh-hant/guides/total-price"));
    expect(rewrite(response)).toBe("http://localhost:3000/guides/total-price");
    expect(forwarded(response, "x-djl-locale")).toBe("zh-Hant");
  });

  it("redirects the query form and other spellings to the folder URL", () => {
    const query = proxy(new NextRequest("http://localhost:3000/hotels?lang=zh-Hans&destination=Paris"));
    expect(query.status).toBe(308);
    expect(query.headers.get("location")).toBe("http://localhost:3000/zh-hans/hotels?destination=Paris");
    expect(proxy(new NextRequest("http://localhost:3000/?lang=en")).headers.get("location")).toBe("http://localhost:3000/");
    expect(proxy(new NextRequest("http://localhost:3000/hotels?lang=de")).headers.get("location")).toBe("http://localhost:3000/hotels");
    expect(proxy(new NextRequest("http://localhost:3000/FR/support")).headers.get("location")).toBe("http://localhost:3000/fr/support");
  });

  it("leaves other paths alone, keeps the language on the rewritten pass and drops invalid values", () => {
    const rewritten = proxy(new NextRequest("http://localhost:3000/hotels", { headers: { "x-djl-locale": "es" } }));
    expect(rewrite(rewritten)).toBeNull();
    expect(forwarded(rewritten, "x-djl-locale")).toBe("es");
    expect(rewritten.cookies.get("djl_language")).toBeUndefined();
    const invalid = proxy(new NextRequest("http://localhost:3000/hotels", { headers: { "x-djl-locale": "<script>" } }));
    expect(forwarded(invalid, "x-djl-locale")).toBeNull();
    expect(rewrite(proxy(new NextRequest("http://localhost:3000/france-guide")))).toBeNull();
  });

  it("leaves the cookie alone when it already matches", () => {
    const request = new NextRequest("http://localhost:3000/es", { headers: { cookie: "djl_language=es" } });
    expect(proxy(request).cookies.get("djl_language")).toBeUndefined();
  });
});
