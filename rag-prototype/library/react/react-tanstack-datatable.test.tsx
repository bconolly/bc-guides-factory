// ---
// id: react-tanstack-datatable-test
// kind: test_pattern
// framework: [react, shadcn, tanstack-table, vitest, testing-library]
// title: Testing a TanStack DataTable - sort by header click and paginate
// when_to_use: Writing Vitest + React Testing Library tests for a sortable, paginated table - read rows with getAllByRole("row") and within(), click a column header button to sort, check aria-sort, and click Next/Previous to change page.
// deps: {vitest: ">=3", "@testing-library/react": "16", "@tanstack/react-table": "8"}
// ---
import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import type { ColumnDef } from "@tanstack/react-table";
import { describe, expect, it } from "vitest";

import { DataTable } from "./react-tanstack-datatable";

type Person = { name: string; age: number };
const columns: ColumnDef<Person>[] = [
  { accessorKey: "name", header: "Name" },
  { accessorKey: "age", header: "Age" },
];
const data: Person[] = [
  { name: "Cleo", age: 41 },
  { name: "Ada", age: 36 },
  { name: "Bea", age: 29 },
];

/** First-column text of each body row. */
function names() {
  const [, ...bodyRows] = screen.getAllByRole("row");
  return bodyRows.map((r) => within(r).getAllByRole("cell")[0].textContent);
}

describe("DataTable", () => {
  it("sorts ascending then descending when the header is clicked", async () => {
    const user = userEvent.setup();
    render(<DataTable columns={columns} data={data} />);
    expect(names()).toEqual(["Cleo", "Ada", "Bea"]);

    await user.click(screen.getByRole("button", { name: "Name" }));
    expect(names()).toEqual(["Ada", "Bea", "Cleo"]);
    expect(screen.getByRole("columnheader", { name: "Name" })).toHaveAttribute("aria-sort", "ascending");

    await user.click(screen.getByRole("button", { name: "Name" }));
    expect(names()).toEqual(["Cleo", "Bea", "Ada"]);
  });

  it("paginates", async () => {
    const user = userEvent.setup();
    render(<DataTable columns={columns} data={data} pageSize={2} />);
    expect(names()).toEqual(["Cleo", "Ada"]);
    expect(screen.getByRole("button", { name: "Previous" })).toBeDisabled();

    await user.click(screen.getByRole("button", { name: "Next" }));
    expect(names()).toEqual(["Bea"]);
    expect(screen.getByText("Page 2 of 2")).toBeInTheDocument();
  });

  it("shows an empty state", () => {
    render(<DataTable columns={columns} data={[]} />);
    expect(screen.getByText("No results.")).toBeInTheDocument();
  });
});
