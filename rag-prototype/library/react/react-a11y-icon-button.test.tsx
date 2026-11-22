// ---
// id: react-a11y-test
// kind: test_pattern
// framework: [react, accessibility, vitest, testing-library]
// title: Proving an accessibility fix with role and accessible-name queries
// when_to_use: Writing a test that proves an accessibility fix - find controls with getByRole and an accessible name (fails if the label is missing), assert aria-pressed toggles, check the icon is aria-hidden, and confirm keyboard activation with userEvent.
// deps: {vitest: ">=3", "@testing-library/react": "16", "@testing-library/user-event": "14"}
// ---
import * as React from "react";
import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import { DeleteRowButton, FavouriteToggle } from "./react-a11y-icon-button";

function Harness() {
  const [on, setOn] = React.useState(false);
  return <FavouriteToggle pressed={on} onPressedChange={setOn} />;
}

describe("icon buttons", () => {
  it("has an accessible name and hides the decorative icon", () => {
    render(<DeleteRowButton rowName="Invoice 42" onDelete={() => {}} />);
    const button = screen.getByRole("button", { name: "Delete Invoice 42" });
    expect(button.querySelector("[aria-hidden='true'] svg")).not.toBeNull();
  });

  it("toggle exposes aria-pressed and works from the keyboard", async () => {
    const user = userEvent.setup();
    render(<Harness />);
    const toggle = screen.getByRole("button", { name: "Favourite" });
    expect(toggle).toHaveAttribute("aria-pressed", "false");

    toggle.focus();
    await user.keyboard("{Enter}");
    expect(toggle).toHaveAttribute("aria-pressed", "true");
    await user.keyboard(" ");
    expect(toggle).toHaveAttribute("aria-pressed", "false");
  });

  it("calls the handler on click", async () => {
    const onDelete = vi.fn();
    render(<DeleteRowButton rowName="Row 1" onDelete={onDelete} />);
    await userEvent.setup().click(screen.getByRole("button", { name: "Delete Row 1" }));
    expect(onDelete).toHaveBeenCalledOnce();
  });
});
