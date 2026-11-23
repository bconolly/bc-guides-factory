// ---
// id: react-inline-delete-confirm
// kind: template
// framework: [react, typescript, tailwind, shadcn]
// title: Inline delete confirmation with Cancel focused first, a busy state, an error alert and an already-gone notice
// when_to_use: A destructive action that needs a confirmation without a modal - a role="group" block shown in the list row. Cancel has autoFocus so Enter does not delete by accident, both buttons are disabled while the request runs, a failure is shown in role="alert" and the buttons come back, and a "not found" response is treated as success with a notice. The delete call is passed in, so the component is tested without a server.
// deps: {react: ">=18"}
// ---
import { useState } from "react";

import { Button } from "@/components/ui/button";

/** Thrown by the caller's delete function when the item no longer exists. */
export class AlreadyGoneError extends Error {}

interface Props {
  title: string;
  /** Performs the delete. Throw AlreadyGoneError if the item was already removed. */
  onConfirm: () => Promise<void>;
  /** `notice` is set when the item was already gone, so the owner is told why. */
  onDone: (notice?: string) => void;
  onCancel: () => void;
}

export function DeleteConfirm({ title, onConfirm, onDone, onCancel }: Props) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function confirm() {
    setBusy(true);
    setError(null);
    try {
      await onConfirm();
      onDone();
    } catch (e) {
      if (e instanceof AlreadyGoneError) {
        onDone("That item was already deleted.");
        return;
      }
      setError(e instanceof Error ? e.message : "Something went wrong.");
      setBusy(false);
    }
  }

  return (
    <div role="group" aria-label={`Confirm delete of ${title}`} className="space-y-3 border-t pt-3">
      <p className="text-sm">Delete this item? This cannot be undone.</p>
      {error && (
        <p role="alert" className="text-sm text-destructive">
          {error}
        </p>
      )}
      <div className="flex flex-wrap gap-3">
        <Button type="button" variant="destructive" className="min-h-11" disabled={busy} onClick={confirm}>
          {busy ? "Deleting…" : "Delete"}
        </Button>
        <Button type="button" variant="outline" className="min-h-11" disabled={busy} onClick={onCancel} autoFocus>
          Cancel
        </Button>
      </div>
    </div>
  );
}
