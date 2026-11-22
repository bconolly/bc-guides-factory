// ---
// id: react-a11y-icon-button
// kind: snippet
// framework: [react, shadcn, accessibility, lucide-react]
// title: Accessible icon-only button and toggle with shadcn Button and lucide icons
// when_to_use: Fixing or building icon-only buttons so screen readers announce them - required accessible label, decorative icon hidden with aria-hidden, aria-pressed for toggles, and a visible focus style - instead of an unlabelled svg inside a button.
// deps: {react: "19", lucide-react: "*"}
// ---
import * as React from "react";
import { Star, Trash2 } from "lucide-react";

import { Button } from "@/components/ui/button";

type IconButtonProps = Omit<React.ComponentProps<typeof Button>, "children" | "aria-label"> & {
  /** Required: what the button does, read by screen readers. */
  label: string;
  icon: React.ReactNode;
};

export function IconButton({ label, icon, ...props }: IconButtonProps) {
  return (
    <Button size="icon" aria-label={label} title={label} className="focus-visible:ring-2" {...props}>
      <span aria-hidden="true">{icon}</span>
    </Button>
  );
}

export function FavouriteToggle({ pressed, onPressedChange }: { pressed: boolean; onPressedChange: (p: boolean) => void }) {
  return (
    <IconButton
      label="Favourite"
      aria-pressed={pressed}
      variant={pressed ? "default" : "outline"}
      icon={<Star />}
      onClick={() => onPressedChange(!pressed)}
    />
  );
}

export function DeleteRowButton({ rowName, onDelete }: { rowName: string; onDelete: () => void }) {
  // Include the row in the label so a list of delete buttons is distinguishable.
  return <IconButton label={`Delete ${rowName}`} variant="ghost" icon={<Trash2 />} onClick={onDelete} />;
}
