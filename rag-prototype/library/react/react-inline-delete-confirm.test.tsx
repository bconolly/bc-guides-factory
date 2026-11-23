// ---
// id: react-inline-delete-confirm-test
// kind: test_pattern
// framework: [react, vitest, testing-library, user-event]
// title: Testing a confirm-delete block - initial focus, busy state, error alert and already-gone notice
// when_to_use: Component tests for a confirmation that takes an async callback. Assert toHaveFocus on Cancel, a never-resolving promise to check the busy state disables both buttons, a rejected promise shows role alert and re-enables the buttons, and a specific error class maps to a notice passed to onDone. userEvent.setup and vi.fn callbacks.
// deps: {vitest: ">=3", "@testing-library/react": "16", "@testing-library/user-event": "14"}
// ---
import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import { AlreadyGoneError, DeleteConfirm } from "./react-inline-delete-confirm";

function setup(onConfirm: () => Promise<void>) {
  const onDone = vi.fn();
  const onCancel = vi.fn();
  render(<DeleteConfirm title="Second post" onConfirm={onConfirm} onDone={onDone} onCancel={onCancel} />);
  return { onDone, onCancel, user: userEvent.setup() };
}

describe("DeleteConfirm", () => {
  it("focuses Cancel first and is labelled with the item", () => {
    setup(() => Promise.resolve());
    expect(screen.getByRole("group", { name: "Confirm delete of Second post" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Cancel" })).toHaveFocus();
  });

  it("deletes and reports done with no notice", async () => {
    const onConfirm = vi.fn().mockResolvedValue(undefined);
    const { user, onDone } = setup(onConfirm);
    await user.click(screen.getByRole("button", { name: "Delete" }));
    expect(onConfirm).toHaveBeenCalledOnce();
    expect(onDone).toHaveBeenCalledWith();
  });

  it("disables both buttons while the request runs", async () => {
    const { user } = setup(() => new Promise(() => {}));
    await user.click(screen.getByRole("button", { name: "Delete" }));
    expect(await screen.findByRole("button", { name: "Deleting…" })).toBeDisabled();
    expect(screen.getByRole("button", { name: "Cancel" })).toBeDisabled();
  });

  it("shows the error and lets the owner try again", async () => {
    const { user, onDone } = setup(() => Promise.reject(new Error("storage error")));
    await user.click(screen.getByRole("button", { name: "Delete" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("storage error");
    expect(screen.getByRole("button", { name: "Delete" })).toBeEnabled();
    expect(onDone).not.toHaveBeenCalled();
  });

  it("treats an already-gone item as done, with a notice", async () => {
    const { user, onDone } = setup(() => Promise.reject(new AlreadyGoneError()));
    await user.click(screen.getByRole("button", { name: "Delete" }));
    expect(onDone).toHaveBeenCalledWith("That item was already deleted.");
  });

  it("Cancel calls onCancel without deleting", async () => {
    const onConfirm = vi.fn();
    const { user, onCancel } = setup(onConfirm);
    await user.click(screen.getByRole("button", { name: "Cancel" }));
    expect(onCancel).toHaveBeenCalledOnce();
    expect(onConfirm).not.toHaveBeenCalled();
  });
});
