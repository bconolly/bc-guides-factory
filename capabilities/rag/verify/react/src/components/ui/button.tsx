import * as React from "react";
import { Slot } from "@radix-ui/react-slot";
import { cn } from "@/lib/utils";

type Props = React.ComponentProps<"button"> & {
  asChild?: boolean;
  variant?: "default" | "destructive" | "outline" | "secondary" | "ghost" | "link";
  size?: "default" | "sm" | "lg" | "icon";
};

export function Button({ asChild, variant = "default", size = "default", className, ...props }: Props) {
  const Comp = asChild ? Slot : "button";
  return <Comp data-slot="button" data-variant={variant} data-size={size} className={cn(className)} {...props} />;
}
