// ---
// id: react-api-client-test
// kind: test_pattern
// framework: [react, vitest, fetch]
// title: Testing a fetch API client by stubbing global fetch, with it.each over error responses
// when_to_use: Unit testing an API client without a server or MSW. vi.stubGlobal("fetch", vi.fn()) returns a Response or rejects, restore with vi.unstubAllGlobals, check the request path and body, and use it.each to cover several status codes and body shapes (fixed text, HTML, too long, network failure).
// deps: {vitest: ">=3"}
// ---
import { afterEach, describe, expect, it, vi } from "vitest";

import { ApiError, getQueue, isSlotTaken, queuePost } from "./react-api-client-fixed-errors";

afterEach(() => vi.unstubAllGlobals());

function stub(res: Response | Error) {
  const fn = res instanceof Error ? vi.fn().mockRejectedValue(res) : vi.fn().mockResolvedValue(res);
  vi.stubGlobal("fetch", fn);
  return fn;
}

describe("api client", () => {
  it("returns the parsed queue and calls the right path", async () => {
    const fn = stub(new Response(JSON.stringify([{ id: "a", title: "Reel", slot_at: 1 }])));
    expect(await getQueue()).toEqual([{ id: "a", title: "Reel", slot_at: 1 }]);
    expect(fn.mock.calls[0]?.[0]).toBe("/api/queue");
  });

  it("sends a JSON body with the right method", async () => {
    const fn = stub(new Response(null, { status: 201 }));
    await queuePost({ title: "Reel", slot_at: 5 });
    const init = fn.mock.calls[0]?.[1] as RequestInit;
    expect(init.method).toBe("POST");
    expect(JSON.parse(init.body as string)).toEqual({ title: "Reel", slot_at: 5 });
  });

  it.each([
    ["fixed server text is shown", new Response("storage error", { status: 500 }), "storage error"],
    ["an HTML body gets the generic line", new Response("<html>oops</html>", { status: 502 }), "Something went wrong (error 502). Please try again."],
    ["a too-long body gets the generic line", new Response("x".repeat(500), { status: 500 }), "Something went wrong (error 500). Please try again."],
  ])("%s", async (_name, res, message) => {
    stub(res);
    await expect(getQueue()).rejects.toMatchObject({ message, status: res.status });
  });

  it("turns a network failure into a safe message with no status", async () => {
    stub(new TypeError("fetch failed for https://secret.example/?token=abc"));
    const err = await getQueue().catch((e: unknown) => e);
    expect(err).toBeInstanceOf(ApiError);
    expect((err as ApiError).message).not.toContain("secret");
    expect((err as ApiError).status).toBeUndefined();
  });

  it("recognises the slot-taken 409 only", async () => {
    stub(new Response("that slot is already taken", { status: 409 }));
    expect(isSlotTaken(await queuePost({ title: "x", slot_at: 1 }).catch((e: unknown) => e))).toBe(true);
    stub(new Response("that video is already queued", { status: 409 }));
    expect(isSlotTaken(await queuePost({ title: "x", slot_at: 1 }).catch((e: unknown) => e))).toBe(false);
  });
});
