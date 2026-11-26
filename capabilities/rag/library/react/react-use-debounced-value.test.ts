// ---
// id: react-hook-test-fake-timers
// kind: test_pattern
// framework: [react, vitest, testing-library]
// title: Testing a custom React hook with renderHook, rerender and Vitest fake timers
// when_to_use: Unit testing a custom hook in isolation - renderHook with initialProps, rerender to change inputs, vi.useFakeTimers and vi.advanceTimersByTime wrapped in act to drive timeouts, and restoring real timers afterwards.
// deps: {vitest: ">=3", "@testing-library/react": "16"}
// ---
import { act, renderHook } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { useDebouncedValue } from "./react-use-debounced-value";

describe("useDebouncedValue", () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it("returns the initial value immediately", () => {
    const { result } = renderHook(() => useDebouncedValue("a", 300));
    expect(result.current).toBe("a");
  });

  it("only updates after the delay, restarting on each change", () => {
    const { result, rerender } = renderHook(({ v }) => useDebouncedValue(v, 300), { initialProps: { v: "a" } });

    rerender({ v: "ab" });
    act(() => vi.advanceTimersByTime(200));
    rerender({ v: "abc" }); // restarts the timer
    act(() => vi.advanceTimersByTime(200));
    expect(result.current).toBe("a");

    act(() => vi.advanceTimersByTime(100));
    expect(result.current).toBe("abc");
  });
});
