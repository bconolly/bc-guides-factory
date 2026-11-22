// ---
// id: react-optimistic-update-test
// kind: test_pattern
// framework: [react, shadcn, tanstack-query, vitest, testing-library]
// title: Testing an optimistic mutation and rollback through a shadcn Dialog
// when_to_use: Writing tests for a useMutation optimistic update - seed the QueryClient cache with setQueryData, drive the Radix/shadcn Dialog with userEvent, assert the cache changes before the server responds, and assert rollback plus an error message when the mutation rejects.
// deps: {vitest: ">=3", "@testing-library/react": "16", "@tanstack/react-query": "5"}
// ---
import { QueryClient, QueryClientProvider, useQuery } from "@tanstack/react-query";
import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import { RenameDialog, itemsKey, type Item } from "./react-dialog-optimistic-rename";

/** `server` is the fake backend state that refetches (after onSettled) read from. */
function setup(rename: (id: number, name: string) => Promise<Item>, server: { items: Item[] }) {
  function ItemName({ id }: { id: number }) {
    const { data } = useQuery<Item[]>({ queryKey: itemsKey, queryFn: async () => server.items, staleTime: Infinity });
    return <span data-testid="name">{data?.find((i) => i.id === id)?.name}</span>;
  }
  const client = new QueryClient({ defaultOptions: { queries: { retry: false }, mutations: { retry: false } } });
  client.setQueryData<Item[]>(itemsKey, server.items);
  render(
    <QueryClientProvider client={client}>
      <ItemName id={1} />
      <RenameDialog item={{ id: 1, name: "Old" }} rename={rename} />
    </QueryClientProvider>,
  );
  return client;
}

async function renameTo(name: string) {
  const user = userEvent.setup();
  await user.click(screen.getByRole("button", { name: "Rename" }));
  const input = await screen.findByLabelText("Name");
  await user.clear(input);
  await user.type(input, name);
  await user.click(screen.getByRole("button", { name: "Save" }));
}

describe("RenameDialog", () => {
  it("updates the cache before the server answers and closes the dialog", async () => {
    const server = { items: [{ id: 1, name: "Old" }] };
    let resolve!: (i: Item) => void;
    const rename = vi.fn(() => new Promise<Item>((r) => (resolve = r)));
    setup(rename, server);

    await renameTo("New");
    expect(screen.getByTestId("name")).toHaveTextContent("New");
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
    expect(rename).toHaveBeenCalledWith(1, "New");

    server.items = [{ id: 1, name: "New" }];
    resolve({ id: 1, name: "New" });
    await waitFor(() => expect(screen.getByTestId("name")).toHaveTextContent("New"));
  });

  it("rolls back and shows an error when saving fails", async () => {
    const rename = vi.fn().mockRejectedValue(new Error("boom"));
    setup(rename, { items: [{ id: 1, name: "Old" }] });

    await renameTo("New");
    expect(await screen.findByRole("alert")).toHaveTextContent("Rename failed");
    await waitFor(() => expect(screen.getByTestId("name")).toHaveTextContent("Old"));
  });
});
