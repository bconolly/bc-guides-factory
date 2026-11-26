// ---
// id: react-labelled-native-select-test
// kind: test_pattern
// framework: [react, vitest, testing-library, user-event]
// title: Testing a native select with getByLabelText, selectOptions and the list of options
// when_to_use: Component tests for a native select field. Find it by its label with getByLabelText, change it with userEvent.selectOptions by option value, read the option labels with within(select).getAllByRole("option"), and check the typed onChange value. Works the same for UTC offsets or any short list.
// deps: {vitest: ">=3", "@testing-library/react": "16", "@testing-library/user-event": "14"}
// ---
import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";

import { WeekdayField } from "./react-labelled-native-select";

describe("WeekdayField", () => {
  it("offers Monday to Sunday under the Weekday label", () => {
    render(<WeekdayField value="mon" onChange={() => {}} />);
    const select = screen.getByLabelText("Weekday");
    expect(within(select).getAllByRole("option").map((o) => o.textContent)).toEqual([
      "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday",
    ]);
    expect(select).toHaveValue("mon");
  });

  it("reports the chosen day as its short id", async () => {
    const onChange = vi.fn();
    render(<WeekdayField value="mon" onChange={onChange} />);
    await userEvent.setup().selectOptions(screen.getByLabelText("Weekday"), "fri");
    expect(onChange).toHaveBeenCalledWith("fri");
  });
});
