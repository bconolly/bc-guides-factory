// ---
// id: react-queue-screen-test
// kind: test_pattern
// framework: [react, vitest, testing-library]
// title: Testing a screen's loading, empty, error and list states by stubbing global fetch
// when_to_use: Component tests for a screen that fetches on mount. vi.stubGlobal("fetch") with a Response, render, then findBy* / findAllByRole for async results, getByText for the loading state, the error via role alert, and the request path asserted on the mock. No MSW, no query client wrapper.
// deps: {vitest: ">=3", "@testing-library/react": "16"}
// ---
import { render, screen, within } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";

import { Queue } from "./react-queue-screen-fetch-stub";

afterEach(() => vi.unstubAllGlobals());

function stub(res: Response) {
  const fn = vi.fn().mockResolvedValue(res);
  vi.stubGlobal("fetch", fn);
  return fn;
}

describe("Queue", () => {
  it("lists the posts", async () => {
    const fn = stub(new Response(JSON.stringify([{ id: "a", title: "Sunday reel", slot_at: 1 }, { id: "b", title: "Other", slot_at: 2 }])));
    render(<Queue />);
    const items = await screen.findAllByRole("listitem");
    expect(items).toHaveLength(2);
    expect(within(items[0]!).getByText("Sunday reel")).toBeInTheDocument();
    expect(fn.mock.calls[0]?.[0]).toBe("/api/queue");
  });

  it("says so when nothing is queued", async () => {
    stub(new Response("[]"));
    render(<Queue />);
    expect(await screen.findByText("Nothing queued yet.")).toBeInTheDocument();
  });

  it("shows the server's message when loading fails", async () => {
    stub(new Response("storage error", { status: 500 }));
    render(<Queue />);
    expect(await screen.findByRole("alert")).toHaveTextContent("storage error");
  });

  it("shows a loading state first", () => {
    vi.stubGlobal("fetch", vi.fn().mockReturnValue(new Promise(() => {})));
    render(<Queue />);
    expect(screen.getByText("Loading…")).toBeInTheDocument();
  });
});
