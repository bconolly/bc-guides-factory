// ---
// id: react-query-list-detail
// kind: snippet
// framework: [react, tanstack-query]
// title: TanStack Query list and detail with a query key factory
// when_to_use: Fetching a list and a selected item's detail with @tanstack/react-query v5 - a query key factory so invalidation is consistent, useQuery hooks per resource, a detail query that waits until an id is selected (enabled), and loading / error / empty states.
// deps: {react: "19", "@tanstack/react-query": "5"}
// ---
import * as React from "react";
import { useQuery } from "@tanstack/react-query";

export type Todo = { id: number; title: string; done: boolean };

/** Fetchers are injected so tests (and storybook) can replace them. */
export type TodoApi = {
  list: () => Promise<Todo[]>;
  get: (id: number) => Promise<Todo>;
};

// One place defines every key: invalidate todoKeys.all to refresh everything.
export const todoKeys = {
  all: ["todos"] as const,
  lists: () => [...todoKeys.all, "list"] as const,
  detail: (id: number) => [...todoKeys.all, "detail", id] as const,
};

export function useTodos(api: TodoApi) {
  return useQuery({ queryKey: todoKeys.lists(), queryFn: api.list });
}

export function useTodo(api: TodoApi, id: number | null) {
  return useQuery({
    queryKey: todoKeys.detail(id ?? -1),
    queryFn: () => api.get(id!),
    enabled: id !== null,
  });
}

export function TodoBrowser({ api }: { api: TodoApi }) {
  const [selected, setSelected] = React.useState<number | null>(null);
  const todos = useTodos(api);
  const detail = useTodo(api, selected);

  if (todos.isPending) return <p>Loading…</p>;
  if (todos.isError) return <p role="alert">Could not load todos: {todos.error.message}</p>;
  if (todos.data.length === 0) return <p>No todos yet.</p>;

  return (
    <div>
      <ul aria-label="Todos">
        {todos.data.map((t) => (
          <li key={t.id}>
            <button type="button" aria-pressed={selected === t.id} onClick={() => setSelected(t.id)}>
              {t.title}
            </button>
          </li>
        ))}
      </ul>
      <section aria-label="Details">
        {selected === null ? (
          <p>Select a todo.</p>
        ) : detail.isPending ? (
          <p>Loading details…</p>
        ) : detail.isError ? (
          <p role="alert">Could not load details.</p>
        ) : (
          <p>
            {detail.data.title}: {detail.data.done ? "done" : "open"}
          </p>
        )}
      </section>
    </div>
  );
}
