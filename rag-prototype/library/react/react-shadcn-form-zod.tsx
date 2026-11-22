// ---
// id: react-shadcn-form-zod
// kind: template
// framework: [react, shadcn, react-hook-form, zod]
// title: shadcn Form with zod schema, field errors and server error mapping
// when_to_use: Building a form with shadcn/ui Form components, react-hook-form and a zod schema via zodResolver - inline field validation messages, a disabled submit button while submitting, and mapping server-side validation errors back onto fields with setError (plus a root error for non-field failures).
// deps: {react: "19", react-hook-form: "7", zod: "4", "@hookform/resolvers": ">=5"}
// ---
import { zodResolver } from "@hookform/resolvers/zod";
import { useForm } from "react-hook-form";
import { z } from "zod";

import { Button } from "@/components/ui/button";
import { Form, FormControl, FormField, FormItem, FormLabel, FormMessage } from "@/components/ui/form";
import { Input } from "@/components/ui/input";

export const profileSchema = z.object({
  name: z.string().trim().min(2, "Name must be at least 2 characters"),
  email: z.email("Enter a valid email"),
});
export type ProfileValues = z.infer<typeof profileSchema>;

/** What the server returns on failure: per-field messages and/or a general message. */
export type SubmitResult = { ok: true } | { ok: false; fieldErrors?: Partial<Record<keyof ProfileValues, string>>; message?: string };

export function ProfileForm({
  defaultValues = { name: "", email: "" },
  onSubmit,
}: {
  defaultValues?: ProfileValues;
  onSubmit: (values: ProfileValues) => Promise<SubmitResult>;
}) {
  const form = useForm<ProfileValues>({ resolver: zodResolver(profileSchema), defaultValues });

  async function submit(values: ProfileValues) {
    const result = await onSubmit(values);
    if (result.ok) return;
    for (const [field, message] of Object.entries(result.fieldErrors ?? {})) {
      form.setError(field as keyof ProfileValues, { type: "server", message });
    }
    if (result.message) form.setError("root.server", { type: "server", message: result.message });
  }

  const rootError = form.formState.errors.root?.server?.message;

  return (
    <Form {...form}>
      <form onSubmit={form.handleSubmit(submit)} noValidate className="space-y-6">
        <FormField
          control={form.control}
          name="name"
          render={({ field }) => (
            <FormItem>
              <FormLabel>Name</FormLabel>
              <FormControl>
                <Input autoComplete="name" {...field} />
              </FormControl>
              <FormMessage />
            </FormItem>
          )}
        />
        <FormField
          control={form.control}
          name="email"
          render={({ field }) => (
            <FormItem>
              <FormLabel>Email</FormLabel>
              <FormControl>
                <Input type="email" autoComplete="email" {...field} />
              </FormControl>
              <FormMessage />
            </FormItem>
          )}
        />
        {rootError && <p role="alert">{rootError}</p>}
        <Button type="submit" disabled={form.formState.isSubmitting}>
          {form.formState.isSubmitting ? "Saving…" : "Save"}
        </Button>
      </form>
    </Form>
  );
}
