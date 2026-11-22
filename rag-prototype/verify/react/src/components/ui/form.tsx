// Stand-in modelled on shadcn's form.tsx: same exports and aria wiring.
import * as React from "react";
import { Slot } from "@radix-ui/react-slot";
import {
  Controller,
  FormProvider,
  useFormContext,
  useFormState,
  type ControllerProps,
  type FieldPath,
  type FieldValues,
} from "react-hook-form";
import { Label } from "@/components/ui/label";

export const Form = FormProvider;

const FieldCtx = React.createContext<{ name: string } | null>(null);
const ItemCtx = React.createContext<{ id: string } | null>(null);

export function FormField<TFieldValues extends FieldValues = FieldValues, TName extends FieldPath<TFieldValues> = FieldPath<TFieldValues>>(
  props: ControllerProps<TFieldValues, TName>,
) {
  return (
    <FieldCtx.Provider value={{ name: props.name }}>
      <Controller {...props} />
    </FieldCtx.Provider>
  );
}

export function useFormField() {
  const field = React.useContext(FieldCtx);
  const item = React.useContext(ItemCtx);
  const { getFieldState } = useFormContext();
  const formState = useFormState({ name: field?.name });
  if (!field || !item) throw new Error("useFormField must be used within <FormField> and <FormItem>");
  const state = getFieldState(field.name, formState);
  return {
    name: field.name,
    formItemId: `${item.id}-form-item`,
    formDescriptionId: `${item.id}-form-item-description`,
    formMessageId: `${item.id}-form-item-message`,
    ...state,
  };
}

export function FormItem(props: React.ComponentProps<"div">) {
  const id = React.useId();
  return (
    <ItemCtx.Provider value={{ id }}>
      <div data-slot="form-item" {...props} />
    </ItemCtx.Provider>
  );
}

export function FormLabel(props: React.ComponentProps<typeof Label>) {
  const { formItemId, error } = useFormField();
  return <Label data-error={!!error} htmlFor={formItemId} {...props} />;
}

export function FormControl(props: React.ComponentProps<typeof Slot>) {
  const { formItemId, formDescriptionId, formMessageId, error } = useFormField();
  return (
    <Slot
      id={formItemId}
      aria-describedby={error ? `${formDescriptionId} ${formMessageId}` : formDescriptionId}
      aria-invalid={!!error}
      {...props}
    />
  );
}

export function FormDescription(props: React.ComponentProps<"p">) {
  const { formDescriptionId } = useFormField();
  return <p id={formDescriptionId} {...props} />;
}

export function FormMessage({ children, ...props }: React.ComponentProps<"p">) {
  const { error, formMessageId } = useFormField();
  const body = error ? String(error.message ?? "") : children;
  if (!body) return null;
  return <p id={formMessageId} {...props}>{body}</p>;
}
