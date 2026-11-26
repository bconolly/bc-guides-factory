// ---
// id: react-versioned-save-conflict-reload-test
// kind: test_pattern
// framework: [react, vitest, testing-library, user-event]
// title: Testing a 409 conflict save - in-flight reload with a held promise, notice, focus return, Retry and unmount guard
// when_to_use: Component tests for a form whose save can be refused as a conflict and then reloads. Hold the reload with a promise you resolve by hand to assert the form stays mounted mid-reload, check the alert text and that Save has focus (waitFor + toHaveFocus), that a failed reload says the save was not applied without leaking the server text, that Retry keeps exactly one conflict alert, and that a save settling after unmount triggers no reload. vi.fn mocks for load and save, no fetch stub.
// deps: {vitest: ">=3", "@testing-library/react": "16", "@testing-library/user-event": "14"}
// ---
import { render, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import {
  CONFLICT_NOTICE,
  CONFLICT_RELOAD_FAILED,
  ConflictError,
  VersionedSettingsForm,
  type SettingsDraft,
  type StoredSettings,
} from "./react-versioned-save-conflict-reload";

const v1: StoredSettings = { enabled: false, label: "first", version: 1 };

function setup() {
  const load = vi.fn<() => Promise<StoredSettings>>();
  const save = vi.fn<(d: SettingsDraft, expected: number) => Promise<StoredSettings>>();
  const user = userEvent.setup();
  const mount = () => render(<VersionedSettingsForm load={load} save={save} />);
  return { load, save, user, mount };
}

describe("VersionedSettingsForm", () => {
  it("saves with the version it loaded and says so", async () => {
    const { load, save, user, mount } = setup();
    load.mockResolvedValueOnce(v1);
    save.mockResolvedValueOnce({ enabled: true, label: "first", version: 2 });
    mount();
    await user.click(await screen.findByRole("checkbox", { name: "Enabled" }));
    await user.click(screen.getByRole("button", { name: "Save" }));
    expect(await screen.findByRole("status")).toHaveTextContent("Settings saved.");
    expect(save).toHaveBeenCalledWith({ enabled: true, label: "first" }, 1);
  });

  it("keeps the form up through a conflict reload, shows the notice and puts focus on Save", async () => {
    const { load, save, user, mount } = setup();
    let release: (s: StoredSettings) => void = () => {};
    const held = new Promise<StoredSettings>((resolve) => (release = resolve));
    load.mockResolvedValueOnce(v1).mockReturnValueOnce(held);
    save.mockRejectedValueOnce(new ConflictError("conflict"));
    mount();
    await user.click(await screen.findByRole("checkbox", { name: "Enabled" }));
    await user.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(load).toHaveBeenCalledTimes(2));
    // The reload is still in flight: the form has not gone away.
    expect(screen.getByRole("checkbox", { name: "Enabled" })).toBeInTheDocument();
    release({ enabled: false, label: "changed elsewhere", version: 7 });
    expect(await screen.findByRole("alert")).toHaveTextContent(CONFLICT_NOTICE);
    expect(screen.getByLabelText("Label")).toHaveValue("changed elsewhere");
    await waitFor(() => expect(screen.getByRole("button", { name: "Save" })).toHaveFocus());
    // The next save uses the reloaded version.
    save.mockResolvedValueOnce({ enabled: false, label: "changed elsewhere", version: 8 });
    await user.click(screen.getByRole("button", { name: "Save" }));
    expect(save).toHaveBeenLastCalledWith({ enabled: false, label: "changed elsewhere" }, 7);
  });

  it("says the save was not applied when the conflict reload fails, without the server text", async () => {
    const { load, save, user, mount } = setup();
    load.mockResolvedValueOnce(v1).mockRejectedValueOnce(new Error("internal error"));
    save.mockRejectedValueOnce(new ConflictError("conflict"));
    mount();
    await user.click(await screen.findByRole("button", { name: "Save" }));
    const alert = await screen.findByRole("alert");
    expect(alert).toHaveTextContent(CONFLICT_RELOAD_FAILED);
    expect(alert).not.toHaveTextContent("internal error");
    expect(screen.getByRole("button", { name: "Retry" })).toBeInTheDocument();
  });

  it("keeps one conflict notice and returns focus to Save after a Retry that follows a conflict", async () => {
    const { load, save, user, mount } = setup();
    load
      .mockResolvedValueOnce(v1)
      .mockRejectedValueOnce(new Error("internal error"))
      .mockResolvedValueOnce({ ...v1, version: 5 });
    save.mockRejectedValueOnce(new ConflictError("conflict"));
    mount();
    await user.click(await screen.findByRole("button", { name: "Save" }));
    await user.click(await screen.findByRole("button", { name: "Retry" }));
    await screen.findByRole("checkbox", { name: "Enabled" });
    expect(screen.getAllByRole("alert")).toHaveLength(1);
    expect(screen.getByRole("alert")).toHaveTextContent(CONFLICT_NOTICE);
    await waitFor(() => expect(screen.getByRole("button", { name: "Save" })).toHaveFocus());
  });

  it("shows no conflict notice when a Retry follows an ordinary load failure", async () => {
    const { load, user, mount } = setup();
    load.mockRejectedValueOnce(new Error("internal error")).mockResolvedValueOnce(v1);
    mount();
    expect(await screen.findByRole("alert")).toHaveTextContent("internal error");
    await user.click(screen.getByRole("button", { name: "Retry" }));
    await screen.findByRole("checkbox", { name: "Enabled" });
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
  });

  it("shows an ordinary save error and keeps the form", async () => {
    const { load, save, user, mount } = setup();
    load.mockResolvedValueOnce(v1);
    save.mockRejectedValueOnce(new Error("bad request"));
    mount();
    await user.click(await screen.findByRole("button", { name: "Save" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("bad request");
    expect(screen.getByRole("button", { name: "Save" })).toBeEnabled();
    expect(load).toHaveBeenCalledTimes(1);
  });

  it("does not reload when a conflict arrives after the form is gone", async () => {
    const { load, save, user, mount } = setup();
    let refuse: (e: Error) => void = () => {};
    load.mockResolvedValue(v1);
    save.mockReturnValueOnce(new Promise<StoredSettings>((_, reject) => (refuse = reject)));
    const { unmount } = mount();
    await user.click(await screen.findByRole("button", { name: "Save" }));
    unmount();
    refuse(new ConflictError("conflict"));
    await new Promise((r) => setTimeout(r, 0));
    expect(load).toHaveBeenCalledTimes(1);
  });
});
