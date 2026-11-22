// ---
// id: react-query-test-wrapper
// kind: test_pattern
// framework: [react, tanstack-query, vitest, testing-library]
// title: Testing TanStack Query components with a fresh QueryClient wrapper and mocked fetchers
// when_to_use: Testing React components or hooks that use useQuery/useMutation - create a new QueryClient per test with retries off, wrap render in QueryClientProvider, mock the fetch layer with vi.fn, and await findBy* for loading, success and error states.
// deps: {vitest: ">=3", "@testing-library/react": "16", "@tanstack/react-query": "5"}
// ---
import * as React from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import { TodoBrowser, type TodoApi } from "./react-query-list-detail";

/** New client per test: no shared cache, no retries (so errors surface at once). */
export function renderWithClient(ui: React.ReactElement) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false, gcTime: Infinity } } });
  return { client, ...render(<QueryClientProvider client={client}>{ui}</QueryClientProvider>) };
}

const todos = [
  { id: 1, title: "Write tests", done: false },
  { id: 2, title: "Ship", done: true },
];

describe("TodoBrowser", () => {
  it("loads the list, then the detail of the clicked item", async () => {
    const api: TodoApi = {
      list: vi.fn().mockResolvedValue(todos),
      get: vi.fn().mockImplementation(async (id: number) => todos.find((t) => t.id === id)!),
    };
    const user = userEvent.setup();
    renderWithClient(<TodoBrowser api={api} />);

    expect(screen.getByText("Loading…")).toBeInTheDocument();
    await user.click(await screen.findByRole("button", { name: "Ship" }));

    expect(await screen.findByText("Ship: done")).toBeInTheDocument();
    expect(api.get).toHaveBeenCalledWith(2);
    expect(api.get).toHaveBeenCalledTimes(1); // detail query was disabled until selection
  });

  it("shows the error state", async () => {
    const api: TodoApi = { list: vi.fn().mockRejectedValue(new Error("500")), get: vi.fn() };
    renderWithClient(<TodoBrowser api={api} />);
    expect(await screen.findByRole("alert")).toHaveTextContent("Could not load todos: 500");
  });

  it("shows the empty state", async () => {
    renderWithClient(<TodoBrowser api={{ list: vi.fn().mockResolvedValue([]), get: vi.fn() }} />);
    expect(await screen.findByText("No todos yet.")).toBeInTheDocument();
  });
});
