// ---
// id: react-queue-screen
// kind: template
// framework: [react, typescript, tailwind]
// title: React list screen that loads on mount with loading, empty, error and list states
// when_to_use: Building a small screen that fetches a list when it mounts (no TanStack Query) and shows four states - a loading line, an empty message, an alert with the server's message on failure, and the list. Uses useEffect with a cancelled flag so an unmounted screen never sets state, and role="alert" for errors so tests and screen readers find it.
// deps: {react: ">=18"}
// ---
import { useEffect, useState } from "react";

import { getQueue, type Post } from "./react-api-client-fixed-errors";

type State =
  | { kind: "loading" }
  | { kind: "error"; message: string }
  | { kind: "ready"; posts: Post[] };

export function Queue() {
  const [state, setState] = useState<State>({ kind: "loading" });

  useEffect(() => {
    let cancelled = false;
    getQueue().then(
      (posts) => !cancelled && setState({ kind: "ready", posts }),
      (e: unknown) =>
        !cancelled &&
        setState({ kind: "error", message: e instanceof Error ? e.message : "Something went wrong." }),
    );
    return () => {
      cancelled = true;
    };
  }, []);

  if (state.kind === "loading") return <p>Loading…</p>;
  if (state.kind === "error") return <p role="alert">{state.message}</p>;
  if (state.posts.length === 0) return <p>Nothing queued yet.</p>;
  return (
    <ul>
      {state.posts.map((p) => (
        <li key={p.id}>{p.title}</li>
      ))}
    </ul>
  );
}
