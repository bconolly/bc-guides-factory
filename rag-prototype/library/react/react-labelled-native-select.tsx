// ---
// id: react-labelled-native-select
// kind: template
// framework: [react, typescript, tailwind, shadcn]
// title: Labelled native select field with shadcn-style classes, controlled by a typed value
// when_to_use: A dropdown in a form or settings screen where a native select is enough (weekday, UTC offset, status). A small Select wrapper styled like shadcn inputs (min-h-11 touch target, focus ring, disabled style), a Label tied by htmlFor/id, and a typed controlled value converted from the string the DOM gives you. Prefer it over a Radix Select when the list is short and accessibility by default matters.
// deps: {react: ">=18", clsx: "*", "tailwind-merge": "*"}
// ---
import type { SelectHTMLAttributes } from "react";

import { Label } from "@/components/ui/label";
import { cn } from "@/lib/utils";

export function Select({ className, ...props }: SelectHTMLAttributes<HTMLSelectElement>) {
  return (
    <select
      className={cn(
        "flex min-h-11 w-full rounded-md border border-input bg-background px-3 py-2 text-sm outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50",
        className,
      )}
      {...props}
    />
  );
}

export const WEEKDAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"] as const;
export type Weekday = (typeof WEEKDAYS)[number];

const NAMES: Record<Weekday, string> = {
  mon: "Monday", tue: "Tuesday", wed: "Wednesday", thu: "Thursday", fri: "Friday", sat: "Saturday", sun: "Sunday",
};

interface Props {
  value: Weekday;
  onChange: (day: Weekday) => void;
}

export function WeekdayField({ value, onChange }: Props) {
  return (
    <div className="space-y-2">
      <Label htmlFor="weekday">Weekday</Label>
      {/* The DOM gives a string: narrow it to the union once, here. */}
      <Select id="weekday" value={value} onChange={(e) => onChange(e.target.value as Weekday)}>
        {WEEKDAYS.map((d) => (
          <option key={d} value={d}>
            {NAMES[d]}
          </option>
        ))}
      </Select>
    </div>
  );
}
