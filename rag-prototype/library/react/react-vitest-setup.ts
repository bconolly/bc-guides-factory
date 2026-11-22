// ---
// id: react-vitest-setup
// kind: convention
// framework: [vitest, testing-library, react]
// title: Vitest + React Testing Library setup file with jest-dom matchers and cleanup
// when_to_use: Setting up or fixing the test environment for a React/shadcn project - the vitest setup file that registers jest-dom matchers like toBeInTheDocument, cleans up the DOM after each test, and polyfills APIs jsdom lacks that Radix/shadcn components call.
// deps: {vitest: ">=3", "@testing-library/react": "16", "@testing-library/jest-dom": ">=6", jsdom: "*"}
// ---
// vitest.config.ts (for reference):
//   test: { environment: "jsdom", setupFiles: ["./src/test/setup.ts"] },
//   resolve: { alias: { "@": fileURLToPath(new URL("./src", import.meta.url)) } }
// Conventions:
// - Query by role and accessible name first (getByRole("button", { name: /save/i })),
//   by label for inputs, by text last. Avoid test ids unless nothing else is stable.
// - Use userEvent.setup() rather than fireEvent for user interactions.
// - Await findBy* for anything that appears after a promise resolves.
import "@testing-library/jest-dom/vitest";
import { cleanup } from "@testing-library/react";
import { afterEach } from "vitest";

afterEach(() => {
  cleanup();
});

// jsdom does not implement these; Radix (Dialog, Select, Popover) touches them.
if (!window.matchMedia) {
  window.matchMedia = (query: string) =>
    ({
      matches: false,
      media: query,
      onchange: null,
      addEventListener: () => {},
      removeEventListener: () => {},
      addListener: () => {},
      removeListener: () => {},
      dispatchEvent: () => false,
    }) as MediaQueryList;
}
if (!("ResizeObserver" in window)) {
  (window as unknown as { ResizeObserver: unknown }).ResizeObserver = class {
    observe() {}
    unobserve() {}
    disconnect() {}
  };
}
Element.prototype.scrollIntoView ??= function () {};
Element.prototype.hasPointerCapture ??= () => false;
