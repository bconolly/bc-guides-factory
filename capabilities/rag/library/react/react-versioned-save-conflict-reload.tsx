// ---
// id: react-versioned-save-conflict-reload
// kind: template
// framework: [react, typescript, tailwind, shadcn]
// title: Settings form saved with an expected version - a 409 conflict reloads in place, keeps the form, shows a notice and refocuses Save
// when_to_use: A form that saves with optimistic concurrency (sends the version or updated_at it loaded; the server answers 409 if the row moved on). On a conflict, reload the stored values without unmounting the form, show "changed since you opened them" in role="alert" and put focus back on Save. If that reload fails, say the save was not applied and keep that meaning through Retry. A mounted ref stops a late save or reload from setting state after unmount. No TanStack Query; load and save are passed in.
// deps: {react: ">=18"}
// ---
import { useCallback, useEffect, useRef, useState } from "react";

import { Button } from "@/components/ui/button";

export interface StoredSettings {
  enabled: boolean;
  label: string;
  /** Opaque version (a counter or updated_at) sent back with the save. */
  version: number;
}

export type SettingsDraft = Omit<StoredSettings, "version">;

/** Thrown by `save` when the server refused it because the stored version changed (HTTP 409). */
export class ConflictError extends Error {}

export const CONFLICT_NOTICE =
  "These settings were changed since you opened them. They have been reloaded, so check them and save again.";

export const CONFLICT_RELOAD_FAILED =
  "These settings were changed elsewhere and could not be reloaded. Your save was not applied. Retry to load them.";

type Load =
  | { kind: "loading" }
  | { kind: "error"; message: string; afterConflict: boolean }
  | { kind: "ready"; stored: StoredSettings };

interface Props {
  /** Must be stable (a module function or useCallback): the initial load depends on it. */
  load: () => Promise<StoredSettings>;
  save: (draft: SettingsDraft, expectedVersion: number) => Promise<StoredSettings>;
}

const messageOf = (e: unknown) => (e instanceof Error ? e.message : "Something went wrong.");

export function VersionedSettingsForm({ load: fetchStored, save: saveStored }: Props) {
  const [load, setLoad] = useState<Load>({ kind: "loading" });
  const [enabled, setEnabled] = useState(false);
  const [label, setLabel] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const returnFocus = useRef(false);
  const saveRef = useRef<HTMLButtonElement>(null);
  // False once the form is gone, so a request that settles late sets no state. Set true in the
  // effect (not only at init) so a StrictMode unmount/remount starts live again.
  const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  const show = useCallback((stored: StoredSettings) => {
    setLoad({ kind: "ready", stored });
    setEnabled(stored.enabled);
    setLabel(stored.label);
  }, []);

  /**
   * Reads the stored values again. `keepForm` leaves the form mounted while waiting (a conflict
   * reload), so the owner's place is not lost. `afterConflict` keeps the conflict meaning: the
   * notice when it works, "your save was not applied" when it fails, through any number of Retries.
   */
  const reload = useCallback(
    async (keepForm = false, afterConflict = false) => {
      setError(null);
      if (!keepForm) setLoad({ kind: "loading" });
      try {
        const stored = await fetchStored();
        if (!mounted.current) return;
        show(stored);
        if (afterConflict) {
          setError(CONFLICT_NOTICE);
          returnFocus.current = true;
        }
      } catch (e) {
        if (!mounted.current) return;
        setLoad({ kind: "error", message: afterConflict ? CONFLICT_RELOAD_FAILED : messageOf(e), afterConflict });
      }
    },
    [fetchStored, show],
  );

  // Initial load: its own flag, state set only when the request settles.
  useEffect(() => {
    let live = true;
    fetchStored().then(
      (stored) => live && show(stored),
      (e: unknown) => live && setLoad({ kind: "error", message: messageOf(e), afterConflict: false }),
    );
    return () => {
      live = false;
    };
  }, [fetchStored, show]);

  // Focus goes back to Save once it is enabled again (the inputs were disabled while busy).
  useEffect(() => {
    if (!busy && load.kind === "ready" && returnFocus.current) {
      returnFocus.current = false;
      saveRef.current?.focus();
    }
  }, [busy, load.kind]);

  async function save() {
    if (load.kind !== "ready") return;
    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      const stored = await saveStored({ enabled, label }, load.stored.version);
      if (!mounted.current) return;
      show(stored);
      setNotice("Settings saved.");
    } catch (e) {
      if (!mounted.current) return;
      if (e instanceof ConflictError) await reload(true, true);
      else setError(messageOf(e));
    } finally {
      if (mounted.current) setBusy(false);
    }
  }

  if (load.kind === "loading") return <p className="text-sm text-muted-foreground">Loading settings…</p>;

  if (load.kind === "error") {
    const afterConflict = load.afterConflict;
    return (
      <div className="space-y-3">
        <p role="alert" className="text-sm text-destructive">
          {load.message}
        </p>
        <Button type="button" variant="outline" className="min-h-11" onClick={() => void reload(false, afterConflict)}>
          Retry
        </Button>
      </div>
    );
  }

  return (
    <form
      className="space-y-4"
      onSubmit={(e) => {
        e.preventDefault();
        void save();
      }}
    >
      <label className="flex min-h-11 items-center gap-2 text-sm">
        <input type="checkbox" checked={enabled} disabled={busy} onChange={(e) => setEnabled(e.target.checked)} />
        Enabled
      </label>
      <div className="space-y-2">
        <label htmlFor="settings-label" className="text-sm font-medium">
          Label
        </label>
        <input
          id="settings-label"
          className="flex min-h-11 w-full rounded-md border border-input bg-background px-3 py-2 text-sm"
          value={label}
          disabled={busy}
          onChange={(e) => setLabel(e.target.value)}
        />
      </div>
      {error && (
        <p role="alert" className="text-sm text-destructive">
          {error}
        </p>
      )}
      {notice && (
        <p role="status" className="text-sm">
          {notice}
        </p>
      )}
      <Button ref={saveRef} type="submit" className="min-h-11" disabled={busy}>
        {busy ? "Saving…" : "Save"}
      </Button>
    </form>
  );
}
