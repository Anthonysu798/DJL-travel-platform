import { describe, expect, it } from "vitest";
import { NextRequest } from "next/server";
import { proxy } from "./proxy";

const forwarded = (response: Response, name: string) => response.headers.get(`x-middleware-request-${name}`);

describe("language URLs (proxy)", () => {
  it("applies ?lang= to the render and saves it as the language cookie", () => {
    const response = proxy(new NextRequest("https://travel.example.test/hotels?lang=fr"));
    expect(forwarded(response, "x-djl-locale")).toBe("fr");
    expect(response.cookies.get("djl_language")).toMatchObject({ value: "fr", path: "/", secure: true, sameSite: "lax" });
  });

  it("ignores unknown languages and drops a locale header sent by the client", () => {
    const request = new NextRequest("http://localhost:3000/hotels?lang=de", { headers: { "x-djl-locale": "es" } });
    const response = proxy(request);
    expect(forwarded(response, "x-djl-locale")).toBeNull();
    expect(response.cookies.get("djl_language")).toBeUndefined();
  });

  it("leaves the cookie alone when it already matches", () => {
    const request = new NextRequest("http://localhost:3000/?lang=es", { headers: { cookie: "djl_language=es" } });
    expect(proxy(request).cookies.get("djl_language")).toBeUndefined();
  });
});
