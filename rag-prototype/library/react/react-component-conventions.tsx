// ---
// id: react-component-conventions
// kind: convention
// framework: [react, shadcn, tailwind]
// title: React + shadcn component conventions - props typing, cn() class merging, composition
// when_to_use: Writing a new React component in a shadcn/Tailwind codebase and following house style - named function exports, props extending React.ComponentProps of the root element, className merged with cn(), ref passed as a normal prop (React 19, no forwardRef), variants as a small union prop, and composition over configuration.
// deps: {react: "19", clsx: "2", tailwind-merge: ">=2"}
// ---
// Conventions:
// - One component per file, named export (no default export), file name in kebab-case.
// - Props: extend React.ComponentProps<"div"> (or the wrapped component) so callers can pass
//   aria-*, data-*, id, onClick and className without the component listing them.
// - Always merge className last with cn(base, variant, className) so callers can override.
// - React 19: `ref` is a regular prop; do not add forwardRef to new components.
// - Prefer composition (Card + CardHeader + CardContent) over boolean props like `withHeader`.
// - Put shadcn primitives in components/ui (generated, lightly edited); app components elsewhere.
import * as React from "react";

import { cn } from "@/lib/utils";

const tones = {
  neutral: "bg-muted text-foreground",
  success: "bg-green-100 text-green-900",
  danger: "bg-red-100 text-red-900",
} as const;

export function StatusBadge({
  tone = "neutral",
  className,
  ...props
}: React.ComponentProps<"span"> & { tone?: keyof typeof tones }) {
  return (
    <span
      data-slot="status-badge"
      data-tone={tone}
      className={cn("inline-flex items-center rounded-md px-2 py-0.5 text-xs font-medium", tones[tone], className)}
      {...props}
    />
  );
}

export function Card({ className, ...props }: React.ComponentProps<"div">) {
  return <div data-slot="card" className={cn("rounded-xl border bg-card p-6", className)} {...props} />;
}

export function CardHeader({ className, ...props }: React.ComponentProps<"div">) {
  return <div data-slot="card-header" className={cn("mb-4 flex items-center justify-between", className)} {...props} />;
}
