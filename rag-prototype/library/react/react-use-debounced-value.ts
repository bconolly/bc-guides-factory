// ---
// id: react-use-debounced-value
// kind: snippet
// framework: [react]
// title: useDebouncedValue custom hook for search inputs
// when_to_use: Delaying an expensive reaction to fast-changing input (search box, filter, autosave) until the user stops typing. A small typed custom hook built on useState and useEffect with timer cleanup.
// deps: {react: "19"}
// ---
import { useEffect, useState } from "react";

export function useDebouncedValue<T>(value: T, delayMs = 300): T {
  const [debounced, setDebounced] = useState(value);
  useEffect(() => {
    const id = setTimeout(() => setDebounced(value), delayMs);
    return () => clearTimeout(id); // a new value restarts the timer
  }, [value, delayMs]);
  return debounced;
}
