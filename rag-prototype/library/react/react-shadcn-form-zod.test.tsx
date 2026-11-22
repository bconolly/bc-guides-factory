// ---
// id: react-shadcn-form-zod-test
// kind: test_pattern
// framework: [react, shadcn, vitest, testing-library, react-hook-form]
// title: Testing a shadcn + react-hook-form form with Vitest, RTL and userEvent
// when_to_use: Writing tests for a form component - type into fields found by label, submit, assert zod validation messages appear, assert the submit handler received the parsed values, and assert server-returned field errors and a general error are shown.
// deps: {vitest: ">=3", "@testing-library/react": "16", "@testing-library/user-event": "14"}
// ---
import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import { ProfileForm } from "./react-shadcn-form-zod";

describe("ProfileForm", () => {
  it("shows validation errors and does not submit invalid input", async () => {
    const user = userEvent.setup();
    const onSubmit = vi.fn();
    render(<ProfileForm onSubmit={onSubmit} />);

    await user.type(screen.getByLabelText("Name"), "A");
    await user.type(screen.getByLabelText("Email"), "not-an-email");
    await user.click(screen.getByRole("button", { name: "Save" }));

    expect(await screen.findByText("Name must be at least 2 characters")).toBeInTheDocument();
    expect(screen.getByText("Enter a valid email")).toBeInTheDocument();
    expect(screen.getByLabelText("Name")).toHaveAttribute("aria-invalid", "true");
    expect(onSubmit).not.toHaveBeenCalled();
  });

  it("submits trimmed, parsed values", async () => {
    const user = userEvent.setup();
    const onSubmit = vi.fn().mockResolvedValue({ ok: true });
    render(<ProfileForm onSubmit={onSubmit} />);

    await user.type(screen.getByLabelText("Name"), "  Ada  ");
    await user.type(screen.getByLabelText("Email"), "ada@example.com");
    await user.click(screen.getByRole("button", { name: "Save" }));

    expect(onSubmit).toHaveBeenCalledWith({ name: "Ada", email: "ada@example.com" });
  });

  it("maps server errors onto fields and shows a general error", async () => {
    const user = userEvent.setup();
    const onSubmit = vi.fn().mockResolvedValue({
      ok: false,
      fieldErrors: { email: "Email already registered" },
      message: "Could not save profile",
    });
    render(<ProfileForm onSubmit={onSubmit} />);

    await user.type(screen.getByLabelText("Name"), "Ada");
    await user.type(screen.getByLabelText("Email"), "ada@example.com");
    await user.click(screen.getByRole("button", { name: "Save" }));

    expect(await screen.findByText("Email already registered")).toBeInTheDocument();
    expect(screen.getByRole("alert")).toHaveTextContent("Could not save profile");
  });
});
